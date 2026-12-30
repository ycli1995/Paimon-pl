package Paimon::Options;

use strict;
use warnings;

use Paimon::Utils::Check     qw/require_ref/;
use Paimon::Utils::DEBUG     qw/stop/;
use Paimon::Utils::ReadWrite qw/read_lines/;

require Exporter;
our @ISA    = qw(Exporter);
our @EXPORT = qw(
    get_defaults
    norm_option_array
);

sub get_defaults {
    my ($opts, $defaults) = @_;

    require_ref($opts,     'HASH', '$opts');
    require_ref($defaults, 'HASH', '$defaults');
    foreach (keys %{$defaults}) {
        $opts->{$_} //= $defaults->{$_};
    }

    return;
}

sub norm_option_array {
    my ($opt) = @_;

    # An empty value
    return [] if (!defined $opt);
    return [] if (!ref($opt) && $opt eq '');

    # A list of options, flattened recursively
    if (ref($opt) eq 'ARRAY') {
        my @opts = map { @{ norm_option_array($_) } } @{$opt};
        return \@opts;
    }

    if (ref($opt)) {
        my $type = ref($opt);
        stop("norm_option_array: unsupported reference type '$type'");
    }

    # A list file
    return read_lines($opt) if (-f $opt);

    # A string separated by ',', empty values dropped
    my @opts = split /,/, $opt;
    s/^\s+|\s+$//g foreach (@opts);
    return [ grep { $_ ne '' } @opts ];
}

1;
