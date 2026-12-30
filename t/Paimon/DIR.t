use strict;
use warnings;
use Test::More;
use Cwd        qw(getcwd);
use File::Temp qw(tempdir);

use lib "lib";
use Paimon::DIR;

# Helpers ############################
# Failure assertion helper. It only verifies that an exception is thrown.
sub dies_for {
    my $code = shift;
    my $desc = pop;

    eval { $code->() };
    ok($@, "$desc: dies");
}

sub new_root {
    my $path = shift;
    $path = tempdir(CLEANUP => 1) unless (defined $path);

    return (Paimon::DIR->new(path => $path), $path);
}

# new ################################
subtest 'new - path handling' => sub {
    my $tmp = tempdir(CLEANUP => 1);

    is(Paimon::DIR->new(path => $tmp)->path(),    $tmp, 'an absolute path is kept as given');
    is(Paimon::DIR->new(path => "$tmp/")->path(), $tmp, 'a trailing separator is dropped');
    is(Paimon::DIR->new()->path(), getcwd(), 'no path falls back to the working directory');

    my $old = getcwd();
    chdir($tmp) or die "chdir '$tmp': $!";
    my $rel = Paimon::DIR->new(path => 'sub');
    chdir($old) or die "chdir '$old': $!";

    is($rel->path(), "$tmp/sub", 'a relative path is resolved against the working directory');
};

subtest 'new - root node' => sub {
    my ($dir, $tmp) = new_root();

    is($dir->path(),   $tmp,  'the node records its path');
    is($dir->name(),   undef, 'the root has no name');
    is($dir->index(),  '',    'the root has no index');
    is($dir->parent(), undef, 'the root has no parent');
    is_deeply($dir->child_names(), [], 'the root starts without child names');

    $dir->subdir('first', ordered => 1);
    is($dir->path('first'), "$tmp/1.first", 'the child counter starts at one');
};

subtest 'new - invalid arguments' => sub {
    my @cases = (
        [ { path  => '' },     'new dies for an empty path' ],
        [ { path  => {} },     'new dies for a reference path' ],
        [ { wkdir => '/tmp' }, 'new dies for an unknown option' ],
    );

    foreach my $case (@cases) {
        my ($opts, $desc) = @{$case};
        dies_for(sub { Paimon::DIR->new(%{$opts}) }, $desc);
    }
};

# subdir #############################
subtest 'subdir - single name' => sub {
    my ($dir, $tmp) = new_root();

    my $ret = $dir->subdir('a');

    my $child = $dir->get('a');
    is($ret,             $dir,     'returns the parent');
    is($child->name(),   'a',      'the child records its name');
    is($child->parent(), $dir,     'the child records its parent');
    is($child->path(),   "$tmp/a", 'the child path is the parent path plus the name');
    is_deeply($dir->child_names(), ['a'], 'the child name is appended to the order');
};

subtest 'subdir - several names' => sub {
    my ($dir, $tmp) = new_root();

    $dir->subdir([ 'b', 'c', 'd' ]);

    is_deeply($dir->child_names(), [ 'b', 'c', 'd' ], 'the names keep the order they were given');
    is($dir->path('d'), "$tmp/d", 'every name becomes its own node');
};

subtest 'subdir - ordered' => sub {
    my ($dir, $tmp) = new_root();

    my $ret = $dir->subdir([ 'a', 'b' ], ordered => 1);

    is($ret,                    $dir,       'returns the parent');
    is($dir->get('a')->index(), '1.',       'the first child is numbered 1.');
    is($dir->get('a')->name(),  'a',        'the name stays bare');
    is($dir->path('a'),         "$tmp/1.a", 'the number prefixes the path');
    is($dir->path('b'),         "$tmp/2.b", 'the number keeps counting within the batch');

    $dir->subdir('plain');
    is($dir->path('plain'),         "$tmp/plain", 'an unordered child has no number');
    is($dir->get('plain')->index(), '',           'an unordered child gets no index');

    $dir->subdir('c', ordered => 1);
    is($dir->path('c'), "$tmp/3.c", 'the numbering continues across calls');
};

