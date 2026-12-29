use strict;
use warnings;
use Test::More;
use File::Spec::Functions qw(catfile);
use File::Temp            qw(tempdir);
use lib "lib";
use Paimon::Utils::Check;

# Helpers ############################
# In-file test classes; keeps these tests independent of other project modules
{

    package TestClass;

    sub new {
        my ($class) = @_;
        return bless {}, $class;
    }

    package TestClass::Other;

    sub new {
        my ($class) = @_;
        return bless {}, $class;
    }

    package TestClass::Child;

    our @ISA = ('TestClass');

    sub new {
        my ($class) = @_;
        return bless {}, $class;
    }
}

# Failure assertion helper. It only verifies that an exception is thrown.
sub dies_for {
    my $code = shift;
    my $desc = pop;

    eval { $code->() };
    ok($@, "$desc: dies");
}

# require_ref ########################
subtest 'require_ref - plain references' => sub {
    my $scalar = 'value';
    open my $fh, '<', $0 or die "cannot open $0: $!";

    my @valid_cases = (
        [ [],       'ARRAY',  'an arrayref' ],
        [ {},       'HASH',   'a hashref' ],
        [ \$scalar, 'SCALAR', 'a scalar reference' ],
        [ sub { },  'CODE',   'a coderef' ],
        [ $fh,      'GLOB',   'a filehandle glob' ],
        [ \[],      'REF',    'a reference to an arrayref' ],
    );

    foreach my $case (@valid_cases) {
        my ($value, $type, $desc) = @{$case};
        is(
            require_ref($value, $type, 'values'), undef,
            "require_ref accepts $desc"
        );
    }
    close $fh;

    my @invalid_cases = (
        [ {},       'ARRAY', 'values',  'wrong ref type' ],
        [ 'scalar', 'HASH',  'options', 'non-reference value' ],
        [ \$scalar, 'ARRAY', 'values',  'a scalar reference expected as ARRAY' ],
        [ sub { },  'HASH',  'values',  'a coderef expected as HASH' ],
    );

    foreach my $case (@invalid_cases) {
        my ($value, $type, $name, $desc) = @{$case};
        dies_for(
            sub { require_ref($value, $type, $name) },
            "require_ref dies for $desc"
        );
    }
};

subtest 'require_ref - invalid expected reference kinds' => sub {
    my @cases = (
        [ undef, 'an undefined expected type' ],
        [ '',    'an empty expected type' ],
        [ [],    'a reference expected type' ],
    );

    foreach my $case (@cases) {
        my ($expected, $desc) = @{$case};
        dies_for(
            sub { require_ref([], $expected, '$value') },
            "require_ref dies for $desc"
        );
    }
};

subtest 'require_ref - blessed references' => sub {
    my $object = TestClass->new();
    my $child  = TestClass::Child->new();

    my $blessed_array = bless [], 'TestArray';

    my @valid_cases = (
        [ $object, 'TestClass',        'an object expected as its own class' ],
        [ $child,  'TestClass',        'an object expected as an ancestor class' ],
        [ $child,  'TestClass::Child', 'an object expected as its own class name' ],
    );

    foreach my $case (@valid_cases) {
        my ($value, $type, $desc) = @{$case};
        is(
            require_ref($value, $type, 'object'), undef,
            "require_ref accepts $desc"
        );
    }

    my @invalid_cases = (
        [ $object, 'HASH',             'object', 'a blessed hash when expected as HASH' ],
        [ $object, 'TestClass::Child', 'object', 'a base object expected as a subclass' ],
        [
            $object, 'TestClass::Other', 'object',
            'a blessed reference expected as an unrelated class'
        ],
        [ $blessed_array, 'ARRAY', 'values', 'a blessed array when expected as ARRAY' ],
    );

    foreach my $case (@invalid_cases) {
        my ($value, $type, $name, $desc) = @{$case};
        dies_for(
            sub { require_ref($value, $type, $name) },
            "require_ref rejects $desc"
        );
    }
};

# require_key ########################
subtest 'require_key - existing keys' => sub {
    my $opts = { key1 => 'value1', key2 => undef, key3 => '', key4 => 0 };

    my @cases = (
        [ 'key1', 'an existing key and returns nothing' ],
        [ 'key2', 'an existing undefined value' ],
        [ 'key3', 'an existing empty value' ],
        [ 'key4', 'an existing false value' ],
    );

    foreach my $case (@cases) {
        my ($key, $desc) = @{$case};
        is(
            require_key($opts, $key, 'opts'), undef,
            "require_key accepts $desc"
        );
    }
};

subtest 'require_key - missing key label' => sub {
    my $opts = { key1 => 'value1' };

    dies_for(
        sub { require_key($opts, 'nonexistent', 'opts') },
        'require_key dies for missing key'
    );
};

subtest 'require_key - invalid options' => sub {
    dies_for(
        sub { require_key('not_hash', 'key', 'opts') },
        'require_key dies for non-hashref'
    );
};

subtest 'require_key - invalid key names' => sub {
    my $opts = { '' => 'value' };

    my @cases = (
        [ undef, 'an undefined key before hash lookup' ],
        [ '',    'an empty key even when the hash key exists' ],
    );

    foreach my $case (@cases) {
        my ($key, $desc) = @{$case};
        dies_for(
            sub { require_key($opts, $key, 'opts') },
            "require_key dies for $desc"
        );
    }
};

