package Paimon::Utils::Check;

use strict;
use warnings;

use Scalar::Util qw(blessed looks_like_number reftype refaddr);

use Paimon::Utils::DEBUG qw(stop);

require Exporter;
our @ISA    = qw(Exporter);
our @EXPORT = qw(
    enum
    in_range
    is_all_defined_scalars
    is_all_scalars
    is_finite
    is_int
    is_nonempty
    is_nonempty_scalar
    require_all_defined_scalars
    require_all_nonempty
    require_all_nonempty_scalars
    require_all_scalars
    require_defined
    require_dir
    require_enum
    require_file
    require_finite
    require_key
    require_key_defined
    require_keys
    require_keys_defined
    require_nonempty
    require_nonempty_scalar
    require_numeric
    require_only_keys
    require_ref
    require_scalar
);

# Label used at the head of every validation error: the first frame outside
# this package, followed by every validator frame inside it, in call order,
# e.g. "build -> require_key -> require_ref".
sub _func_chain {
    my @names;

    for (my $i = 1 ; $i <= 64 ; $i++) {
        my @frame = caller($i);
        last unless (@frame);

        my $sub = $frame[3];
        last unless (defined $sub);

        push @names, (split /::/, $sub)[-1];
        last unless ($sub =~ /^Paimon::Utils::Check::/);
    }

    return 'main' unless (@names);
    return join(' -> ', reverse @names);
}

# Build the hash-access label for a key validator. $name is the bare hash
# variable name without a sigil; for example, $name 'opts' and $key 'name'
# render as '$opts->{name}'.
sub _key_path {
    my ($name, $key) = @_;

    return '$' . $name . '->{' . $key . '}';
}

sub require_defined {
    my ($value, $name) = @_;
    return if (defined $value);

    my $func = _func_chain();
    stop("$func: $name must be defined.");
}

sub require_dir {
    my ($path, $name) = @_;

    my $func = _func_chain();

    stop("$func: $name must be a non-empty string.")          unless (is_nonempty_scalar($path));
    stop("$func: $name must be an existing directory: $path") unless (-e $path);
    stop("$func: $name is not a directory: $path")            unless (-d $path);

    return;
}

sub require_file {
    my ($path, $name) = @_;

    my $func = _func_chain();

    stop("$func: $name must be a non-empty string.")     unless (is_nonempty_scalar($path));
    stop("$func: $name must be an existing file: $path") unless (-e $path);
    stop("$func: $name is not a file: $path")            unless (-f $path);

    return;
}

sub is_nonempty {
    my ($value) = @_;

    # Follow SCALAR/REF indirection one level at a time. Such a chain can
    # only loop when it reaches a reference already visited (as in
    # $x = \$x), so remembering the addresses seen so far stops a cycle
    # without limiting the depth of legitimate chains.
    my %seen;
    while (1) {
        my $type = reftype($value);

        return 1 if (defined $type && $type eq 'CODE');
        return scalar(@{$value})      ? 1 : 0 if (defined $type && $type eq 'ARRAY');
        return scalar(keys %{$value}) ? 1 : 0 if (defined $type && $type eq 'HASH');
        last unless (defined $type && ($type eq 'SCALAR' || $type eq 'REF'));

        return 0 if ($seen{ refaddr($value) }++);
        $value = $$value;
    }

    return (!ref($value) && defined($value) && $value ne '') ? 1 : 0;
}

sub require_nonempty {
    my ($value, $name) = @_;
    return if (is_nonempty($value));

    my $func = _func_chain();
    stop("$func: $name must be non-empty.");
}

sub require_numeric {
    my ($value, $name) = @_;
    return if (looks_like_number($value));

    my $func = _func_chain();
    stop("$func: $name must be a number.");
}

sub is_int {
    my ($value) = @_;
    return 1 if looks_like_number($value) && $value == int($value);
    return 0;
}

sub is_finite {
    my ($value) = @_;
    return 0 unless (looks_like_number($value));
    return 0 if ($value != $value);        # NaN
    return 0 if (abs($value) == 'Inf');    # +/-Inf, including overflow
    return 1;
}

