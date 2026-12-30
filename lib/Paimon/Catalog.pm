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
        _parent   => undef,
        _file     => '',
        _name     => '',
        _subtrees => [],
        _is_last  => 1,
    };

    bless $self, $class;
    return $self;
}

# Read-only accessors: a node is created and attached by new() and subtree(),
# and everything outside this package reads it through these instead of the
# hash. There are no setters, because the tree is only ever built downwards.
sub parent {
    my ($self) = @_;
    return $self->{_parent};
}

sub file {
    my ($self) = @_;
    return $self->{_file};
}

sub name {
    my ($self) = @_;
    return $self->{_name};
}

# The children in rendering order; the list belongs to the node, callers only
# read it.
sub subtrees {
    my ($self) = @_;
    return $self->{_subtrees};
}

sub subtree {
    my ($self, $file, $name) = @_;

    require_nonempty_scalar($file, '$file');
    require_nonempty_scalar($name, '$name');

    my $tree = ref($self)->new();
    $tree->{_parent} = $self;
    $tree->{_file}   = $file;
    $tree->{_name}   = $name;

    if (@{ $self->{_subtrees} }) {
        $self->{_subtrees}->[-1]->{_is_last} = 0;
    }
    push @{ $self->{_subtrees} }, $tree;

    return $tree;
}

# One line per descendant, depth-first. The indentation travels on the stack,
# so dumping neither writes to the tree nor recurses.
sub dump_catalog {
    my ($self) = @_;

    my $out   = "";
    my @stack = map { [ '', $_ ] } reverse @{ $self->{_subtrees} };

    while (my $next = pop @stack) {
        my ($prefix, $tree) = @{$next};

        my $branch       = $tree->{_is_last} ? $scaffold{ending} : $scaffold{branch};
        my $child_prefix = $prefix . ($tree->{_is_last} ? $scaffold{indent} : $scaffold{long});

        $out .= $prefix . $branch . $tree->{_file} . $separator . $tree->{_name} . "\n";

        push @stack, map { [ $child_prefix, $_ ] } reverse @{ $tree->{_subtrees} };
    }
    return $out;
}

1;