# require_key_defined ################
subtest 'require_key_defined - defined values' => sub {
    my $opts = { key1 => 'value1', key3 => 0, key4 => '' };

    my @cases = (
        [ 'key1', 'a defined key and returns nothing' ],
        [ 'key3', '0' ],
        [ 'key4', 'an empty string' ],
    );

    foreach my $case (@cases) {
        my ($key, $desc) = @{$case};
        is(
            require_key_defined($opts, $key, 'opts'), undef,
            "require_key_defined accepts $desc"
        );
    }

    my @returned = require_key_defined($opts, 'key1', 'opts');
    is(scalar @returned, 0, 'require_key_defined returns an empty list in list context');
};

subtest 'require_key_defined - missing or undefined values' => sub {
    my $opts = { key2 => undef };

    my @cases = (
        [ 'key2',        'a key with an undef value' ],
        [ 'nonexistent', 'a missing key' ],
    );

    foreach my $case (@cases) {
        my ($key, $desc) = @{$case};
        dies_for(
            sub { require_key_defined($opts, $key, 'opts') },
            "require_key_defined dies for $desc"
        );
    }
};

subtest 'require_key_defined - invalid options' => sub {
    dies_for(
        sub { require_key_defined('not_hash', 'key', 'opts') },
        'require_key_defined dies for non-hashref'
    );
};

subtest 'require_key_defined - invalid key names' => sub {
    my $opts = { '' => 'value' };

    my @cases = (
        [ undef, 'an undefined key before hash lookup' ],
        [ '',    'an empty key even when its value is defined' ],
    );

    foreach my $case (@cases) {
        my ($key, $desc) = @{$case};
        dies_for(
            sub { require_key_defined($opts, $key, 'opts') },
            "require_key_defined dies for $desc"
        );
    }
};

# require_keys #######################
subtest 'require_keys - existing keys' => sub {
    my $opts = { key1 => 'val1', key2 => 'val2', key3 => '', key4 => undef, key5 => 0 };

    my @cases = (
        [ [ 'key1', 'key2', 'key5' ], 'every key exists' ],
        [ [ 'key3', 'key4' ], 'empty and undefined values, checking existence only' ],
    );

    foreach my $case (@cases) {
        my ($keys, $desc) = @{$case};
        eval { require_keys($opts, $keys, 'opts'); };
        is($@, '', "require_keys passes when $desc");
    }
};

subtest 'require_keys - missing key' => sub {
    my $opts = { key1 => 'val1' };

    dies_for(
        sub { require_keys($opts, ['nonexistent'], 'opts') },
        'require_keys dies for missing key'
    );
};

subtest 'require_keys - invalid arguments' => sub {
    my $opts = { key1 => 'val1' };

    my @cases = (
        [ 'not_hash', ['key1'], 'non-hashref options' ],
        [ $opts,      'key1',   'non-arrayref keys' ],
    );

    foreach my $case (@cases) {
        my ($hash, $keys, $desc) = @{$case};
        dies_for(
            sub { require_keys($hash, $keys, 'opts') },
            "require_keys dies for $desc"
        );
    }
};

subtest 'require_keys - invalid key names' => sub {
    my $opts = { '' => 'value', key1 => 'val1' };

    my @cases = (
        [ [undef],           'an undefined key' ],
        [ [ 'key1', undef ], 'an undefined key after a defined key' ],
        [ [''],              'an empty key' ],
    );

    foreach my $case (@cases) {
        my ($keys, $desc) = @{$case};
        dies_for(
            sub { require_keys($opts, $keys, 'opts') },
            "require_keys dies for $desc"
        );
    }
};

# require_keys_defined ###############
subtest 'require_keys_defined - defined values' => sub {
    my $opts = { key1 => 'val1', key2 => '', key3 => 0 };

    eval { require_keys_defined($opts, [ 'key1', 'key2', 'key3' ], 'opts'); };
    is($@, '', 'require_keys_defined passes when every key is defined');
};

subtest 'require_keys_defined - missing or undefined values' => sub {
    my $opts = { key4 => undef };

    my @cases = (
        [ ['key4'],        'a key with an undefined value' ],
        [ ['nonexistent'], 'a missing key' ],
    );

    foreach my $case (@cases) {
        my ($keys, $desc) = @{$case};
        dies_for(
            sub { require_keys_defined($opts, $keys, 'opts') },
            "require_keys_defined dies for $desc"
        );
    }
};

subtest 'require_keys_defined - invalid arguments' => sub {
    my $opts = { key1 => 'val1' };

    my @cases = (
        [ 'not_hash', ['key1'], 'non-hashref options' ],
        [ $opts,      'key1',   'non-arrayref keys' ],
    );

    foreach my $case (@cases) {
        my ($hash, $keys, $desc) = @{$case};
        dies_for(
            sub { require_keys_defined($hash, $keys, 'opts') },
            "require_keys_defined dies for $desc"
        );
    }
};

