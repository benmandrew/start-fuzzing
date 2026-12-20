//! A small target for gawain, to test the scorer on a compiled language.
#![no_main]
use gawain::ltl::Formula;

libfuzzer_sys::fuzz_target!(|text: &str| {
    if text.len() > 60 {
        return;
    }
    if let Ok(f) = text.parse::<Formula>() {
        assert_eq!(f.to_string().parse::<Formula>().as_ref(), Ok(&f));
    }
});
