package Paimon::DIR;

use strict;
use warnings;

use Cwd        qw(getcwd);
use File::Path qw(make_path);
use File::Spec;

use Paimon::Utils::Check qw(
    require_all_nonempty_scalars
    require_nonempty_scalar
    require_only_keys
    require_ref
);
use Paimon::Utils::DEBUG qw(stop);

our $Ordered = 0;
our $Mkdir   = 0;

my @SUBDIR_OPTS = qw(ordered mkdir);

sub new {
    my ($class, %opts) = @_;

    require_only_keys(\%opts, ['path'], 'opts');

    my $path = $opts{path} // getcwd();
    require_nonempty_scalar($path, '$path');

    return $class->_node(path => File::Spec->canonpath(File::Spec->rel2abs($path)));
}

sub _node {
    my ($class, %arg) = @_;

    return bless {
        _path        => $arg{path},
        _name        => $arg{name},
        _index       => $arg{index} // '',
        _parent      => $arg{parent},
        _child       => {},
        _child_names => [],
        _seq         => 1,
    }, $class;
}

sub _check_child_name {
    my ($func, $name) = @_;

    stop("$func: name must not contain '/': '$name'")    if (index($name, '/') >= 0);
    stop("$func: name must not be '.' or '..': '$name'") if ($name eq '.' || $name eq '..');
    stop("$func: name must not start with a number and a dot: '$name'") if ($name =~ /^\d+\./);

    return;
}

sub subdir {
    my ($self, $names, %opts) = @_;

    $names = [$names] unless (ref $names);
    require_ref($names, 'ARRAY', '$names');
    require_all_nonempty_scalars($names, '$names');

    require_only_keys(\%opts, \@SUBDIR_OPTS, 'opts');
    $opts{ordered} //= $Ordered;
    $opts{mkdir}   //= $Mkdir;

    my %seen;
    foreach my $name (@{$names}) {
        _check_child_name('subdir', $name);

        if ($seen{$name}++ || exists $self->{_child}{$name}) {
            stop("subdir: duplicate child name '$name' under $self->{_path}");
        }
    }

    foreach my $name (@{$names}) {

        my $index = '';
        if ($opts{ordered}) {
            $index = $self->{_seq} . '.';
        }

        my $child = ref($self)->_node(
            path   => File::Spec->catdir($self->{_path}, $index . $name),
            name   => $name,
            index  => $index,
            parent => $self,
        );

        $child->_mkdir_here() if ($opts{mkdir});

        $self->{_child}{$name} = $child;
        push @{ $self->{_child_names} }, $name;

        $self->{_seq}++ if ($opts{ordered});
    }

    return $self;
}

sub get {
    my ($self, $names) = @_;

    stop('get: takes one name or one array reference of names') if (@_ > 2);

    return $self unless (defined $names);

    $names = [$names] unless (ref $names);
    require_ref($names, 'ARRAY', '$names');
    require_all_nonempty_scalars($names, '$names');

    foreach my $name (@{$names}) {
        stop("get: name must not contain '/': '$name'") if (index($name, '/') >= 0);
    }

    my $node = $self;
    foreach my $name (@{$names}) {
        next if ($name eq '.');

        if ($name eq '..') {
            unless (defined $node->{_parent}) {
                stop("get: the root DIR has no parent: $node->{_path}");
            }
            $node = $node->{_parent};
            next;
        }

        my $child = $node->{_child}{$name};
        stop("get: '$name' is not found in DIR: $node->{_path}") unless (defined $child);
        $node = $child;
    }

    return $node;
}

sub want {
    my ($self, $names, %opts) = @_;

    return $self unless (defined $names);

    require_only_keys(\%opts, \@SUBDIR_OPTS, 'opts');

    $names = [$names] unless (ref $names);
    require_ref($names, 'ARRAY', '$names');
    require_all_nonempty_scalars($names, '$names');

    foreach my $name (@{$names}) {
        _check_child_name('want', $name);
    }

    my $node = $self;
    foreach my $name (@{$names}) {
        if (exists $node->{_child}{$name}) {
            $node = $node->{_child}{$name};
            next;
        }

        $node->subdir($name, %opts);
        $node = $node->{_child}{$name};
    }

    return $node;
}

sub path {
    my ($self, $names) = @_;

    stop('path: takes one name or one array reference of names') if (@_ > 2);

    return $self->{_path} unless (defined $names);
    return $self->get($names)->{_path};
}

sub parent {
    my ($self) = @_;
    return $self->{_parent};
}

sub name {
    my ($self) = @_;
    return $self->{_name};
}

sub index {
    my ($self) = @_;
    return $self->{_index};
}

sub child_names {
    my ($self) = @_;
    return $self->{_child_names};
}

sub mkdir {
    my ($self, %opts) = @_;

    require_only_keys(\%opts, ['recursive'], 'opts');
    $opts{recursive} //= 1;

    my $created = $self->_mkdir_here();

    return $created unless ($opts{recursive});

    foreach my $name (@{ $self->{_child_names} }) {
        $created += $self->{_child}{$name}->mkdir(recursive => 1);
    }

    return $created;
}

sub _mkdir_here {
    my ($self) = @_;

    my $error;
    my @created = make_path($self->{_path}, { error => \$error });

    if (defined $error && @{$error}) {
        my $reasons = join('; ', map { join(': ', %{$_}) } @{$error});
        stop("mkdir: cannot create directory: $reasons");
    }

    return scalar(@created);
}

1;
