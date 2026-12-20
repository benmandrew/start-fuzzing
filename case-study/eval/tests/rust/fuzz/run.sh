cd /work && mkdir -p fuzz/crashes && rm -rf /tmp/seeds /tmp/corpus && mkdir /tmp/seeds /tmp/corpus
i=0; for s in 'G (a -> X b)' 'a U !b' '!a & b | c1' 'X[!] a <-> F b' 'a R false'; do i=$((i+1)); echo "$s" >/tmp/seeds/$i; done
cargo fuzz build ltl 2>&1 && cargo fuzz run ltl /tmp/corpus /tmp/seeds -- -max_total_time="$1" -artifact_prefix=/work/fuzz/crashes/
