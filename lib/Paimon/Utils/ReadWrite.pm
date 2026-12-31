package Paimon::Utils::ReadWrite;

use strict;
use warnings;

use File::Basename qw/dirname/;

use lib dirname(__FILE__) . "/../../vendor/lib/perl5";
use YAML::PP;
use YAML::PP::Common qw(PRESERVE_ORDER);

use Paimon::Utils::Check qw(
    require_all_defined_scalars
    require_all_scalars
    require_file
    require_nonempty_scalar
    require_only_keys
    require_ref
);
use Paimon::Utils::DEBUG qw/stop/;
use Paimon::Utils::PATH  qw/real_path/;

require Exporter;
our @ISA    = qw(Exporter);
our @EXPORT = qw(
    filter_lines
    read_lines
    read_shell
    read_table
    read_yaml
    write_lines
    write_shell
    write_yaml
);

sub read_lines {
    my ($file, %opts) = @_;

    $file = real_path($file, must_work => 1);

    require_file($file, '$file');
    require_only_keys(\%opts, [qw(filter filter_blank trim)], "opts");

    $opts{filter}       //= [];
    $opts{filter_blank} //= 1;
    $opts{trim}         //= 1;

    require_all_defined_scalars($opts{filter}, '$opts{filter}');

    my @filters = @{ $opts{filter} };
    push @filters, '^\s*$' if ($opts{filter_blank});

    open my $fh, "<", $file or stop("read_lines: cannot open '$file': $!");
    my @lines;
    while (my $line = <$fh>) {
        chomp $line;
        $line =~ s/^\s+|\s+$//g if ($opts{trim});

        my $matches = grep { $line =~ /$_/ } @filters;
        next if ($matches);

        push @lines, $line;
    }
    close $fh;

    return \@lines;
}

sub write_lines {
    my ($file, $arr) = @_;

    require_nonempty_scalar($file, '$file');
    require_all_scalars($arr, "\$arr");

    open my $fh, ">", $file or stop("write_lines: cannot open '$file': $!");
    print $fh "$_\n" foreach (@{$arr});
    close $fh;

    return 1;
}

# Use YAML::PP::Common::PRESERVE_ORDER
sub _yaml_pp {
    my $pp = YAML::PP->new(preserve => PRESERVE_ORDER);
    return $pp;
}

sub read_yaml {
    my ($file) = @_;

    $file = real_path($file, must_work => 1);

    require_file($file, '$file');

    my $pp = _yaml_pp();

    my $data = $pp->load_file($file);
    return $data;
}

sub write_yaml {
    my ($file, $data) = @_;

    my $pp = _yaml_pp();

    open my $fh, ">:encoding(UTF-8)", $file or stop("write_yaml: cannot open '$file': $!");
    $pp->dump_file($fh, $data);
    close $fh;

    return 1;
}

sub read_table {
    my ($file, %opts) = @_;

    $file = real_path($file, must_work => 1);

    require_file($file, '$file');
    require_only_keys(\%opts, [qw(sep header)], "opts");

    $opts{sep}    //= "\t";
    $opts{header} //= 0;

    my $sep  = $opts{sep};
    my $skip = $opts{header} ? 1 : 0;

    my @table;
    my $ncol;
    open my $fh, "<", $file or stop("read_table: cannot open '$file' for reading: $!");
    while (<$fh>) {
        s/\r?\n\z//;

        my @cells = split /\Q$sep\E/, $_, -1;

        if (!defined $ncol) {
            $ncol = scalar @cells;
            next if ($skip);
        }

        my $n = scalar @cells;
        if ($n != $ncol) {
            stop("read_table: line $. has $n columns, but the first line has $ncol columns.");
        }

        push @table, \@cells;
    }
    close $fh;

    return \@table;
}

sub read_shell {
    my ($file, $filters) = @_;

    require_all_defined_scalars($filters, '$filters');

    return read_lines($file, filter => $filters);
}

sub write_shell {
    my ($file, $cmds) = @_;

    require_nonempty_scalar($file, '$file');
    require_all_scalars($cmds, '$cmds');

    open my $fh, ">", $file or stop("write_shell: cannot open '$file': $!");
    print $fh "#!/bin/bash\n";
    print $fh "set -euo pipefail\n";
    foreach my $cmd (@{$cmds}) {
        next if (!defined $cmd || $cmd eq '');
        print $fh "$cmd\n";
    }
    close $fh;

    return 1;
}

sub filter_lines {
    my ($lines, $patterns) = @_;

    require_all_defined_scalars($lines,    '$lines');
    require_all_defined_scalars($patterns, '$patterns');

    my @kept;
    foreach my $line (@{$lines}) {
        my $matches = grep { $line =~ /$_/ } @{$patterns};
        push @kept, $line unless ($matches);
    }

    return \@kept;
}

1;
