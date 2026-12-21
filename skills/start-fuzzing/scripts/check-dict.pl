#!/usr/bin/env perl
# Check a libFuzzer or AFL++ dictionary before a run uses it.
# Usage: check-dict.pl FILE
# A line is blank, a comment that starts with '#', or an optional name and '=',
# then one token in double quotes. Inside the quotes, only printable ASCII is
# allowed, and the only escapes are \\, \", and \xNN. libFuzzer refuses to start
# on a bad line; AFL++ drops it, and drops raw non-ASCII bytes, without a word.
# Prints each error and warning with its line number, then the number of tokens.
# Exits 1 if any line is invalid.
use strict;
use warnings;

my $file = shift @ARGV or die "usage: check-dict.pl FILE\n";
open my $fh, '<:raw', $file or die "check-dict: cannot open $file: $!\n";

my ($tokens, $errors, %seen) = (0, 0);
while (my $line = <$fh>) {
    my $n = $.;
    $line =~ s/\r?\n\z//;
    next if $line =~ /^\s*(#.*)?$/;
    if ($line !~ /^\s*(?:[A-Za-z0-9_]+\s*=\s*)?"((?:[\x20\x21\x23-\x5b\x5d-\x7e]|\\\\|\\"|\\x[0-9A-Fa-f]{2})*)"\s*$/) {
        my $why = $line =~ /[^\x00-\x7f]/ ? 'a byte outside ASCII: write it as \xNN'
                : $line =~ /\\[^\\"x]/   ? 'an escape other than \\\\, \\", or \xNN'
                : $line =~ /\\x(?![0-9A-Fa-f]{2})/ ? '\x needs two hex digits'
                : 'not a quoted token';
        print "line $n: $why\n";
        $errors++;
        next;
    }
    my $raw = $1;
    (my $bytes = $raw) =~ s/\\x([0-9A-Fa-f]{2})|\\(["\\])/defined $1 ? chr(hex $1) : $2/ge;
    my $len = length $bytes;
    $tokens++;
    print "line $n: warning: empty token\n" if $len == 0;
    print "line $n: warning: one byte; the fuzzer tries those alone\n" if $len == 1;
    print "line $n: warning: $len bytes; split a token over 16 bytes into its parts\n" if $len > 16;
    print "line $n: warning: same token as line $seen{$bytes}\n" if exists $seen{$bytes};
    $seen{$bytes} //= $n;
}
print "$tokens tokens, $errors invalid lines\n";
print "warning: over 100 tokens; the fuzzer spends a share of its changes on each\n" if $tokens > 100;
exit($errors ? 1 : 0);