sub require_finite {
    my ($value, $name) = @_;

    require_numeric($value, $name);
    return if (is_finite($value));

    my $func = _func_chain();
    stop("$func: $name must be a finite number.");
}

sub enum {
    my ($value, $allowed) = @_;
    require_ref($allowed, "ARRAY", "\$allowed");
    require_nonempty($allowed, "\$allowed");

    return 0 unless (defined $value);
    foreach my $allowed_value (@{$allowed}) {
        next unless (defined $allowed_value);
        return 1 if ($allowed_value eq $value);
    }
    return 0;
}

sub require_enum {
    my ($value, $allowed, $name) = @_;
    return if (enum($value, $allowed));

    my $func = _func_chain();

    my @defined_allowed = grep { defined } @{$allowed};
    if (@defined_allowed != @{$allowed}) {
        warn "$func: undefined allowed values are omitted from the" . " error list.\n";
    }

    my $list = join(', ', @defined_allowed);
    stop("$func: $name must be one of $list.");
}

sub in_range {

    my ($value, $range) = @_;

    my $func = _func_chain();

    # Validate input.
    require_numeric($value, '$value');
    require_nonempty_scalar($range, '$range');

    # Parse interval.
    my ($left, $min, $max, $right) = $range =~ /^\s*([\[(])\s*(.*?)\s*,\s*(.*?)\s*([\])])\s*$/;
    unless (defined $left) {
        stop("$func: invalid range '$range': expected e.g. '[0, 1)' or '(-Inf, Inf)'.");
    }

    # Normalize boundaries.
    for ($min, $max) {
        s/^\s+|\s+$//g;
    }

    # Validate numeric bounds.
    require_numeric($min, '$min');
    require_numeric($max, '$max');

    my $min_infinite = !is_finite($min);
    my $max_infinite = !is_finite($max);

    # Validate the direction and endpoint shape of infinite bounds.
    if ($min_infinite && $min < 0) {
        stop("$func: -Inf must use an open boundary.") unless ($left eq '(');
    } elsif ($min_infinite) {
        stop("$func: invalid range '$range': lower infinite bound must be -Inf.");
    }

    if ($max_infinite && $max > 0) {
        stop("$func: Inf must use an open boundary.") unless ($right eq ')');
    } elsif ($max_infinite) {
        stop("$func: invalid range '$range': upper infinite bound must be Inf.");
    }

    # Validate ordering and open singleton intervals. Infinite singletons are
    # rejected by the endpoint-direction checks above.
    if ($min > $max) {
        stop("$func: invalid range '$range': min > max.");
    }
    if ($min == $max && ($left eq '(' || $right eq ')')) {
        stop("$func: invalid range '$range': empty interval.");
    }

    # Check lower bound.
    return 0 if ($left eq '[' ? $value < $min : $value <= $min);

    # Check upper bound.
    return 0 if ($right eq ']' ? $value > $max : $value >= $max);

    return 1;
}

# Names ref() can return; they are reference types, never class names.
my %REF_TYPE = map { $_ => 1 } qw(ARRAY CODE FORMAT GLOB HASH IO LVALUE REF SCALAR VSTRING);

sub require_ref {
    my ($var, $expected_ref, $name) = @_;

    require_nonempty_scalar($expected_ref, '$expected_ref');

    my $class = blessed($var);
    if ($class) {
        return if (!$REF_TYPE{$expected_ref} && $var->isa($expected_ref));
    } else {
        return if (ref($var) eq $expected_ref);
    }

    my $func = _func_chain();
    if ($REF_TYPE{$expected_ref}) {
        stop("$func: <$name> must be a reference of type '$expected_ref'.");
    }
    stop("$func: <$name> must be a reference of class '$expected_ref'.");
}

sub is_nonempty_scalar {
    my ($value) = @_;
    return 0 unless (defined $value);
    return 0 if (ref $value);
    return length($value) ? 1 : 0;
}

