#!/usr/bin/env perl
# Summarise a fuzzing log in a few lines, so that nobody has to read the whole log.
# Usage: summarise.pl LOG
# Reads the output of libFuzzer and the tools built on it (cargo-fuzz, Atheris,
# Jazzer.js), and of Go's `go test -fuzz`. Tested with the versions in
# case-study/eval/Dockerfile. If the log holds neither, it says so and exits 2,
# instead of printing numbers it did not find: then read the log itself.
use strict;
use warnings;

my $file = shift @ARGV or die "usage: summarise.pl LOG\n";
open my $fh, '<', $file or die "summarise: cannot open $file: $!\n";

my (%first, %last, $engine, $done_runs, $done_secs, $artifact, $error, $go_fail, $go_ok);
my ($run_secs, $go_seed_fail, $go_elapsed, $go_execs, $go_total, $go_base);
my $want_panic_msg = 0;
while (my $line = <$fh>) {
    $line =~ s/\r?\n\z//;
    # libFuzzer status line: "#4096  pulse  cov: 25 ft: 30 corp: 6/40b lim: 43 exec/s: 2048 rss: 31Mb"
    if ($line =~ /^#(\d+)\s+(INITED|NEW|REDUCE|pulse|DONE|RELOAD)\s+cov: (\d+) ft: (\d+) corp: (\d+)\/\S+.*?exec\/s: (\d+)/) {
        $engine = 'libfuzzer';
        my %s = (runs => $1, cov => $3, ft => $4, corp => $5, rate => $6);
        %first = %s unless %first;
        %last = %s;
    }
    # libFuzzer fork mode: "#1234: cov: 25 ft: 30 corp: 6 exec/s 2048 oom/timeout/crash: 0/0/0 time: 3s job: 2"
    elsif ($line =~ /^#(\d+): cov: (\d+) ft: (\d+) corp: (\d+) exec\/s:? (\d+).*?time: (\d+)s/) {
        $engine = 'libfuzzer';
        my %s = (runs => $1, cov => $2, ft => $3, corp => $4, rate => $5, secs => $6);
        %first = %s unless %first;
        %last = %s;
    }
    elsif ($line =~ /^Done (\d+) runs in (\d+) second/) { $done_runs = $1; $done_secs = $2; $engine //= 'libfuzzer' }
    elsif ($line =~ /Test unit written to (\S+)/) { $artifact //= $1; $engine //= 'libfuzzer' }
    # Go: "fuzz: elapsed: 3s, execs: 325017 (108336/sec), new interesting: 11 (total: 14)"
    elsif ($line =~ /^fuzz: elapsed: (\d+)s, execs: (\d+) \((\d+)\/sec\), new interesting: \d+ \(total: (\d+)\)/) {
        $engine = 'go';
        ($go_elapsed, $go_execs, $go_total) = ($1, $2, $4);
        %last = (rate => $3);
    }
    elsif ($line =~ /^fuzz: elapsed: \d+s, gathering baseline coverage: (\d+)\/\d+ completed/) {
        $engine = 'go'; $go_base = $1;
    }
    elsif ($line =~ /Failing input written to (\S+)/) { $engine = 'go'; $artifact //= $1 }
    elsif ($line =~ /failure while testing seed corpus entry: (\S+)/) { $engine = 'go'; $go_seed_fail //= $1 }
    elsif ($line =~ /^--- FAIL: Fuzz/) { $go_fail = 1 }
    elsif ($line =~ /^(ok|PASS)\b/) { $go_ok = 1 }
    elsif ($line =~ /^run\.sh: fuzzed for (\d+) s/) { $run_secs = $1 }

    # The first message that says what went wrong.
    if (!defined $error) {
        if ($line =~ /(==\d+==\s*ERROR: .*|runtime error: .*|panicked at .*|^panic: .*|Uncaught Exception.*|^\s+\S+_test\.go:\d+: .*|^\w+(?:Error|Exception): .*)/) {
            ($error = $1) =~ s/^\s+//;
            $want_panic_msg = $error =~ /panicked at/;
        }
    } elsif ($want_panic_msg) {
        # Rust prints the panic's message on the line after "panicked at".
        $error .= " $line" if $line =~ /\S/;
        $want_panic_msg = 0;
    }
}

if (!$engine) {
    print "summarise: found no libFuzzer or Go fuzzing output in $file; read the log itself\n";
    exit 2;
}

my $result;
if (defined $artifact && $artifact =~ m{(?:^|/)(crash|timeout|oom|leak|slow-unit)-[^/]*$}) { $result = $1 }
elsif (defined $artifact || $go_seed_fail) { $result = 'crash' }
elsif (defined $error) { $result = 'crash (no input saved)' }
elsif ($go_fail) { $result = 'crash' }
elsif (defined $done_runs || $go_ok) { $result = 'clean' }
else { $result = 'unknown: the run stopped without a final line; read the end of the log' }

print "engine: $engine\n";
if ($engine eq 'libfuzzer') {
    my $runs = $done_runs // $last{runs};
    my $secs = $done_secs // $last{secs} // $run_secs;
    print "inputs: ", ($runs // '?'), "\n";
    print "seconds: ", ($secs // '?'), "\n";
    print "exec/s: ", ($last{rate} // '?'), " (at the last status line)\n";
    if (%first) {
        print "coverage: cov $first{cov} -> $last{cov}, ft $first{ft} -> $last{ft}\n";
        print "corpus: $first{corp} -> $last{corp}\n";
    } else {
        print "coverage: no status line, so the fuzzer never started\n";
    }
} else {
    my $secs = $go_elapsed // $run_secs;
    print "inputs: ", ($go_execs // '?'), "\n";
    print "seconds: ", ($secs // '?'), "\n";
    print "exec/s: ", ($go_execs && $go_elapsed ? int($go_execs / $go_elapsed) : '?'), " (average)\n";
    print "corpus: ", ($go_base // '?'), " -> ", ($go_total // '?'), " (Go reports no coverage count)\n";
}
print "result: $result\n";
print "time to find: ", ($run_secs // '?'), " s of fuzzing\n" if $result ne 'clean' && $result !~ /^unknown/;
print "input: ", ($artifact // $go_seed_fail), "\n" if defined $artifact || $go_seed_fail;
print "error: ", substr($error, 0, 300), "\n" if defined $error;
exit 0;
