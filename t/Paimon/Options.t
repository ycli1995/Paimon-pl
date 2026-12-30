use strict;
use warnings;
use Test::More;
use File::Temp qw(tempdir);
use lib "lib";
use Paimon::Options;
use Paimon::Utils::ReadWrite qw(write_lines);

# Helpers ############################
# Failure assertion helper. It only verifies that an exception is thrown.
sub dies_for {
    my $code = shift;
    my $desc = pop;

    eval { $code->() };
    ok($@, "$desc: dies");
}

# get_defaults #######################
subtest 'get_defaults - missing keys' => sub {
    my $opts     = { keep => 'mine',    untouched => 'value' };
    my $defaults = { keep => 'default', added     => 'default' };

    get_defaults($opts, $defaults);

    is($opts->{keep},      'mine',    'keeps a value that is already defined');
    is($opts->{added},     'default', 'fills in a missing key');
    is($opts->{untouched}, 'value',   'keeps a key that is not in the defaults');
    is_deeply(
        $defaults, { keep => 'default', added => 'default' },
        'leaves the defaults unchanged'
    );
};

subtest 'get_defaults - undefined values' => sub {
    my $opts     = { replaced => undef,     kept => 'mine' };
    my $defaults = { replaced => 'default', kept => 'default' };

    get_defaults($opts, $defaults);

    is($opts->{replaced}, 'default', 'replaces an undefined value');
    is($opts->{kept},     'mine',    'keeps a defined value');
};

subtest 'get_defaults - false values' => sub {
    my $opts     = { zero => 0, blank => '',        string_zero => '0' };
    my $defaults = { zero => 9, blank => 'default', string_zero => 9 };

    get_defaults($opts, $defaults);

    is($opts->{zero},        0,   'keeps a zero value');
    is($opts->{blank},       '',  'keeps an empty string');
    is($opts->{string_zero}, '0', 'keeps the string "0"');
};

subtest 'get_defaults - undefined default values' => sub {
    my $opts = {};

    get_defaults($opts, { undefined => undef });

    ok(exists $opts->{undefined}, 'creates the key supplied by the defaults');
    is($opts->{undefined}, undef, 'leaves its value undefined');
};

subtest 'get_defaults - empty defaults' => sub {
    my $opts = {};

    get_defaults($opts, {});

    is_deeply($opts, {}, 'leaves the options hash empty');
};

subtest 'get_defaults - return value' => sub {
    my $opts = {};

    is(get_defaults($opts, { key => 'default' }), undef, 'returns nothing');
};

subtest 'get_defaults - invalid arguments' => sub {
    my @cases = (
        [ {},       undef,   'an undefined defaults' ],
        [ {},       'value', 'a non-reference defaults' ],
        [ {},       [],      'an array reference defaults' ],
        [ 'value',  {},      'a non-reference options' ],
        [ [],       {},      'an array reference options' ],
        [ \'value', {},      'a scalar reference options' ],
    );

    foreach my $case (@cases) {
        my ($opts, $defaults, $desc) = @{$case};
        dies_for(
            sub { get_defaults($opts, $defaults) },
            "get_defaults dies for $desc"
        );
    }

    dies_for(sub { get_defaults({}) }, 'get_defaults dies for a missing defaults');
    dies_for(sub { get_defaults() },   'get_defaults dies for missing arguments');
};

# norm_option_array ##################
subtest 'norm_option_array - empty values' => sub {
    my @cases = (
        [ undef, 'an undefined value' ],
        [ '',    'an empty string' ],
        [ ' ',   'a blank string' ],
    );

    foreach my $case (@cases) {
        my ($value, $desc) = @{$case};
        is_deeply(
            norm_option_array($value), [],
            "returns an empty array for $desc"
        );
    }
};

subtest 'norm_option_array - string values' => sub {
    my @cases = (
        [ 'single',   ['single'],        'wraps a string without a comma' ],
        [ '0',        ['0'],             'keeps the string "0"' ],
        [ 'a,b,c',    [ 'a', 'b', 'c' ], 'splits a comma separated string' ],
        [ 'a, b',     [ 'a', 'b' ],      'drops the space that follows a comma' ],
        [ 'a,  b, c', [ 'a', 'b', 'c' ], 'drops several spaces that follow a comma' ],
        [ ' a, b ',   [ 'a', 'b' ],      'trims whitespace around every value' ],
        [ 'a,',       ['a'],             'drops an empty value at the end' ],
        [ 'a, ,b',    [ 'a', 'b' ],      'drops an empty value in the middle' ],
    );

    foreach my $case (@cases) {
        my ($value, $expected, $desc) = @{$case};
        is_deeply(norm_option_array($value), $expected, $desc);
    }
};

subtest 'norm_option_array - list file' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/list.txt";
    my $empty    = "$tmp_dir/empty.txt";

    my $arr = [ 'line1', 'line2', 'line3' ];
    write_lines($tmp_file, $arr);
    is_deeply(
        norm_option_array($tmp_file), $arr,
        'reads a non-empty file line by line'
    );

    write_lines($empty, []);
    is_deeply(
        norm_option_array($empty), [],
        'returns an empty array for an empty file'
    );
};

subtest 'norm_option_array - array holding a file path' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/nested.txt";

    write_lines($tmp_file, [ 'line1', 'line2' ]);

    is_deeply(
        norm_option_array([ 'a,b', $tmp_file ]),
        [ 'a', 'b', 'line1', 'line2' ],
        'reads a file that is an element of an array'
    );
};

subtest 'norm_option_array - array references' => sub {
    my @cases = (
        [ [],                 [],                'an empty array reference' ],
        [ ['single'],         ['single'],        'an array with one plain value' ],
        [ [ 'a,b', 'c' ],     [ 'a', 'b', 'c' ], 'an array holding a comma separated value' ],
        [ [ ['x,y'], 'z' ],   [ 'x', 'y', 'z' ], 'a nested array reference' ],
        [ [ undef, '', 'a' ], ['a'],             'an array holding empty values' ],
    );

    foreach my $case (@cases) {
        my ($value, $expected, $desc) = @{$case};
        is_deeply(
            norm_option_array($value), $expected,
            "flattens $desc into one array"
        );
    }
};

subtest 'norm_option_array - return value' => sub {
    my @cases = (undef, '', 'a,b', ['a']);

    foreach my $value (@cases) {
        is(
            ref(norm_option_array($value)), 'ARRAY',
            'returns an array reference'
        );
    }
};

subtest 'norm_option_array - unsupported reference' => sub {
    dies_for(
        sub { norm_option_array({ key => 'value' }) },
        'norm_option_array dies for a hash reference'
    );
};

done_testing();
