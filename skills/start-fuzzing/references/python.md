# Python

`templates/atheris/run.sh` holds the commands below, with the limits. Copy it to `fuzz/run.sh`, with `templates/replay.sh`, and edit the lines marked `EDIT`.

Use [Atheris](https://github.com/google/atheris), which runs on Linux and macOS. Version 3.1.0 has ready-made wheels only for Python 3.12 to 3.14 on x86-64 Linux. Elsewhere pip builds 3.0.0, which refuses to start on Python 3.14, so use 3.12 or 3.13.

```sh
pip install atheris
```

With no ready-made wheel, as on macOS, it builds from source and needs LLVM's Clang: `CLANG_BIN="$(brew --prefix llvm)/bin/clang" pip install atheris`. A build for a Python version other than the active one fails, so match them.

```python
import sys

import atheris

with atheris.instrument_imports(include=["mypackage"]):
    from mypackage import parser


def test_one_input(data):
    text = atheris.FuzzedDataProvider(data).ConsumeUnicodeNoSurrogates(256)
    try:
        value = parser.parse(text)
    except parser.ParseError:
        return
    assert parser.parse(str(value)) == value


atheris.enabled_hooks.add("RegEx")
atheris.enabled_hooks.add("str")
atheris.Setup(sys.argv, test_one_input)
atheris.Fuzz()
```

```sh
mkdir -p corpus crashes
python fuzz_parser.py -max_total_time=60 -rss_limit_mb=1024 -timeout=5 \
    -artifact_prefix=crashes/ -max_len=1024 -dict=parser.dict corpus/
```

- **`exec/s: 0`** on the first few lines is normal. Judge the speed from the last line.
- **Catch only the documented error.** `except Exception` hides every bug. A `KeyError`, `IndexError`, or `RecursionError` from a parser that promises `ParseError` is a finding.
- **The two hooks** give feedback from `re` and from `str.startswith`. Without them or a dictionary, a toy that matched `key=` found nothing in 9.7 million inputs. Either one found the bug within seconds.
- **`RecursionError`** on nested input is common. Ask whether the input can come from outside before you rate it.
- **Never pass generated input** to `eval`, `exec`, `pickle`, `subprocess`, or a file path.
- **C extensions** need a build with sanitisers. Follow Atheris's own guide.

If Atheris will not install, [Hypothesis](https://hypothesis.readthedocs.io/) is the fallback. It has no coverage guidance, but it needs no compiler, and its `st.text()` and `@given` properties run in the ordinary tests.