subtest 'subdir - numbering per parent' => sub {
    my ($dir, $tmp) = new_root();

    $dir->subdir('a', ordered => 1);
    my $a = $dir->get('a');
    $a->subdir([ 'x', 'y' ], ordered => 1);
    $dir->subdir('b', ordered => 1);

    is($a->path('x'),   "$tmp/1.a/1.x", 'a child numbers its own children from one');
    is($a->path('y'),   "$tmp/1.a/2.y", 'the child keeps its own counter');
    is($dir->path('b'), "$tmp/2.b",     'the parent counter is not affected by the child');
};

subtest 'subdir - ordered package default' => sub {
    my ($dir, $tmp) = new_root();

    local $Paimon::DIR::Ordered = 1;
    $dir->subdir([ 'a', 'b' ]);

    is($dir->path('a'), "$tmp/1.a", 'the package default numbers the children');
    is($dir->path('b'), "$tmp/2.b", 'the numbering runs through the batch');

    $dir->subdir('plain', ordered => 0);
    is($dir->get('plain')->index(), '', 'an explicit option wins over the package default');
};

subtest 'subdir - mkdir option' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $dir = Paimon::DIR->new(path => "$tmp/proj");

    $dir->subdir('plain');
    ok(!-e "$tmp/proj/plain", 'a child is built in memory only by default');

    $dir->subdir([ 'a', 'b' ], ordered => 1, mkdir => 1);
    ok(-d "$tmp/proj/1.a", 'mkdir => 1 creates the child directory');
    ok(-d "$tmp/proj/2.b", 'every name of the batch gets its directory');

    local $Paimon::DIR::Mkdir = 1;
    $dir->subdir('auto');
    ok(-d "$tmp/proj/auto", 'the package default creates the directory');

    $dir->subdir('manual', mkdir => 0);
    ok(!-e "$tmp/proj/manual", 'an explicit option wins over the package default');
};

subtest 'subdir - mkdir failure' => sub {
    my $tmp  = tempdir(CLEANUP => 1);
    my $file = "$tmp/blocked";

    open my $fh, '>', $file or die "open '$file': $!";
    print $fh "x";
    close $fh;

    my $dir = Paimon::DIR->new(path => $file);

    dies_for(
        sub { $dir->subdir('child', mkdir => 1) },
        'subdir dies when the child cannot be created'
    );
    is_deeply($dir->child_names(), [], 'the child that could not be created was not attached');
};

subtest 'subdir - name "0"' => sub {
    my ($dir, $tmp) = new_root();

    $dir->subdir('0');
    is($dir->path('0'), "$tmp/0", 'the string "0" is a valid name');
    is_deeply($dir->child_names(), ['0'], 'the name is stored as written');
};

subtest 'subdir - duplicate names' => sub {
    my ($dir, $tmp) = new_root();
    $dir->subdir('a');

    my @cases = (
        [ 'a', 'subdir dies for an existing name' ],
        [ [ 'b', 'b' ], 'subdir dies for a repeated name in one batch' ],
        [ [ 'a', 'x' ], 'subdir dies when one name of a batch exists' ],
    );

    foreach my $case (@cases) {
        my ($names, $desc) = @{$case};
        dies_for(sub { $dir->subdir($names) }, $desc);
    }

    dies_for(sub { $dir->get('x') }, 'the valid name of a rejected batch was not created');

    is_deeply($dir->child_names(), ['a'], 'the rejected batches created nothing');
};

subtest 'subdir - invalid names' => sub {
    my ($dir, $tmp) = new_root();

    my @cases = (
        [ undef,    'an undefined name' ],
        [ '',       'an empty name' ],
        [ {},       'a reference name' ],
        [ 'a/b',    "a name with '/'" ],
        [ '.',      "the name '.'" ],
        [ '..',     "the name '..'" ],
        [ '1.data', 'a name that looks like an index prefix' ],
    );

    foreach my $case (@cases) {
        my ($name, $desc) = @{$case};
        dies_for(sub { $dir->subdir($name) }, "subdir dies for $desc");
    }

    is_deeply($dir->child_names(), [], 'the rejected names created nothing');

    dies_for(sub { $dir->subdir([ 'ok', 'bad/x' ]) }, 'subdir dies for a bad name in a batch');
    dies_for(sub { $dir->get('ok') }, 'the valid name of the batch was not created');
};

