package Paimon::Catalog;

use strict;
use warnings;

use Paimon::Utils::Check qw/require_nonempty_scalar/;
use Paimon::Utils::DEBUG qw/stop/;

# Line drawing pieces: the connector in front of a node, and the column block
# inherited by the children of a last or non-last node.
my %scaffold = (
    branch => '├── ',
    ending => '└── ',
    indent => '    ',
    long   => '│   ',
);

# Blank columns between the file and its name.
my $separator = '    ';

# Only ever builds an empty root; child nodes are created and attached by
# subtree().
sub new {
    my ($class, @args) = @_;

    stop("new: takes no arguments.") if (@args);

    my $self = {
        parent   => undef,
        file     => '',
        name     => '',
        subtrees => [],
        is_last  => 1,
    };

    bless $self, $class;
    return $self;
}

sub subtree {
    my ($self, $file, $name) = @_;

    require_nonempty_scalar($file, '$file');
    require_nonempty_scalar($name, '$name');

    my $tree = ref($self)->new();
    $tree->{parent} = $self;
    $tree->{file}   = $file;
    $tree->{name}   = $name;

    if (@{ $self->{subtrees} }) {
        $self->{subtrees}->[-1]->{is_last} = 0;
    }
    push @{ $self->{subtrees} }, $tree;

    return $tree;
}

# One line per descendant, depth-first. The indentation travels on the stack,
# so dumping neither writes to the tree nor recurses.
sub dump_catalog {
    my ($self) = @_;

    my $out   = "";
    my @stack = map { [ '', $_ ] } reverse @{ $self->{subtrees} };

    while (my $next = pop @stack) {
        my ($prefix, $tree) = @{$next};

        my $branch       = $tree->{is_last} ? $scaffold{ending} : $scaffold{branch};
        my $child_prefix = $prefix . ($tree->{is_last} ? $scaffold{indent} : $scaffold{long});

        $out .= $prefix . $branch . $tree->{file} . $separator . $tree->{name} . "\n";

        push @stack, map { [ $child_prefix, $_ ] } reverse @{ $tree->{subtrees} };
    }
    return $out;
}

1;