subtest 'require_keys_defined - invalid key names' => sub {
    my $opts = { '' => 'value', key1 => 'val1' };

    my @cases = (
        [ [undef],           'an undefined key' ],
        [ [ 'key1', undef ], 'an undefined key after a defined key' ],
        [ [''],              'an empty key' ],
    );

    foreach my $case (@cases) {
        my ($keys, $desc) = @{$case};
        dies_for(
            sub { require_keys_defined($opts, $keys, 'opts') },
            "require_keys_defined dies for $desc"
        );
    }
};

# require_only_keys ##################
subtest 'require_only_keys - allowed keys' => sub {
    my $opts = { key1 => 'val1', key2 => 'val2', key3 => '' };

    my @cases = (
        [ $opts, [ 'key1', 'key2', 'key3' ],         'only allowed keys are present' ],
        [ $opts, [ 'key1', 'key2', 'key3', 'key4' ], 'the allowed list is a superset' ],
        [ {},    ['key1'],                           'opts is empty' ],
    );

    foreach my $case (@cases) {
        my ($hash, $allowed, $desc) = @{$case};
        eval { require_only_keys($hash, $allowed, 'opts'); };
        is($@, '', "require_only_keys passes when $desc");
    }
};

subtest 'require_only_keys - unknown keys' => sub {
    my $opts = { key1 => 'val1', key2 => 'val2', key3 => '' };

    my @cases = (
        [ $opts, ['key1'],           'an unknown key' ],
        [ $opts, [ 'key1', 'key4' ], 'an unknown key, list echoed' ],
    );

    foreach my $case (@cases) {
        my ($hash, $allowed, $desc) = @{$case};
        dies_for(
            sub { require_only_keys($hash, $allowed, 'opts') },
            "require_only_keys dies for $desc"
        );
    }
};

subtest 'require_only_keys - invalid arguments' => sub {
    my $opts = { key1 => 'val1' };

    my @cases = (
        [ 'not_hash', ['key1'],             'non-hashref options' ],
        [ $opts,      'key1',               'a non-arrayref allowed list' ],
        [ {},         [],                   'an empty allowed list' ],
        [ {},         [ 'key1', '' ],       'an empty allowed element' ],
        [ {},         [undef],              'an undefined allowed element' ],
        [ {},         [ ['key1'] ],         'a reference allowed element' ],
        [ {},         [ TestClass->new() ], 'a blessed allowed element' ],
    );

    foreach my $case (@cases) {
        my ($hash, $allowed, $desc) = @{$case};
        dies_for(
            sub { require_only_keys($hash, $allowed, 'opts') },
            "require_only_keys dies for $desc"
        );
    }
};

# is_nonempty_scalar #################
subtest 'is_nonempty_scalar - scalar values' => sub {
    my %tmp;
    my @cases = (
        [ 'hello',         1, 'returns true for non-empty string' ],
        [ '0',             1, 'returns true for string "0" (non-empty though falsy)' ],
        [ ' ',             1, 'returns true for whitespace string' ],
        [ 0,               1, 'returns true for numeric zero' ],
        [ '0.0',           1, 'returns true for string "0.0"' ],
        [ '',              0, 'returns false for empty string' ],
        [ undef,           0, 'returns false for undef' ],
        [ $tmp{undef_key}, 0, 'returns false for undefined hash key' ],
    );

    foreach my $case (@cases) {
        my ($value, $expected, $desc) = @{$case};
        is(is_nonempty_scalar($value), $expected, "is_nonempty_scalar $desc");

        if ($expected) {
            is(
                require_nonempty_scalar($value, 'name'), undef,
                "require_nonempty_scalar: $desc"
            );
            next;
        }
        dies_for(
            sub { require_nonempty_scalar($value, 'name') },
            "require_nonempty_scalar: $desc"
        );
    }
};

subtest 'is_nonempty_scalar - references and handles' => sub {
    my @cases = (
        [ {},      0, 'returns false for hashref' ],
        [ [],      0, 'returns false for arrayref' ],
        [ sub { }, 0, 'returns false for coderef' ],
        [ \'abc',  0, 'returns false for scalar ref' ],
    );

    foreach my $case (@cases) {
        my ($value, $expected, $desc) = @{$case};
        is(is_nonempty_scalar($value), $expected, "is_nonempty_scalar $desc");

        dies_for(
            sub { require_nonempty_scalar($value, 'name') },
            "require_nonempty_scalar: $desc"
        );
    }

    is(is_nonempty_scalar(TestClass->new()), 0, 'returns false for a blessed object');

    open my $fh, '<', $0 or die "cannot open $0: $!";
    is(is_nonempty_scalar($fh), 0, 'returns false for a filehandle');
    close $fh;
};

subtest 'is_nonempty_scalar - long and wide strings' => sub {
    is(is_nonempty_scalar('x' x 1000), 1, 'returns true for a long string');
    is(is_nonempty_scalar("\x{4f60}"), 1, 'returns true for a wide character string');
};

# require_scalar #####################
subtest 'require_scalar - scalars' => sub {
    my %tmp;
    my @cases = (
        [ 'hello',         'a non-empty string' ],
        [ '',              'an empty string' ],
        [ '0',             'the string "0"' ],
        [ 0,               'numeric zero' ],
        [ 0.5,             'a fractional number' ],
        [ ' ',             'a whitespace string' ],
        [ $tmp{undef_key}, 'an undefined hash key' ],
        [ undef,           'a literal undef' ],
    );

    foreach my $case (@cases) {
        my ($value, $desc) = @{$case};
        is(
            require_scalar($value, 'name'), undef,
            "require_scalar accepts $desc"
        );
    }
};

