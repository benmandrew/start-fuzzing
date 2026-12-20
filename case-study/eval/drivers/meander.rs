//! Prints what the part does with random polylines.
use meander_core::geom::*;

fn main() {
    let arg = |i| std::env::args().nth(i).unwrap().parse::<u64>().unwrap();
    let mut state = arg(1).wrapping_mul(0x9E37_79B9_7F4A_7C15) | 1;
    let mut pick = move |n: usize| {
        state ^= state << 13;
        state ^= state >> 7;
        state ^= state << 17;
        (state >> 11) as usize % n
    };
    std::panic::set_hook(Box::new(|_| {}));
    for _ in 0..arg(2) {
        let pts: Vec<P> = (0..2 + pick(9)).map(|_| [pick(20) as f64, pick(20) as f64]).collect();
        let vals: Vec<f64> = (0..pts.len() - pick(2)).map(|_| pick(50) as f64).collect();
        let ds = (1 + pick(60)) as f64 / 8.0;
        let (i, q) = (pick(pts.len()), [pick(20) as f64, pick(20) as f64]);
        let out = std::panic::catch_unwind(|| {
            let (mut p, mut v, mut c) = (vec![], vec![], vec![]);
            resample_with(&pts, &vals, ds, &mut p, &mut v);
            curvature(&pts, &mut c);
            let d = seg_dist2(q, pts[0], pts[1]);
            let (n, x) = (right_normal(&pts, i), self_intersects(&pts));
            format!("{p:.7?} {v:.7?} {c:.7?} {d:.7} {n:.7?} {x} {:.7} {:.7?}", length(&pts), resample(&pts, ds))
        });
        println!("{}", out.unwrap_or_else(|_| "panic".into()));
    }
}