# get ################################
subtest 'get - direct child' => sub {
    my ($dir, $tmp) = new_root();
    $dir->subdir('a');

    my $first  = $dir->get('a');
    my $second = $dir->get('a');

    is($second,          $first,   'a repeated lookup returns the same node');
    is($first->path(),   "$tmp/a", 'the node reports its own path');
    is($first->parent(), $dir,     'the node reports its parent');

    my @cases = (
        [ ['b'],        'get dies for a missing child' ],
        [ ['a/b'],      "get dies for a name with '/'" ],
        [ [ 'a', 'b' ], 'get dies for two positional names' ],
    );

    foreach my $case (@cases) {
        my ($args, $desc) = @{$case};
        dies_for(sub { $dir->get(@{$args}) }, $desc);
    }
};

subtest 'get - chain' => sub {
    my ($dir, $tmp) = new_root();
    $dir->subdir('a');
    $dir->get('a')->subdir('b');
    $dir->get([ 'a', 'b' ])->subdir('c');

    is($dir->get([ 'a', 'b' ])->path(), "$tmp/a/b", 'a chain reaches a grandchild');
    is($dir->get([ 'a', 'b', 'c' ])->path(), "$tmp/a/b/c", 'a chain reaches a great-grandchild');

    dies_for(sub { $dir->get('c') },          'a deep node is invisible to a one-level lookup');
    dies_for(sub { $dir->get([ 'a', 'x' ]) }, 'get dies for a missing level of a chain');

    my @empty = (
        [ [],      'no names returns the node itself' ],
        [ [undef], 'an undefined chain returns the node itself' ],
        [ [ [] ],  'an empty chain returns the node itself' ],
    );

    foreach my $case (@empty) {
        my ($args, $desc) = @{$case};
        is($dir->get(@{$args}), $dir, $desc);
    }
};

subtest 'get - navigation' => sub {
    my ($dir, $tmp) = new_root();
    $dir->subdir('a');
    my $a = $dir->get('a');
    $a->subdir('b');
    my $b = $a->get('b');

    my @cases = (
        [ $dir, '.',                      $dir, "get('.') stays on the node" ],
        [ $b,   '..',                     $a,   "get('..') climbs to the parent" ],
        [ $b,   [ '..', '..' ],           $dir, 'a chain climbs two levels' ],
        [ $b,   [ '..', '..', 'a', 'b' ], $b,   'a chain climbs up and back down' ],
        [ $dir, [ 'a', '.', 'b' ],        $b,   "'.' inside a chain changes nothing" ],
    );

    foreach my $case (@cases) {
        my ($node, $names, $expected, $desc) = @{$case};
        is($node->get($names), $expected, $desc);
    }

    dies_for(sub { $dir->get('..') },           "get('..') dies at the root");
    dies_for(sub { $dir->get([ '..', '..' ]) }, 'get dies when a chain climbs above the root');
};

# want ###############################
subtest 'want - existing and missing levels' => sub {
    my ($dir, $tmp) = new_root();
    $dir->subdir('a');
    my $a = $dir->get('a');

    is($dir->want('a'),   $a,   'an existing child comes back as it is');
    is($dir->want(['a']), $a,   'a one-level chain finds it as well');
    is($dir->want(),      $dir, 'no names returns the node itself');
    is($dir->want([]),    $dir, 'an empty chain returns the node itself');

    my $leaf = $dir->want([ 'a', 'b', 'c' ]);

    is($leaf->path(), "$tmp/a/b/c", 'the missing levels are created and the deepest is returned');
    is($dir->path([ 'a', 'b' ]), "$tmp/a/b", 'an intermediate level is created too');
    is_deeply($a->child_names(), ['b'], 'a created level is attached to its parent');
};

subtest 'want - options are the subdir options' => sub {
    my ($dir, $tmp) = new_root();

    is(
        $dir->want([ 'a', 'b' ], ordered => 1)->path(), "$tmp/1.a/1.b",
        'every created level takes the options'
    );
    is($dir->want('a')->path(), "$tmp/1.a", 'an existing ordered child is found by its bare name');

    dies_for(sub { $dir->want('x', ordred => 1) }, 'want dies for an unknown option');
    dies_for(
        sub { $dir->want('a', ordred => 1) },
        'want dies for an unknown option even when the child exists'
    );

    my $disk = "$tmp/disk";
    my $proj = Paimon::DIR->new(path => $disk);
    my $leaf = $proj->want([ 'data', 'raw' ], mkdir => 1);

    ok(-d "$disk/data/raw", 'mkdir => 1 reaches the disk for every level');
    is($leaf->path(), "$disk/data/raw", 'the deepest node is returned');
};