subtest 'require_scalar - references and handles' => sub {
    my @cases = (
        [ {},               'a hashref' ],
        [ [],               'an arrayref' ],
        [ sub { },          'a coderef' ],
        [ \'abc',           'a scalar ref' ],
        [ TestClass->new(), 'a blessed object' ],
    );

    foreach my $case (@cases) {
        my ($value, $desc) = @{$case};
        dies_for(
            sub { require_scalar($value, 'name') },
            "require_scalar dies for $desc"
        );
    }

    open my $fh, '<', $0 or die "cannot open $0: $!";
    dies_for(
        sub { require_scalar($fh, 'name') },
        'require_scalar dies for a filehandle'
    );
    close $fh;
};

# require_all_nonempty ###############
subtest 'require_all_nonempty - valid arrays' => sub {
    my @cases = (
        [ [ 'first', '0', ' ' ],               'an array of non-empty scalars' ],
        [ [],                                  'an empty array' ],
        [ [ { key => 'value' }, [1], \'abc' ], 'non-empty containers and scalar references' ],
    );

    foreach my $case (@cases) {
        my ($values, $desc) = @{$case};
        eval { require_all_nonempty($values, 'values'); };
        is($@, '', "require_all_nonempty accepts $desc");
    }
};

subtest 'require_all_nonempty - empty elements' => sub {
    my @cases = (
        [ [ 'first', '' ],     'empty string element' ],
        [ [ 'first', undef ],  'undefined element' ],
        [ [ 'first', [] ],     'empty arrayref element' ],
        [ [ 'first', {} ],     'empty hashref element' ],
        [ [ 'first', \'' ],    'reference to an empty scalar' ],
        [ [ 'first', \undef ], 'reference to undef' ],
    );

    foreach my $case (@cases) {
        my ($values, $desc) = @{$case};
        dies_for(
            sub { require_all_nonempty($values, 'values') },
            "require_all_nonempty dies for $desc"
        );
    }
};

subtest 'require_all_nonempty - invalid container' => sub {
    dies_for(
        sub { require_all_nonempty('not_array', 'values') },
        'require_all_nonempty dies for non-arrayref'
    );
};

# require_all_nonempty_scalars #######
subtest 'require_all_nonempty_scalars - valid arrays' => sub {
    my @cases = (
        [ [ 'first', '0', ' ' ], 'non-empty scalars' ],
        [ [],                    'an empty array' ],
    );

    foreach my $case (@cases) {
        my ($values, $desc) = @{$case};
        eval { require_all_nonempty_scalars($values, 'values'); };
        is($@, '', "require_all_nonempty_scalars accepts $desc");
    }
};

subtest 'require_all_nonempty_scalars - non-scalar or empty elements' => sub {
    my @cases = (
        [ [ 'first', '' ],               'empty string element' ],
        [ [ 'first', undef ],            'undefined element' ],
        [ [ 'first', [] ],               'empty arrayref element' ],
        [ [ 'first', [1] ],              'non-empty arrayref element' ],
        [ [ 'first', {} ],               'empty hashref element' ],
        [ [ 'first', { a => 1 } ],       'non-empty hashref element' ],
        [ [ 'first', sub { } ],          'coderef element' ],
        [ [ 'first', \'abc' ],           'scalar ref element' ],
        [ [ 'first', TestClass->new() ], 'blessed object element' ],
    );

    foreach my $case (@cases) {
        my ($values, $desc) = @{$case};
        dies_for(
            sub { require_all_nonempty_scalars($values, 'values') },
            "require_all_nonempty_scalars dies for $desc"
        );
    }
};

subtest 'require_all_nonempty_scalars - invalid container' => sub {
    dies_for(
        sub { require_all_nonempty_scalars('not_array', 'values') },
        'require_all_nonempty_scalars dies for non-arrayref'
    );
};

subtest 'is_all_scalars' => sub {

    # is_all_scalars / require_all_scalars ####
    # Cases shared by the predicate and its require_ counterpart: [ values, expected, desc ]
    my @cases = (
        [ [ 'first', '0', '', ' ' ], 1, 'an array of scalars' ],
        [ [],                        1, 'an empty array' ],
        [ [ 'first', 'second' ],         1, 'plain strings' ],
        [ [ 'first', undef ],            1, 'an undefined element' ],
        [ [ undef,   undef ],            1, 'undefined elements only' ],
        [ [ 'first', [] ],               0, 'an arrayref element' ],
        [ [ 'first', {} ],               0, 'a hashref element' ],
        [ [ 'first', sub { } ],          0, 'a coderef element' ],
        [ [ 'first', \'abc' ],           0, 'a scalar ref element' ],
        [ [ 'first', TestClass->new() ], 0, 'a blessed object element' ],
        [ 'not_array', 0, 'a non-arrayref' ],
        [ { a => 1 },  0, 'a hashref' ],
    );

    foreach (@cases) {
        my ($values, $expected, $desc) = @{$_};
        is(is_all_scalars($values), $expected, "is_all_scalars: $desc");
        if ($expected) {
            is(
                eval { require_all_scalars($values, 'values'); }, undef,
                "require_all_scalars accepts $desc"
            );
            next;
        }
        dies_for(
            sub { require_all_scalars($values, 'values') },
            "require_all_scalars dies for $desc"
        );
    }
};

