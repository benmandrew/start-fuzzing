//! Builds an extractor at the edge of a flat map through the public API, then
//! saves the game and loads it again.

use std::sync::Arc;

use sim::{
    Command, CommandKind, Heightmap, MapInfo, SaveInfo, Sim, StructureTypeId, UnitHandle,
    UnitTypeId, Vec2,
};

fn main() {
    let deposit = Vec2::new(100.0, 2.0);
    let map = MapInfo {
        starts: Vec::new(),
        deposits: vec![deposit],
    };
    let mut sim = Sim::with_map(1, Arc::new(Heightmap::flat(33, 33)), Arc::new(map));
    let spawn = CommandKind::DebugSpawn {
        pos: Vec2::new(100.0, 30.0),
        unit_type: UnitTypeId::ENGINEER_T1,
    };
    let engineer = UnitHandle {
        index: 0,
        generation: 0,
    };
    let build = CommandKind::Build {
        units: vec![engineer],
        structure_type: StructureTypeId::MASS_EXTRACTOR_T1,
        pos: deposit,
        queue: false,
    };
    for (tick, kind) in (0..).zip([spawn, build]) {
        sim.insert_command(Command {
            tick,
            player: 0,
            seq: 0,
            kind,
        })
        .unwrap();
    }
    for _ in 0..3 {
        sim.tick();
    }
    match Sim::load(&sim.save(&SaveInfo::default()), None) {
        Ok(_) => println!("loaded"),
        Err(e) => println!("refused: {e}"),
    }
}