subtest 'want - a bad name creates nothing' => sub {
    my ($dir, $tmp) = new_root();

    my @cases = (
        [ 'a/b',    "a name with '/'" ],
        [ '.',      "the name '.'" ],
        [ '..',     "the name '..'" ],
        [ '1.data', 'a name that looks like an index prefix' ],
    );

    foreach my $case (@cases) {
        my ($name, $desc) = @{$case};
        dies_for(sub { $dir->want([ 'ok', $name ]) }, "want dies for $desc");
        is_deeply($dir->child_names(), [], "nothing was created for $desc");
    }

    dies_for(sub { $dir->want('a', 'b') }, 'want dies for two positional names');
};

# path ###############################
subtest 'path - own path and child path' => sub {
    my ($dir, $tmp) = new_root();
    $dir->subdir('a');
    $dir->get('a')->subdir('b');

    my @cases = (
        [ $dir,           [],           $tmp,       'no names returns the node path' ],
        [ $dir,           'a',          "$tmp/a",   'a name returns the child path' ],
        [ $dir,           [ 'a', 'b' ], "$tmp/a/b", 'a chain returns the deep path' ],
        [ $dir,           '.',          $tmp,       "path('.') returns the node path" ],
        [ $dir->get('a'), '..',         $tmp,       "path('..') returns the parent path" ],
    );

    foreach my $case (@cases) {
        my ($node, $names, $expected, $desc) = @{$case};
        is($node->path($names), $expected, $desc);
    }

    dies_for(sub { $dir->path('nope') },   'path dies for a missing child');
    dies_for(sub { $dir->path('a', 'b') }, 'path dies for two positional names');
};

# mkdir ##############################
subtest 'mkdir - this node' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $dir = Paimon::DIR->new(path => "$tmp/fresh");

    is($dir->mkdir(), 1, 'one directory is created');
    ok(-d "$tmp/fresh", 'the directory is on disk');
    is($dir->mkdir(), 0, 'an existing directory is not counted');
};

subtest 'mkdir - missing parents' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $dir = Paimon::DIR->new(path => "$tmp/a/b/c");

    is($dir->mkdir(), 3, 'the missing parents are created with the node');
    ok(-d "$tmp/a/b/c", 'the deepest directory is on disk');
};

subtest 'mkdir - whole tree' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $dir = Paimon::DIR->new(path => "$tmp/proj");
    $dir->subdir([ 'data', 'code' ], ordered => 1);
    $dir->get('code')->subdir('lib');

    is($dir->mkdir(), 4, 'the root and every node below it are created');

    my @cases = (
        [ 'proj',            'the root directory exists' ],
        [ 'proj/1.data',     'an ordered child directory exists' ],
        [ 'proj/2.code/lib', 'a nested directory exists' ],
    );

    foreach my $case (@cases) {
        my ($rel, $desc) = @{$case};
        ok(-d "$tmp/$rel", $desc);
    }
};

subtest 'mkdir - recursive => 0' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $dir = Paimon::DIR->new(path => "$tmp/only");
    $dir->subdir('child');

    is($dir->mkdir(recursive => 0), 1, 'only the node itself is created');
    ok(-d "$tmp/only",        'the node directory exists');
    ok(!-e "$tmp/only/child", 'the child directory was not created');
};

subtest 'mkdir - failures' => sub {
    my $tmp  = tempdir(CLEANUP => 1);
    my $file = "$tmp/blocked";

    open my $fh, '>', $file or die "open '$file': $!";
    print $fh "x";
    close $fh;

    my $under_file = Paimon::DIR->new(path => "$file/sub");
    dies_for(sub { $under_file->mkdir() }, 'mkdir dies when a parent is a file');
    ok(!-e "$file/sub", 'nothing was created under the file');
};

done_testing();