subtest 'is_all_defined_scalars - shared cases' => sub {

    # is_all_defined_scalars / require_all_defined_scalars ####
    # Cases shared by the predicate and its require_ counterpart: [ values, expected, desc ]
    my @cases = (
        [ [ 'first', '0', '', ' ' ], 1, 'defined scalars' ],
        [ [],                        1, 'an empty array' ],
        [ [ 'first', 'second' ],         1, 'plain strings' ],
        [ [ 'first', undef ],            0, 'an undefined element' ],
        [ [ undef,   undef ],            0, 'undefined elements only' ],
        [ [ 'first', [] ],               0, 'an arrayref element' ],
        [ [ 'first', {} ],               0, 'a hashref element' ],
        [ [ 'first', sub { } ],          0, 'a coderef element' ],
        [ [ 'first', \'abc' ],           0, 'a scalar ref element' ],
        [ [ 'first', TestClass->new() ], 0, 'a blessed object element' ],
        [ 'not_array', 0, 'a non-arrayref' ],
        [ { a => 1 },  0, 'a hashref' ],
    );
    foreach (@cases) {
        my ($values, $expected, $desc) = @{$_};
        is(
            is_all_defined_scalars($values), $expected,
            "is_all_defined_scalars: $desc"
        );
        if ($expected) {
            is(
                eval { require_all_defined_scalars($values, 'values'); }, undef,
                "require_all_defined_scalars accepts $desc"
            );
            next;
        }
        dies_for(
            sub { require_all_defined_scalars($values, 'values') },
            "require_all_defined_scalars dies for $desc"
        );
    }
};

# require_defined ####################
subtest 'require_defined - defined values' => sub {
    my @cases = (
        [ 0,  'a defined false value' ],
        [ '', 'an empty string' ],
    );

    foreach my $case (@cases) {
        my ($value, $desc) = @{$case};
        is(require_defined($value, 'value'), undef, "require_defined accepts $desc");
    }
};

subtest 'require_defined - undefined value' => sub {
    dies_for(
        sub { require_defined(undef, 'value') },
        'require_defined dies for undef'
    );
};

# require_dir ########################
subtest 'require_dir - existing directory' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);

    is(
        require_dir($tmp_dir, '$dir'), undef,
        'require_dir accepts an existing directory'
    );
};

subtest 'require_dir - missing or non-directory paths' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $file    = catfile($tmp_dir, 'file.txt');
    open my $fh, '>', $file or die "cannot create $file: $!";
    close $fh;

    my @cases = (
        [ $file,                        'a regular file' ],
        [ catfile($tmp_dir, 'missing'), 'a missing path' ],
    );

    foreach my $case (@cases) {
        my ($path, $desc) = @{$case};
        dies_for(
            sub { require_dir($path, '$dir') },
            "require_dir dies for $desc"
        );
    }
};

subtest 'require_dir - invalid path values' => sub {
    my @cases = (
        [ '',    'an empty string' ],
        [ undef, 'undef' ],
    );

    foreach my $case (@cases) {
        my ($path, $desc) = @{$case};
        dies_for(
            sub { require_dir($path, '$dir') },
            "require_dir dies for $desc"
        );
    }
};

# require_file #######################
subtest 'require_file - existing file' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $file    = catfile($tmp_dir, 'file.txt');
    open my $fh, '>', $file or die "cannot create $file: $!";
    close $fh;

    is(
        require_file($file, '$file'), undef,
        'require_file accepts an existing regular file'
    );
};

subtest 'require_file - missing or non-file paths' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $dir     = catfile($tmp_dir, 'subdir');
    mkdir $dir or die "cannot create $dir: $!";

    my @cases = (
        [ $dir,                         'a directory' ],
        [ catfile($tmp_dir, 'missing'), 'a missing path' ],
    );

    foreach my $case (@cases) {
        my ($path, $desc) = @{$case};
        dies_for(
            sub { require_file($path, '$file') },
            "require_file dies for $desc"
        );
    }
};

subtest 'require_file - invalid path values' => sub {
    my @cases = (
        [ '',    'an empty string' ],
        [ undef, 'undef' ],
    );

    foreach my $case (@cases) {
        my ($path, $desc) = @{$case};
        dies_for(
            sub { require_file($path, '$file') },
            "require_file dies for $desc"
        );
    }
};

# is_nonempty ########################
subtest 'is_nonempty - scalars' => sub {
    my @cases = (
        [ 'hello', 1, 'non-empty string' ],
        [ '0',     1, 'string "0"' ],
        [ ' ',     1, 'whitespace string' ],
        [ '',      0, 'empty string' ],
        [ undef,   0, 'undef' ],
    );

    foreach my $case (@cases) {
        my ($value, $expected, $desc) = @{$case};
        is(is_nonempty($value), $expected, "is_nonempty returns $expected for $desc");

        if ($expected) {
            is(
                require_nonempty($value, 'value'), undef,
                "require_nonempty accepts $desc"
            );
            next;
        }
        dies_for(
            sub { require_nonempty($value, 'value') },
            "require_nonempty dies for $desc"
        );
    }
};

