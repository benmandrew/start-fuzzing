# JavaScript and TypeScript

`templates/jazzerjs/run.sh` holds the commands below, with the limits. Copy it to `fuzz/run.sh`, with `templates/replay.sh`, and edit the lines marked `EDIT`.

Use [Jazzer.js](https://github.com/CodeIntelligenceTesting/jazzer.js).

```sh
npm install --save-dev @jazzer.js/core
```

```js
// parse.fuzz.js
const { parse, ParseError } = require("./parse.js");

module.exports.fuzz = function (data) {
  const text = data.toString("utf8");
  let value;
  try {
    value = parse(text);
  } catch (error) {
    if (error instanceof ParseError) return;
    throw error;
  }
  const again = JSON.stringify(parse(value.toString()));
  if (again !== JSON.stringify(value)) throw new Error(`round trip: ${text}`);
};
```

```sh
mkdir -p corpus crashes
npx jazzer parse.fuzz.js corpus --includes=src/ --sync -- \
    -artifact_prefix=crashes/ -max_total_time=60 -rss_limit_mb=2048 -timeout=5 -dict=parse.dict
```

An ES module has `export function fuzz(data)` in a `.mjs` file, and the command must name it with its extension. For TypeScript, build first and fuzz the JavaScript that it produces.

- **`--sync`** is faster. Leave it out if the code returns promises.
- **A dictionary is essential.** Write one quoted token to a line, such as `"key="`. Jazzer.js sees `===` and `<`, but not `includes`, `startsWith`, regular expressions, or `Set.has`. A toy that tested `startsWith("key=")` found nothing in 480,000 inputs. With a dictionary it took 885.
- **`--includes`** is a part of a path. `node_modules` is left out unless you name something in it.
- **Promises**: return the promise from `fuzz`, so that the fuzzer waits and sees a rejection.
- **Look for** `undefined` property reads, prototype keys such as `__proto__`, slow regular expressions, and text that breaks out of HTML.
- **Minimise** by deleting chunks in a small script that calls `fuzz` in-process. libFuzzer's own minimiser starts Node again for each try.

[fast-check](https://fast-check.dev/) suits the same properties in the ordinary test run, where a fixed seed keeps them repeatable.
