// Prints what the part does with random word tables.
import { fingerprint, WordTable } from "./web/word-source.js";

let state = Number(process.argv[2]) + 1;
const pick = n => {
  state = (Math.imul(state, 1103515245) + 12345) >>> 0;
  return (state >>> 12) % n;
};
for (let k = 0; k < Number(process.argv[3]); k++) {
  const n = 2 + pick(9), words = 2 + pick(9);
  const par = [-1];
  for (let i = 1; i < n; i++) {
    let p = i - 1;
    while (p > 0 && pick(3) === 0) p = par[p];
    par.push(p);
  }
  const names = par.map((_, i) => `N${pick(20)}-${i}`);
  const head = [], word = [], flag = [], count = [], labelled = new Set();
  for (let i = 0; i < n; i++) {
    const own = new Set(Array.from({ length: pick(5) }, () => pick(words)));
    head.push(own.size);
    let spelt = false;
    for (const w of own) {
      const label = !spelt && !labelled.has(w) && pick(3) === 0;
      if (label) { labelled.add(w); spelt = true; }
      word.push(w);
      flag.push((pick(4) ? 1 : 0) | (pick(2) ? 2 : 0) | (label ? 4 : 0));
      count.push(pick(4));
    }
  }
  const tagged = Array.from({ length: words }, () => pick(3) ? 1 + pick(9) : 0);
  const zipf = [], first = 1 + pick(words);
  zipf.push([450, first]);
  if (first < words) zipf.push([150 + 50 * pick(5), words - first]);
  const text = [];
  for (let w = 0; w < words; w++) if (!labelled.has(w)) text.push(`w${pick(50)}_${w}`);
  const extra = [];
  for (let e = pick(4); e > 0; e--) extra.push(1 + pick(n - 1), pick(n));
  const selection = { min_zipf: pick(5), min_dominance: pick(5) / 4, max_rank: 3, min_depth: pick(4),
    target: pick(7), zipf_floor: pick(4), multiword: false };
  let line;
  try {
    const t = new WordTable({ format: 1, nodes: n + (pick(30) === 0), tree: fingerprint(par), selection,
      zipf, tagged, head, word, flag, count, extra, text, categories: {} }, par, names);
    const out = [];
    for (let q = 0; q < 3; q++) {
      const a = t.words(pick(2) ? pick(n + 1) : [pick(n), pick(n)]);
      out.push([a.words, a.zipf, [...a.spell]]);
    }
    line = JSON.stringify([t.size, out]);
  } catch (e) { line = `error ${e.message}`; }
  console.log(line);
}