subtest 'is_nonempty - containers and objects' => sub {
    my @cases = (
        [ [1],                            1, 'non-empty arrayref' ],
        [ [],                             0, 'empty arrayref' ],
        [ [undef],                        1, 'arrayref holding one undef' ],
        [ { a => 1 },                     1, 'non-empty hashref' ],
        [ {},                             0, 'empty hashref' ],
        [ sub { },                        1, 'coderef' ],
        [ bless([1], 'TestClass'),        1, 'blessed non-empty arrayref' ],
        [ bless([], 'TestClass'),         0, 'blessed empty arrayref' ],
        [ bless({ a => 1 }, 'TestClass'), 1, 'blessed non-empty hashref' ],
        [ bless({}, 'TestClass'),         0, 'blessed empty hashref' ],
    );

    foreach my $case (@cases) {
        my ($value, $expected, $desc) = @{$case};
        is(is_nonempty($value), $expected, "is_nonempty returns $expected for $desc");

        if ($expected) {
            is(
                require_nonempty($value, 'value'), undef,
                "require_nonempty accepts $desc"
            );
            next;
        }
        dies_for(
            sub { require_nonempty($value, 'value') },
            "require_nonempty dies for $desc"
        );
    }
};

subtest 'is_nonempty - scalar references' => sub {
    my @cases = (
        [ \'abc', 1, 'scalar ref to non-empty string' ],
        [ \'',    0, 'scalar ref to empty string' ],
        [ \undef, 0, 'scalar ref to undef' ],
        [ \[1],   1, 'scalar ref to non-empty arrayref' ],
        [ \[],    0, 'scalar ref to empty arrayref' ],
    );

    foreach my $case (@cases) {
        my ($value, $expected, $desc) = @{$case};
        is(is_nonempty($value), $expected, "is_nonempty returns $expected for $desc");

        if ($expected) {
            is(
                require_nonempty($value, 'value'), undef,
                "require_nonempty accepts $desc"
            );
            next;
        }
        dies_for(
            sub { require_nonempty($value, 'value') },
            "require_nonempty dies for $desc"
        );
    }
};

subtest 'is_nonempty - reference chains and cycles' => sub {
    my $deep = 'x';
    for (1 .. 20) { my $next = $deep; $deep = \$next; }
    is(is_nonempty($deep), 1, 'is_nonempty follows a 20-level reference chain');
    is(
        require_nonempty($deep, 'value'), undef,
        'require_nonempty follows a 20-level reference chain'
    );

    my $cycle = 'x';
    $cycle = \$cycle;
    is(is_nonempty($cycle), 0, 'is_nonempty returns 0 for a self-referential chain');
    dies_for(
        sub { require_nonempty($cycle, 'value') },
        'require_nonempty dies for a self-referential chain'
    );
};

# require_numeric ####################
subtest 'require_numeric - numeric values' => sub {
    my $inf = 9**9**9;
    my $nan = $inf - $inf;

    my @cases = (
        [ 42,      'an integer' ],
        [ '3.14',  'a numeric string' ],
        [ ' 12 ',  'a numeric string with surrounding spaces' ],
        [ '1e400', 'a value that overflows to infinity' ],
        [ $inf,    'infinity, checking numeric-ness only' ],
        [ $nan,    'NaN, checking numeric-ness only' ],
    );

    foreach my $case (@cases) {
        my ($value, $desc) = @{$case};
        is(require_numeric($value, 'value'), undef, "require_numeric accepts $desc");
    }
};

subtest 'require_numeric - non-numeric values' => sub {
    my @cases = (
        [ 'abc',            'a non-numeric string' ],
        [ '',               'an empty string' ],
        [ '0x1f',           'a hex string' ],
        [ '1_000',          'a digit-grouped number' ],
        [ undef,            'undef' ],
        [ [],               'an array reference' ],
        [ {},               'a hash reference' ],
        [ sub { },          'a code reference' ],
        [ TestClass->new(), 'a blessed object' ],
    );

    foreach my $case (@cases) {
        my ($value, $desc) = @{$case};
        dies_for(
            sub { require_numeric($value, 'value') },
            "require_numeric dies for $desc"
        );
    }
};

# is_int #############################
subtest 'is_int - integral and fractional values' => sub {
    my @cases = (
        [  0,      1, 'zero' ],
        [  5,      1, 'integer' ],
        [ -3,      1, 'negative integer' ],
        [ '5.0',   1, 'integral numeric string' ],
        [ '3.0e2', 1, 'integral value in exponent notation' ],
        [ '1e20',  1, 'large exponent numeric string' ],
        [ ' 5 ',   1, 'numeric string with surrounding spaces' ],
        [ 5.5,     0, 'fractional number' ],
        [ '0.5',   0, 'fractional numeric string' ],
    );

    foreach my $case (@cases) {
        my ($value, $expected, $desc) = @{$case};
        is(is_int($value), $expected, "is_int returns $expected for $desc");
    }
};

subtest 'is_int - non-numeric values' => sub {
    my @cases = (
        [ 'abc', 0, 'non-numeric string' ],
        [ '',    0, 'empty string' ],
        [ undef, 0, 'undef' ],
        [ [],    0, 'array reference' ],
    );

    foreach my $case (@cases) {
        my ($value, $expected, $desc) = @{$case};
        is(is_int($value), $expected, "is_int returns $expected for $desc");
    }
};

