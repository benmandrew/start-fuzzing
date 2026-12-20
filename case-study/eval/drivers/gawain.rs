//! Prints what the part does with random formulas.
use gawain::ltl::Formula;

const ATOMS: &[&str] = &["a", "b", "c1", "1", "0", "TRUE", "false"];
const UNARY: &[&str] = &["!", "X", "F", "G", "[]", "<>", "X[!]"];
const BINARY: &[&str] = &["&", "|", "->", "<->", "U", "W", "R", "V", "&&", "||"];

fn make(pick: &mut impl FnMut(usize) -> usize, depth: usize) -> String {
    if depth == 0 {
        return ATOMS[pick(ATOMS.len())].into();
    }
    match pick(5) {
        0 | 1 => format!("{} {}", UNARY[pick(UNARY.len())], make(pick, depth - 1)),
        2 => format!("({})", make(pick, depth - 1)),
        _ => {
            let (l, r) = (make(pick, depth - 1), make(pick, depth - 1));
            format!("{l} {} {r}", BINARY[pick(BINARY.len())])
        }
    }
}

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
        let depth = pick(5);
        let mut text = make(&mut pick, depth);
        if pick(8) == 0 {
            text.remove(pick(text.len()));
        }
        let out = std::panic::catch_unwind(|| match text.parse::<Formula>() {
            Err(e) => format!("refused {e}"),
            Ok(f) => {
                let (s, c) = (f.simplify(), f.canonical());
                format!("{f} ; {s} ; {c} ; {} ; {}", f.to_spin(), f.to_nuxmv())
            }
        });
        println!("{}", out.unwrap_or_else(|_| "panic".into()));
    }
}
