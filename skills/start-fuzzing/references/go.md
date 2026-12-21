# Go

`templates/go/run.sh` holds the commands below, with the limits. Copy it to `fuzz/run.sh`, with `templates/replay.sh`, and edit the lines marked `EDIT`.

Fuzzing is part of `go test`. Put the target in a `_test.go` file beside the code.

```go
func FuzzParse(f *testing.F) {
	for _, seed := range []string{"", "key=1", "true", "{}", "\"\\u0000\""} {
		f.Add(seed)
	}
	f.Fuzz(func(t *testing.T, s string) {
		v, err := Parse(s)
		if err != nil {
			return
		}
		again, err := Parse(v.String())
		if err != nil || !reflect.DeepEqual(v, again) {
			t.Fatalf("round trip: %q became %q", s, v.String())
		}
	})
}
```

```sh
GOMEMLIMIT=1GiB go test -run='^$' -fuzz='^FuzzParse$' -fuzztime=60s \
    -fuzzminimizetime=200x -parallel=1 ./parser
```

- **Seeds matter more than in other languages.** Go's fuzzer has no dictionary, so every keyword and magic value needs to appear in an `f.Add`.
- **One target at a time.** `-fuzz` must match a single target in a single package.
- **Crashes** are minimised for you and saved in `testdata/fuzz/FuzzParse/`. An ordinary `go test` then runs them, so commit the file with the fix.
- **`GOMEMLIMIT` is soft.** Cap the whole run as well if the code can allocate from a length in the input.
- **Dependencies are instrumented too**, with no setting to exclude them.
- **Always set `-fuzzminimizetime`.** By default, Go spends up to 60 s shrinking each new input, and shows `0/sec` while it does. On a toy, a 25 s run stalled at 9 s and passed. With `200x`, it found the bug in 2.3 s.
- **Watch the rate.** If it still shows `0/sec`, the code hangs on some input.
- **The corpus** lives in Go's cache, under `go env GOCACHE`, and stays between runs. Step 5 of the skill asks for an empty corpus, and Go always runs the `f.Add` seeds and `testdata/fuzz/`. So put the `f.Add` loop inside `if os.Getenv("FUZZ_NO_SEEDS") == ""`, delete `testdata/fuzz/FuzzParse` from the temporary copy, and run there with `FUZZ_NO_SEEDS=1` and `GOCACHE` set to a new folder. Go prints `warning: starting with empty corpus` when it worked.
- **Goroutines**: wait for every one before the function returns. Add `-race` for shared state.

Coverage guidance needs amd64 or arm64.