subtest 'is_int - infinity and NaN' => sub {
    my $inf = 9**9**9;
    my $nan = $inf - $inf;

    my @cases = (
        [ $inf,  1, 'infinity, which has no fractional part' ],
        [ -$inf, 1, 'negative infinity' ],
        [ $nan,  0, 'NaN' ],
    );

    foreach my $case (@cases) {
        my ($value, $expected, $desc) = @{$case};
        is(is_int($value), $expected, "is_int returns $expected for $desc");
    }
};

# is_finite ##########################
subtest 'is_finite - finite values' => sub {
    my @cases = (
        [  0,       1, 'zero' ],
        [ -2.5,     1, 'a negative fraction' ],
        [ '3.5',    1, 'a numeric string' ],
        [ ' 3.5 ',  1, 'a padded numeric string' ],
        [ 1e308,    1, 'a large finite value' ],
        [ '1e-400', 1, 'a value that underflows to zero' ],
    );

    foreach my $case (@cases) {
        my ($value, $expected, $desc) = @{$case};
        is(is_finite($value), $expected, "is_finite returns $expected for $desc");
        is(
            require_finite($value, 'value'), undef,
            "require_finite accepts $desc"
        );
    }
};

subtest 'is_finite - non-finite and non-numeric values' => sub {
    my $inf = 9**9**9;
    my $nan = $inf - $inf;

    my @cases = (
        [ '1e400', 0, 'a value that overflows to infinity' ],
        [ $inf,    0, 'infinity' ],
        [ -$inf,   0, 'negative infinity' ],
        [ $nan,    0, 'NaN' ],
        [ 'Inf',   0, 'the string "Inf"' ],
        [ 'NaN',   0, 'the string "NaN"' ],
        [ 'abc',   0, 'a non-numeric string' ],
        [ '',      0, 'an empty string' ],
        [ undef,   0, 'undef' ],
        [ [],      0, 'an array reference' ],
        [ {},      0, 'a hash reference' ],
        [ sub { }, 0, 'a code reference' ],
    );

    foreach my $case (@cases) {
        my ($value, $expected, $desc) = @{$case};
        is(is_finite($value), $expected, "is_finite returns $expected for $desc");
        dies_for(
            sub { require_finite($value, 'value') },
            "require_finite dies for $desc"
        );
    }
};

# enum ###############################
subtest 'enum - matching semantics' => sub {
    my @cases = (
        [ 'a',   [ 'a', 'b' ], 1, 'an allowed value' ],
        [ 'c',   [ 'a', 'b' ], 0, 'a disallowed value' ],
        [ '1',   [ 1,   2 ],   1, 'string comparison of numeric values' ],
        [ 0,     [ 0,   1 ],   1, 'the number zero' ],
        [ '01',  [ 1,   2 ],   0, 'the string "01", which is not equal to 1' ],
        [ 'a',   [ 'a', 'a' ], 1, 'a duplicated allowed value' ],
        [ undef, ['a'], 0, 'an undefined value' ],
    );

    foreach my $case (@cases) {
        my ($value, $allowed, $expected, $desc) = @{$case};
        is(enum($value, $allowed), $expected, "enum returns $expected for $desc");

        if ($expected) {
            is(
                require_enum($value, $allowed, '$mode'), undef,
                "require_enum accepts $desc"
            );
            next;
        }

        dies_for(
            sub { require_enum($value, $allowed, '$mode') },
            "require_enum dies for $desc"
        );
    }
};

subtest 'enum - invalid allowed lists' => sub {
    my @cases = (
        [ 'not_array',            'the allowed list is not an arrayref' ],
        [ [],                     'the allowed list is empty' ],
        [ bless([], 'TestClass'), 'the allowed list is a blessed arrayref' ],
    );

    foreach my $case (@cases) {
        my ($allowed, $desc) = @{$case};
        dies_for(
            sub { enum('a', $allowed) },
            "enum dies when $desc"
        );
        dies_for(
            sub { require_enum('a', $allowed, '$mode') },
            "require_enum dies when $desc"
        );
    }
};

# require_enum #######################
subtest 'require_enum - undefined allowed values warn on failure' => sub {
    my @cases = (
        [ [ 'a', undef, 'b' ], 'one undefined element' ],
        [ [ 'a', undef, undef, 'b' ], 'multiple undefined elements' ],
    );

    foreach my $case (@cases) {
        my ($allowed, $desc) = @{$case};
        my @warnings;

        dies_for(
            sub {
                local $SIG{__WARN__} = sub { push @warnings, @_ };
                require_enum('c', $allowed, '$mode');
            },
            "require_enum dies for $desc"
        );

        is(scalar @warnings, 1, "require_enum emits one warning for $desc");
        like(
            $warnings[0], qr/undefined/i,
            "require_enum warning for $desc names the undefined values"
        );
        unlike(
            $warnings[0], qr/Use of uninitialized value/,
            "require_enum does not leak the raw join warning for $desc"
        );
    }

    my @success_warnings;
    {
        local $SIG{__WARN__} = sub { push @success_warnings, @_ };
        is(
            require_enum('a', [ 'a', undef ], '$mode'), undef,
            'require_enum does not warn when an undefined element is present but matching succeeds'
        );
    }
    is(scalar @success_warnings, 0, 'require_enum emits no warning on success');
};