sub require_nonempty_scalar {
    my ($value, $name) = @_;
    return if (is_nonempty_scalar($value));

    my $func = _func_chain();
    stop("$func: $name must be a non-empty scalar.");
}

sub require_scalar {
    my ($value, $name) = @_;
    return unless (ref $value);

    my $func = _func_chain();
    stop("$func: $name must be a scalar.");
}

sub require_all_nonempty {
    my ($values, $name) = @_;

    require_ref($values, "ARRAY", '$values');

    my $func = _func_chain();
    foreach (@{$values}) {
        next if (is_nonempty($_));
        stop("$func: $name must contain only non-empty elements.");
    }

    return;
}

sub require_all_nonempty_scalars {
    my ($values, $name) = @_;

    require_ref($values, "ARRAY", '$values');

    my $func = _func_chain();
    foreach (@{$values}) {
        next if (is_nonempty_scalar($_));
        stop("$func: $name must contain only non-empty scalars.");
    }

    return;
}

sub is_all_scalars {
    my ($values) = @_;

    return 0 unless (ref($values) eq 'ARRAY');
    foreach (@{$values}) {
        return 0 if (ref $_);
    }
    return 1;
}

sub is_all_defined_scalars {
    my ($values) = @_;

    return 0 unless (ref($values) eq 'ARRAY');
    foreach (@{$values}) {
        return 0 if (!defined $_ || ref $_);
    }
    return 1;
}

sub require_all_scalars {
    my ($values, $name) = @_;

    require_ref($values, "ARRAY", '$values');
    return if (is_all_scalars($values));

    my $func = _func_chain();
    stop("$func: $name must contain only scalars.");
}

sub require_all_defined_scalars {
    my ($values, $name) = @_;

    require_ref($values, "ARRAY", '$values');
    return if (is_all_defined_scalars($values));

    my $func = _func_chain();
    stop("$func: $name must contain only defined scalars.");
}

sub require_key {
    my ($opts, $key, $name) = @_;

    require_ref($opts, "HASH", "\$opts");
    require_nonempty_scalar($key, '$key');

    return if (exists $opts->{$key});

    my $func = _func_chain();
    stop("$func: " . _key_path($name, $key) . " is required.");
}

sub require_keys {
    my ($opts, $keys, $name) = @_;

    require_ref($opts, "HASH", "\$opts");
    require_all_nonempty_scalars($keys, "\$keys");

    my $func = _func_chain();
    foreach my $key (@{$keys}) {
        next if (exists $opts->{$key});
        stop("$func: " . _key_path($name, $key) . " is required.");
    }
    return;
}

sub require_keys_defined {
    my ($opts, $keys, $name) = @_;

    require_ref($opts, "HASH", "\$opts");
    require_all_nonempty_scalars($keys, "\$keys");

    my $func = _func_chain();
    foreach my $key (@{$keys}) {
        my $key_str = _key_path($name, $key);
        stop("$func: $key_str is required.")     unless (exists $opts->{$key});
        stop("$func: $key_str must be defined.") unless (defined $opts->{$key});
    }
    return;
}

sub require_key_defined {
    my ($opts, $key, $name) = @_;

    require_ref($opts, "HASH", "\$opts");
    require_nonempty_scalar($key, '$key');

    my $func    = _func_chain();
    my $key_str = _key_path($name, $key);
    stop("$func: $key_str is required.") unless (exists $opts->{$key});

    return if (defined $opts->{$key});

    stop("$func: $key_str must be defined.");
}

sub require_only_keys {
    my ($opts, $allowed, $name) = @_;

    require_ref($opts,    "HASH",  "\$opts");
    require_ref($allowed, "ARRAY", "\$allowed");
    require_nonempty($allowed, "\$allowed");
    require_all_nonempty_scalars($allowed, "\$allowed");

    my %allowed = map { $_ => 1 } @{$allowed};
    my $list    = join(', ', @{$allowed});
    my $func    = _func_chain();

    foreach my $key (sort keys %{$opts}) {
        next if ($allowed{$key});
        stop("$func: " . _key_path($name, $key) . " is not an allowed option ($list).");
    }
    return;
}

1;
