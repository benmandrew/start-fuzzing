//! Prints what the part does with random pairs of Typst documents.
use typdiff::{diff::diff, parse::parse, render::render};

const PIECES: &[&str] = &[
    "= ", "== ", "- ", "+ ", "3. ", "/ term: ", "word", "other", "a b", " ", " ", "\n", "\n", "\n\n",
    "$x$", "$ x + y $", "`raw`", "```\ncode\n```", "#f(1)", "#let x = 1", "#image(\"a\")", "<lab>",
    "@ref", "*bold*", "_em_", "// note\n", "/* c */", "\\", "[", "]", "#[a]", "é", "https://a.b",
];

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
        let old: Vec<&str> = (0..pick(14)).map(|_| PIECES[pick(PIECES.len())]).collect();
        let mut new = old.clone();
        for _ in 0..pick(4) {
            let at = pick(new.len() + 1);
            if at < new.len() && pick(2) == 0 {
                new.remove(at);
            } else {
                new.insert(at, PIECES[pick(PIECES.len())]);
            }
        }
        let (old, new) = (old.concat(), new.concat());
        let out = std::panic::catch_unwind(|| {
            let (a, b) = (parse(&old), parse(&new));
            format!("{a:?} {:?}", render(&diff(&a, &b)))
        });
        println!("{}", out.unwrap_or_else(|_| "panic".into()));
    }
}