# in_range ###########################
subtest 'in_range - interval membership and boundary syntax' => sub {
    my $inf = 9**9**9;

    my @cases = (
        [  5,    '[1, 10]',     1, 'accepts a value inside a closed range' ],
        [  1,    '[1, 10]',     1, 'includes the closed lower bound' ],
        [  10,   '[1, 10]',     1, 'includes the closed upper bound' ],
        [  0.5,  '[1, 10]',     0, 'rejects a value below the range' ],
        [  10.5, '[1, 10]',     0, 'rejects a value above the range' ],
        [  1,    '(1, 10)',     0, 'excludes the open lower bound' ],
        [  10,   '(1, 10)',     0, 'excludes the open upper bound' ],
        [  5,    '[1, 10)',     1, 'accepts a value inside a half-open range' ],
        [  10,   '[1, 10)',     0, 'excludes the open upper bound of a half-open range' ],
        [ -100,  '(-Inf, 0]',   1, 'supports -Inf' ],
        [  100,  '[0, Inf)',    1, 'supports Inf' ],
        [  5,    '(1, 10)',     1, 'accepts an interior value of a fully open range' ],
        [  5,    '(1, 10]',     1, 'accepts a value inside an open-closed range' ],
        [  1,    '(1, 10]',     0, 'excludes an open lower bound' ],
        [  10,   '(1, 10]',     1, 'includes a closed upper bound' ],
        [  1,    '[1, 1]',      1, 'accepts a single-point closed range' ],
        [  0,    '[1, 1]',      0, 'rejects a value outside a single-point range' ],
        [  0,    '(-Inf, Inf)', 1, 'accepts a value inside a fully open range' ],
        [  5,    '[ 1 , 10 ]',  1, 'tolerates extra whitespace around the bounds' ],
        [  5,    "[1,\t10]",    1, 'tolerates a tab after the comma' ],
        [  2,    '[1.5, 2.5]',  1, 'accepts fractional bounds' ],
        [ $inf,  '[0, Inf)',    0, 'rejects infinity against an open upper bound' ],
        [ -$inf, '(-Inf, 0]',   0, 'rejects -Inf against an open lower bound' ],
    );

    foreach my $case (@cases) {
        my ($value, $range, $expected, $desc) = @{$case};
        is(in_range($value, $range), $expected, "in_range $desc");
    }
};

subtest 'in_range - invalid values' => sub {
    my @cases = (
        [ 'abc', '[1, 10]', 'a non-numeric value' ],
        [ undef, '[1, 10]', 'an undefined value' ],
        [ [],    '[1, 10]', 'a reference value' ],
    );

    foreach my $case (@cases) {
        my ($value, $range, $desc) = @{$case};
        dies_for(
            sub { in_range($value, $range) },
            "in_range dies for $desc"
        );
    }
};

subtest 'in_range - invalid ranges' => sub {
    my @cases = (
        [ 1, '',            'an empty range string' ],
        [ 1, 'oops',        'an unparsable range' ],
        [ 1, '0, 1',        'missing brackets' ],
        [ 1, '[10, 1]',     'min greater than max' ],
        [ 1, '(5, 5)',      'an empty interval' ],
        [ 1, '[-Inf, 10]',  'a closed -Inf bound' ],
        [ 1, '[0, Inf]',    'a closed Inf bound' ],
        [ 1, '(1, 1]',      'an empty open-closed interval' ],
        [ 1, '[1, 1)',      'an empty closed-open interval' ],
        [ 1, '(-Inf, Inf]', 'a closed Inf bound in a mixed range' ],
        [ 1, '[-Inf, Inf)', 'a closed -Inf bound in a mixed range' ],
        [ 1, '[1, 2, 3]',   'a third bound' ],
        [ 1, ']1, 10[',     'reversed brackets' ],

        [ 1, '[Inf, Inf)',   'an open positive infinite singleton' ],
        [ 1, '[Inf, Inf]',   'a closed positive infinite singleton' ],
        [ 1, '(Inf, Inf)',   'a fully open positive infinite singleton' ],
        [ 1, '(-Inf, -Inf]', 'an open negative infinite singleton' ],
        [ 1, '[-Inf, -Inf]', 'a closed negative infinite singleton' ],
        [ 1, '(-Inf, -Inf)', 'a fully open negative infinite singleton' ],
        [ 1, '[Inf, 10]',    'a positive infinite lower bound above a finite upper bound' ],
        [ 1, '[10, -Inf]',   'a negative infinite upper bound below a finite lower bound' ],
        [ 1, '[0, +Inf]',    'a closed positive infinity written with a plus sign' ],
    );

    foreach my $case (@cases) {
        my ($value, $range, $desc) = @{$case};
        dies_for(
            sub { in_range($value, $range) },
            "in_range dies for $desc"
        );
    }
};

subtest 'failures propagate from named callers' => sub {

    sub check_trace_external_caller {
        require_defined(undef, '$value');
    }

    dies_for(
        \&check_trace_external_caller,
        'require_defined dies when called from a named subroutine'
    );
};

done_testing();
