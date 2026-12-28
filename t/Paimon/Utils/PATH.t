use strict;
use warnings;
use Test::More;
use Cwd                   qw(abs_path getcwd);
use FindBin               qw($Bin);
use File::Basename        qw(basename dirname);
use File::Temp            qw(tempdir);
use File::Spec::Functions qw(catfile canonpath);

use lib "lib";
use Paimon::Utils::PATH;

# real_path ########################

subtest 'real_path - existing paths and normalization' => sub {
    my $orig_cwd = getcwd();
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = catfile($tmp_dir, 'test_file.txt');
    open my $fh, '>', $tmp_file or die "create $tmp_file: $!";
    close $fh;

    my $abs_tmp_file = abs_path($tmp_file);

    my $target = catfile($tmp_dir, 'target');
    mkdir $target or die "mkdir $target: $!";
    my $link = catfile($tmp_dir, 'link');
    symlink($target, $link) or die "symlink $link: $!";

    # Relative inputs are resolved against a known directory instead of the
    # test runner's cwd.
    chdir $tmp_dir or die "chdir $tmp_dir: $!";
    my $here    = abs_path('.');
    my $abs_bin = abs_path($Bin);

    # [ label, input, options, expected ]; a path that exists resolves to the
    # canonical name the kernel gives it.
    my @cases = (
        [ 'existing directory',    $Bin,                       {}, $abs_bin ],
        [ 'trailing slashes',      "$Bin/",                    {}, $abs_bin ],
        [ 'many trailing slashes', "$Bin//",                   {}, $abs_bin ],
        [ 'existing file',         $tmp_file,                  {}, $abs_tmp_file ],
        [ 'dot component',         "$tmp_dir/./test_file.txt", {}, $abs_tmp_file ],
        [ 'duplicate separators',  "$tmp_dir//test_file.txt",  {}, $abs_tmp_file ],

        [ 'current directory',      '.',             {}, $here ],
        [ 'parent directory',       '..',            {}, dirname($here) ],
        [ 'relative existing path', 'test_file.txt', {}, catfile($here, 'test_file.txt') ],
        [ 'symlink resolved',       $link,           {}, abs_path($target) ],

        [ 'must_work on a path', $tmp_file, { must_work => 1 }, $abs_tmp_file ],
    );
    foreach my $case (@cases) {
        my ($label, $input, $opts, $expected) = @{$case};
        is(real_path($input, %{$opts}), $expected, "real_path: $label");
    }

    chdir $orig_cwd or die "chdir back to $orig_cwd: $!";
};

subtest 'real_path - missing or dangling names return undef' => sub {
    my $orig_cwd = getcwd();
    my $tmp_dir  = tempdir(CLEANUP => 1);

    my $nonexistent   = '/nonexistent/path/that/does/not/exist';
    my $missing_rel   = 'no_such_relative_path_for_real_path_test';
    my $missing_entry = catfile($tmp_dir, 'missing_entry');
    my $dangling      = catfile($tmp_dir, 'dangling');
    symlink(catfile($tmp_dir, 'nowhere'), $dangling) or die "symlink $dangling: $!";

    chdir $tmp_dir or die "chdir $tmp_dir: $!";

    # A missing name whose parent exists answers undef however it is spelled:
    # canonpath() drops trailing separators before abs_path() sees the name,
    # so the asymmetric answers abs_path() gives for the bare and slashed
    # spellings cannot leak out.
    my @cases = (
        [ $nonexistent,        'an absolute missing path' ],
        [ $missing_rel,        'a relative missing path' ],
        [ "./$missing_rel/",   'a normalized missing path' ],
        [ $dangling,           'a dangling symlink' ],
        [ $missing_entry,      'a missing last component' ],
        [ "$missing_entry/",   'that missing path with a trailing separator' ],
        [ "$missing_entry///", 'that missing path with several trailing separators' ],
    );
    foreach my $case (@cases) {
        my ($input, $label) = @{$case};
        is(real_path($input), undef, "real_path returns undef for $label");
    }

    chdir $orig_cwd or die "chdir back to $orig_cwd: $!";
};

subtest 'real_path - trailing separators and platform names' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = catfile($tmp_dir, 'test_file.txt');
    open my $fh, '>', $tmp_file or die "create $tmp_file: $!";
    close $fh;

    # Dropping the separator must not empty the name: a root keeps it. A
    # trailing separator on an existing file is dropped like any other, so the
    # file is still returned.
    my @separator_cases = (
        [ '/',          '/',                 'keeps the root separator' ],
        [ '///',        '/',                 'keeps the root separator however it is written' ],
        [ "$tmp_file/", abs_path($tmp_file), 'ignores a trailing separator on a file' ],
    );
    foreach my $case (@separator_cases) {
        my ($input, $expected, $label) = @{$case};
        is(real_path($input), $expected, "real_path: $label");
    }

SKIP: {
        skip 'a backslash separates directories on Windows', 2 if ($^O eq 'MSWin32');

        # canonpath() follows the platform: on Unix a trailing backslash is
        # part of the name, so it must not be mistaken for a separator.
        my $backslashed = "$tmp_dir/weird\\";
        open my $bs_fh, '>', $backslashed or die "open $backslashed: $!";
        close $bs_fh;

        is(
            real_path($backslashed), abs_path($backslashed),
            'real_path keeps a trailing backslash that belongs to the name'
        );
        is(
            real_path("$tmp_file\\"), undef,
            'real_path does not read a trailing backslash as a separator'
        );
    }
};

subtest 'real_path - must_work failures' => sub {
    my $orig_cwd = getcwd();
    my $tmp_dir  = tempdir(CLEANUP => 1);

    my $nonexistent   = '/nonexistent/path/that/does/not/exist';
    my $missing_rel   = 'no_such_relative_path_for_real_path_test';
    my $missing_entry = catfile($tmp_dir, 'missing_entry');
    my $dangling      = catfile($tmp_dir, 'dangling');
    symlink(catfile($tmp_dir, 'nowhere'), $dangling) or die "symlink $dangling: $!";

    chdir $tmp_dir or die "chdir $tmp_dir: $!";

    my @cases = (
        [ 'missing path',           $nonexistent ],
        [ 'relative missing',       $missing_rel ],
        [ 'missing last component', $missing_entry ],
        [ 'dangling symlink',       $dangling ],
    );
    foreach my $case (@cases) {
        my ($label, $input) = @{$case};
        my $ok = eval { real_path($input, must_work => 1); 1 };
        ok(!$ok, "real_path dies when must_work => 1: $label");
    }

    # stop() confesses rather than dying with one line, so a failure keeps the
    # call stack.
    eval { real_path($missing_entry, must_work => 1) };
    like($@, qr/\n\t\S/, 'a must_work failure carries a stack trace');

    chdir $orig_cwd or die "chdir back to $orig_cwd: $!";
};

subtest 'real_path - invalid arguments' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = catfile($tmp_dir, 'test_file.txt');
    open my $fh, '>', $tmp_file or die "create $tmp_file: $!";
    close $fh;

    # [ label, input, options ]
    my @cases = (
        [ 'empty path',     '',        {} ],
        [ 'undef path',     undef,     {} ],
        [ 'unknown option', $tmp_file, { mustwork => 1 } ],
    );
    foreach my $case (@cases) {
        my ($label, $input, $opts) = @{$case};
        my $ok = eval { real_path($input, %{$opts}); 1 };
        ok(!$ok, "real_path dies: $label");
    }
};

# A pipe fd: abs_path() used to build a pseudo name such as
# /proc/1234/fd/pipe:[5678] for it, which is not a path at all;
# fast_abs_path() cannot resolve it and says so with undef.
subtest 'real_path - pipe fd' => sub {
SKIP: {
        skip 'needs /proc/self/fd', 2 unless (-d '/proc/self/fd');

        pipe(my $read_end, my $write_end) or die "pipe: $!";
        my $pipe_path = '/proc/self/fd/' . fileno($read_end);

        is(
            real_path($pipe_path), undef,
            'real_path returns undef for a pipe fd'
        );

        my $ok = eval { real_path($pipe_path, must_work => 1); 1 };
        ok(!$ok, 'real_path dies for a pipe fd with must_work');
    }
};

# A tree deeper than PATH_MAX: the kernel still stats the short relative name,
# but abs_path has to build the absolute name and fails there, so it returns
# undef for a path that exists. The tree is built with chdir so that no single
# path string exceeds the limit.
subtest 'real_path - beyond PATH_MAX' => sub {
    my $orig_cwd = getcwd();
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $name     = 'd' x 200;
    my $depth    = 22;
    my @built;

    my $skip_reason;
    eval {
        chdir $tmp_dir or die "chdir: $!";
        for (1 .. $depth) {
            mkdir $name or die "mkdir: $!";
            chdir $name or die "chdir: $!";
            push @built, $name;
        }
        open my $deep_fh, '>', 'leaf.txt' or die "open leaf: $!";
        close $deep_fh;
        1;
    } or $skip_reason = "cannot build a tree deeper than PATH_MAX: $@";

    if (!defined $skip_reason && defined abs_path('leaf.txt')) {
        $skip_reason = 'abs_path resolves paths beyond PATH_MAX here';
    }

SKIP: {
        skip $skip_reason, 4 if ($skip_reason);

        ok(
            -e 'leaf.txt',
            'the deep path still exists for stat'
        );
        ok(
            !defined abs_path('leaf.txt'),
            'abs_path returns undef for the deep path'
        );

        is(
            real_path('leaf.txt'), undef,
            'real_path returns undef for the deep path'
        );

        ok(
            !eval { real_path('leaf.txt', must_work => 1); 1 },
            'real_path dies when abs_path returns undef with must_work'
        );
    }

    # Unwind whatever was built and restore the working directory.
    unlink 'leaf.txt';
    while (@built) {
        pop @built;
        chdir '..';
        rmdir $name;
    }
    chdir $orig_cwd or die "chdir back to $orig_cwd: $!";
};

# Shapes the cases below are built from. Every creator takes the path it makes,
# creates the parent directories it needs, and returns that path, so a case
# stays one line.
sub _make_dirs {
    my ($dir) = @_;

    return $dir if ($dir eq '.' || -d $dir);
    _make_dirs(dirname($dir));
    mkdir $dir or die "mkdir $dir: $!";

    return $dir;
}

sub _file_with {
    my ($path, $content, $mode) = @_;

    _make_dirs(dirname($path));
    open my $fh, '>', $path or die "create $path: $!";
    print $fh $content if (defined $content);
    close $fh;
    chmod $mode, $path if (defined $mode);

    return $path;
}

# An empty file, for the cases that only care whether a path exists.
sub _empty_file {
    my ($path) = @_;

    return _file_with($path);
}

# A directory holding the given relative paths, all of them empty files.
sub _dir_with {
    my ($root, @paths) = @_;

    _make_dirs($root);
    _empty_file(catfile($root, $_)) foreach (@paths);

    return $root;
}

sub _content {
    my ($path) = @_;

    open my $fh, '<', $path or die "read $path: $!";
    local $/;
    my $content = <$fh>;
    close $fh;

    return $content;
}

sub _mode {
    my ($path) = @_;

    my @stat = stat($path);
    die "stat $path: $!" unless (@stat);

    return sprintf('%04o', $stat[2] & 07777);
}

subtest 'rm_paths - default removal' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);

    my $file1   = _empty_file(catfile($tmp_dir, 'test_to_remove1.txt'));
    my $file2   = _empty_file(catfile($tmp_dir, 'test_to_remove2.txt'));
    my $tree    = _dir_with(catfile($tmp_dir, 'tree'), 'sub/nested.txt');
    my $missing = catfile($tmp_dir, 'missing');

    # [ label, paths, expected count ]
    my @cases = (
        [ 'an array reference of files', [$file1], 1 ],
        [ 'a scalar file path',          $file2,   1 ],
        [ 'a directory tree',            $tree,    1 ],
        [ 'a missing path',              $missing, 0 ],
    );

    foreach my $case (@cases) {
        my ($label, $paths, $count) = @{$case};

        is(rm_paths($paths), $count, "removes $label and returns the count");

        my @removed = ref $paths ? @{$paths} : $paths;
        ok(!-e $_, "$_ is deleted or absent") foreach @removed;
    }
};

subtest 'rm_paths - recursive option' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $tree    = _dir_with(catfile($tmp_dir, 'tree'), 'file.txt');

    my $ok = eval { rm_paths([$tree], recursive => 0); 1 };
    ok(!$ok,                          'refuses a directory when recursive is disabled');
    ok(-e catfile($tree, 'file.txt'), 'leaves the refused directory untouched');

    is(rm_paths([$tree]), 1, 'removes the directory with the default recursive behavior');
    ok(!-e $tree, 'the directory is gone');
};

subtest 'rm_paths - force option' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $missing = catfile($tmp_dir, 'missing');

    my $ok = eval { rm_paths([$missing], force => 0); 1 };
    ok(!$ok, 'refuses a missing path when force is disabled');
};

subtest 'rm_paths - multiple paths' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my @files   = map { _empty_file(catfile($tmp_dir, "file_$_.txt")) } 1 .. 3;

    is(rm_paths(\@files),             3, 'returns the number of removed paths');
    is(scalar(grep { -e $_ } @files), 0, 'all paths are removed');
};

subtest 'rm_paths - continues with later paths after a failure' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);

    my $missing       = catfile($tmp_dir, 'missing');
    my $after_missing = _empty_file(catfile($tmp_dir, 'after_missing.txt'));

    my $ok = eval { rm_paths([ $missing, $after_missing ], force => 0); 1 };
    ok(!$ok,               'reports a missing path failure');
    ok(!-e $after_missing, 'still removes later paths');

    my $after_guard = _empty_file(catfile($tmp_dir, 'after_guard.txt'));
    $ok = eval { rm_paths([ '.', $after_guard ]); 1 };
    ok(!$ok,             'reports a guarded path failure');
    ok(!-e $after_guard, 'still removes later paths after a guard refusal');
};

subtest 'rm_paths - symbolic links' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $target  = _dir_with(catfile($tmp_dir, 'target'), 'data.txt');
    my $link    = catfile($tmp_dir, 'link');

SKIP: {
        skip 'symlink is not available', 3 unless (symlink($target, $link));

        is(rm_paths([$link]), 1, 'removes a link like a file');
        ok(!-e $link,                       'the link itself is gone');
        ok(-e catfile($target, 'data.txt'), 'the link target is untouched');
    }
};

subtest 'rm_paths - protected path guards' => sub {
    my @relative = ('.', '..', './', 'a/.', 'a/./');

    foreach my $name (@relative) {
        my $ok = eval { rm_paths([$name]); 1 };
        ok(!$ok, "refuses '$name'");
    }

    foreach my $name ('.', 'a/..') {
        my $ok = eval { rm_paths([$name], recursive => 0); 1 };
        ok(!$ok, "refuses '$name' without recursive removal");
    }

    my $root_ok = eval { rm_paths(['/']); 1 };
    ok(!$root_ok, 'refuses a filesystem root');
};

subtest 'rm_paths - trailing separator demands a directory' => sub {
    my $tmp  = tempdir(CLEANUP => 1);
    my $file = _empty_file(catfile($tmp, 'plain.txt'));
    my $tree = _dir_with(catfile($tmp, 'tree'), 'file.txt');

    # A trailing separator asks for a directory, so removing a plain file by
    # spelling it that way is refused instead of silently succeeding.
    my $ok = eval { rm_paths(["$file/"]); 1 };
    ok(!$ok,     'refuses a file written with a trailing separator');
    ok(-e $file, 'and the file is left alone');

    is(rm_paths(["$tree/"]), 1, 'removes a directory written with a trailing separator');
    ok(!-e $tree, 'and the directory is gone');

    my $target = _dir_with(catfile($tmp, 'target'), 'data.txt');
    my $link   = catfile($tmp, 'link');

SKIP: {
        skip 'symlink is not available', 3 unless (symlink($target, $link));

        $ok = eval { rm_paths(["$link/"]); 1 };
        ok(!$ok,     'refuses a link to a directory written with a trailing separator');
        ok(-l $link, 'and the link is still there');
        ok(-e catfile($target, 'data.txt'), 'and its target is untouched');
    }
};

subtest 'rm_paths - platform path separators' => sub {
SKIP: {
        skip 'a backslash separates directories on Windows', 2 if ($^O eq 'MSWin32');

        my $tmp_dir = tempdir(CLEANUP => 1);
        my $odd     = _empty_file(catfile($tmp_dir, q{a\.}));

        is(rm_paths([$odd]), 1, 'treats a backslash as part of a Unix file name');
        ok(!-e $odd, 'the file with a backslash in its name is gone');
    }
};

subtest 'rm_paths - invalid arguments and options' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $path    = catfile($tmp_dir, 'path.txt');

    # Each item is the flattened argument list passed to rm_paths().
    my @cases = (
        [ 'a non-array path list', [ { path => $tmp_dir } ] ],
        [ 'an unknown option',     [ [$path], recurse => 1 ] ],
        [ 'an empty path',         [ [''] ] ],
        [ 'an empty path list',    [ [] ] ],
    );

    foreach my $case (@cases) {
        my ($label, $args) = @{$case};
        my $ok = eval { rm_paths(@{$args}); 1 };
        ok(!$ok, "refuses $label");
    }
};

subtest 'rm_paths - unremovable entries' => sub {
SKIP: {
        my $skip = $> == 0 || $^O eq 'MSWin32';
        skip 'permissions are not enforced for root or on Windows', 1 if ($skip);

        my $tmp_dir = tempdir(CLEANUP => 1);
        my $deep    = _dir_with(catfile($tmp_dir, 'deep'), 'sub/file.txt');
        my $locked  = catfile($deep, 'sub');

        chmod 0555, $locked;
        my $ok = eval { rm_paths([$deep]); 1 };
        ok(!$ok, 'refuses a tree containing an unremovable entry');

        chmod 0755, $locked;
        rm_paths([$deep]);
    }
};

# nonempty_dir ########################

subtest 'nonempty_dir - directory entries' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $n       = 0;

    # Each fixture fills the directory it is handed.
    my $a_file   = sub { _file_with(catfile($_[0], 'file.txt')) };
    my $a_subdir = sub { _make_dirs(catfile($_[0], 'sub')) };
    my $a_hidden = sub { _file_with(catfile($_[0], '.hidden')) };
    my $a_broken = sub { symlink(catfile($_[0], 'nowhere'), catfile($_[0], 'broken')) };

    # [ label, fixture, expected answer ]
    my @cases = (
        [ 'an empty directory',                  undef,     0 ],
        [ 'a file',                              $a_file,   1 ],
        [ 'a subdirectory that is itself empty', $a_subdir, 1 ],
        [ 'a hidden file',                       $a_hidden, 1 ],
        [ 'a dangling symbolic link',            $a_broken, 1 ],
    );

    foreach my $case (@cases) {
        my ($label, $make, $want) = @{$case};

        my $dir = catfile($tmp_dir, 'case_' . ++$n);
        _make_dirs($dir);
        $make->($dir) if ($make);

        is(nonempty_dir($dir), $want, "answers $want for $label");
    }

    # A fifo counts like any other entry, but it needs its own guard because
    # mkfifo is not available everywhere.
SKIP: {
        my $with_fifo = _make_dirs(catfile($tmp_dir, 'with_fifo'));

        my $skip = system("mkfifo '$with_fifo/pipe' 2>/dev/null") != 0;
        skip 'mkfifo is not available', 1 if ($skip);

        is(nonempty_dir($with_fifo), 1, 'answers 1 for a fifo');
    }
};

subtest 'nonempty_dir - trailing separator' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $trailing = _dir_with(catfile($tmp_dir, 'trailing'), 'file.txt');

    my @cases = (
        [ 'a path with a trailing separator',         "$trailing/",   1 ],
        [ 'a path with multiple trailing separators', "$trailing///", 1 ],
    );
    foreach my $case (@cases) {
        my ($label, $path, $want) = @{$case};
        is(nonempty_dir($path), $want, "answers $want for $label");
    }
};

subtest 'nonempty_dir - directory symlinks' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);

    # A link to a directory is accepted, and its target is what gets read.
    my $empty_target = _make_dirs(catfile($tmp_dir, 'link_target_empty'));
    my $busy_target  = _dir_with(catfile($tmp_dir, 'link_target_busy'), 'file.txt');
    my $link         = catfile($tmp_dir, 'link');

SKIP: {
        skip 'symlink is not available', 2 unless (symlink($empty_target, $link));

        is(nonempty_dir($link), 0, 'answers 0 for a link to an empty directory');

        unlink $link;
        symlink($busy_target, $link) or die "symlink: $!";
        is(nonempty_dir($link), 1, 'answers 1 for a link to a non-empty directory');
    }
};

subtest 'nonempty_dir - invalid arguments' => sub {
    my $tmp_dir      = tempdir(CLEANUP => 1);
    my $regular_file = _file_with(catfile($tmp_dir, 'regular.txt'));

    my $dangling = catfile($tmp_dir, 'dangling');
    symlink(catfile($tmp_dir, 'nowhere'), $dangling);

    # [ label, argument ]
    my @refused = (
        [ 'a missing path',  catfile($tmp_dir, 'nonexistent') ],
        [ 'a regular file',  $regular_file ],
        [ 'a dangling link', $dangling ],
        [ 'an empty path',   '' ],
        [ 'an undef path',   undef ],
        [ 'a reference',     [] ],
    );
    foreach my $case (@refused) {
        my ($label, $arg) = @{$case};
        my $ok = eval { nonempty_dir($arg); 1 };
        ok(!$ok, "nonempty_dir refuses $label");
    }
};

subtest 'nonempty_dir - unreadable directory' => sub {
SKIP: {
        skip 'permissions are not enforced for root', 1 if ($> == 0);

        my $tmp_dir = tempdir(CLEANUP => 1);
        my $locked  = _make_dirs(catfile($tmp_dir, 'locked'));
        chmod 0000, $locked;
        my $ok = eval { nonempty_dir($locked); 1 };
        chmod 0755, $locked;

        ok(!$ok, 'an unreadable directory is refused instead of answered');
    }
};

subtest 'read_dir - empty directory' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);

    is_deeply([ read_dir($tmp_dir) ], [], 'returns no entries');
};

subtest 'read_dir - lists direct entries' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);

    _file_with(catfile($tmp_dir, 'bravo.txt'));
    _file_with(catfile($tmp_dir, 'alpha.txt'));
    _file_with(catfile($tmp_dir, '.hidden'));
    _make_dirs(catfile($tmp_dir, 'charlie'));
    _make_dirs(catfile($tmp_dir, 'subdir'));

    # Filesystem order is not guaranteed, so compare sorted names.
    is_deeply(
        [ sort(read_dir($tmp_dir)) ],
        [ '.hidden', 'alpha.txt', 'bravo.txt', 'charlie', 'subdir' ],
        'returns files, directories and hidden entries without . and ..'
    );
};

subtest 'read_dir - dangling symbolic link entry' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $target  = catfile($tmp_dir, 'nowhere');
    my $link    = catfile($tmp_dir, 'broken');

SKIP: {
        skip 'symlink is not available', 1 unless symlink($target, $link);
        is_deeply(
            [ read_dir($tmp_dir) ], ['broken'],
            'returns a dangling symbolic link by name'
        );
    }
};

subtest 'read_dir - directory symbolic link argument' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $target  = _dir_with(catfile($tmp_dir, 'target'), 'alpha.txt');
    my $link    = catfile($tmp_dir, 'link');

SKIP: {
        skip 'symlink is not available', 1 unless symlink($target, $link);
        is_deeply(
            [ read_dir($link) ], ['alpha.txt'],
            'reads the target directory through a symbolic link'
        );
    }
};

subtest 'read_dir - direct entries only' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    _dir_with(catfile($tmp_dir, 'subdir'), catfile('nested', 'child.txt'));

    is_deeply(
        [ read_dir($tmp_dir) ], ['subdir'],
        'does not list entries below a child directory'
    );
};

subtest 'read_dir - trailing separator' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $dir     = _dir_with(catfile($tmp_dir, 'trailing'), 'alpha.txt', 'bravo.txt');

    is_deeply(
        [ sort(read_dir("$dir/")) ],
        [ 'alpha.txt', 'bravo.txt' ],
        'accepts a path with a trailing separator'
    );
};

subtest 'read_dir - scalar context' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $dir     = _dir_with(catfile($tmp_dir, 'counted'), 'alpha.txt', 'bravo.txt');

    is(scalar(read_dir($dir)), 2, 'returns the entry count in scalar context');
};

subtest 'read_dir - invalid arguments' => sub {
    my $tmp_dir      = tempdir(CLEANUP => 1);
    my $regular_file = _file_with(catfile($tmp_dir, 'regular.txt'));

    # [ label, argument ]
    my @refused = (
        [ 'a missing path', catfile($tmp_dir, 'nonexistent') ],
        [ 'a regular file', $regular_file ],
        [ 'an empty path',  '' ],
        [ 'an undef path',  undef ],
    );

    foreach my $case (@refused) {
        my ($label, $arg) = @{$case};
        my $ok = eval { read_dir($arg); 1 };
        ok(!$ok, "refuses $label");
    }
};

subtest 'read_dir - unreadable directory' => sub {
SKIP: {
        skip 'permissions are not enforced for root', 1 if ($> == 0);

        my $tmp_dir = tempdir(CLEANUP => 1);
        my $locked  = _make_dirs(catfile($tmp_dir, 'locked'));
        chmod 0000, $locked;
        my $ok = eval { read_dir($locked); 1 };
        chmod 0755, $locked;

        ok(!$ok, 'an unreadable directory is refused instead of answered');
    }
};

subtest 'dir_has - existing names' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $dir     = _dir_with(catfile($tmp_dir, 'tree'), 'a.txt', 'b.txt');
    _make_dirs(catfile($dir, 'subdir', 'inner'));

    # (label, names, expected answer)
    my @cases = (
        [ 'a single file name',         'a.txt',                    1 ],
        [ 'every name in the list',     [ 'a.txt', 'b.txt' ],       1 ],
        [ 'a missing name in the list', [ 'a.txt', 'missing.txt' ], 0 ],
        [ 'a directory',                'subdir',                   1 ],
        [ 'a relative subpath',         'subdir/inner',             1 ],
        [ 'a literal wildcard',         '*.txt',                    0 ],
    );

    foreach my $case (@cases) {
        my ($label, $names, $want) = @{$case};
        is(dir_has($dir, $names), $want, "answers $want for $label");
    }
};

subtest 'dir_has - trailing separators and path lookup' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $dir     = _dir_with(catfile($tmp_dir, 'tree'), 'a.txt');
    _make_dirs(catfile($dir, 'subdir'));

    my @cases = (
        [ 'a trailing separator on a directory', 'subdir/',     1 ],
        [ 'a trailing separator after a file',   'a.txt/',      0 ],
        [ 'a path below a file',                 'a.txt/extra', 0 ],
    );

    foreach my $case (@cases) {
        my ($label, $name, $want) = @{$case};
        is(dir_has($dir, $name), $want, "answers $want for $label");
    }
};

subtest 'dir_has - platform path separators' => sub {
SKIP: {
        skip 'a backslash separates directories on Windows', 1 if ($^O eq 'MSWin32');

        my $dir = tempdir(CLEANUP => 1);
        _file_with(catfile($dir, q{a\..\b}));

        ok(dir_has($dir, q{a\..\b}), 'a backslash is part of the name on Unix');
    }
};

subtest 'dir_has - symbolic links' => sub {
SKIP: {
        skip 'symbolic links are not available', 2 if ($^O eq 'MSWin32');

        my $tmp_dir = tempdir(CLEANUP => 1);
        my $dir     = _make_dirs(catfile($tmp_dir, 'tree'));
        my $outside = tempdir(CLEANUP => 1);
        _file_with(catfile($outside, 'passwd'));

        my $link = catfile($dir, 'link');
        symlink($outside, $link);

        my $dangling = catfile($dir, 'dangling');
        symlink(catfile($dir, 'nowhere'), $dangling);

        # A link is followed wherever it leads: the question is about the name,
        # not about the part of the tree the entry happens to live in.
        ok(dir_has($dir, 'link/passwd'), 'follows a link out of the directory');
        ok(dir_has($dir, 'dangling'),    'counts a dangling symbolic link as present');
    }
};

subtest 'dir_has - non-regular entries' => sub {
SKIP: {
        skip 'a fifo is not available', 1 if ($^O eq 'MSWin32');

        my $dir = tempdir(CLEANUP => 1);
        my $rc  = system("mkfifo '$dir/pipe'");
        skip 'mkfifo is not available', 1 if ($rc != 0);

        ok(dir_has($dir, 'pipe'), 'counts a fifo as present');
    }
};

subtest 'dir_has - invalid relative names' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $dir     = _dir_with(catfile($tmp_dir, 'tree'), 'a.txt');

    my @refused = (
        [ 'an empty name',           '' ],
        [ 'a dot',                   '.' ],
        [ 'a dot dot',               '..' ],
        [ 'an absolute path',        '/etc/passwd' ],
        [ 'a parent escape',         '../a.txt' ],
        [ 'an inner escape',         'subdir/../a.txt' ],
        [ 'a dot after a separator', 'subdir/.' ],
    );

    foreach my $case (@refused) {
        my ($label, $name) = @{$case};
        my $ok = eval { dir_has($dir, $name); 1 };
        ok(!$ok, "refuses $label");
    }
};

subtest 'dir_has - invalid name arguments' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $dir     = _dir_with(catfile($tmp_dir, 'tree'), 'a.txt');

    my @refused = (
        [ 'an empty list of names',    [] ],
        [ 'an undef name',             [ 'a.txt', undef ] ],
        [ 'names that are not arrays', {} ],
    );

    foreach my $case (@refused) {
        my ($label, $names) = @{$case};
        my $ok = eval { dir_has($dir, $names); 1 };
        ok(!$ok, "refuses $label");
    }
};

subtest 'dir_has - invalid directories' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $file    = _file_with(catfile($tmp_dir, 'a.txt'));
    my $missing = catfile($tmp_dir, 'missing_dir');

    my @refused = (
        [ 'a directory that is a file', $file,    'x' ],
        [ 'a missing directory',        $missing, 'x' ],
    );

    foreach my $case (@refused) {
        my ($label, $dir, $names) = @{$case};
        my $ok = eval { dir_has($dir, $names); 1 };
        ok(!$ok, "refuses $label");
    }
};

subtest 'nonempty_file - regular file size' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $n       = 0;

    # [ label, content, expected answer ]
    my @cases = (
        [ 'a file with one line',          "data\n", 1 ],
        [ 'a file with a single byte',     'x',      1 ],
        [ 'a file holding only a newline', "\n",     1 ],
        [ 'a zero-length file',            '',       0 ],
    );

    foreach my $case (@cases) {
        my ($label, $content, $want) = @{$case};

        my $file = _file_with(catfile($tmp_dir, 'case_' . ++$n), $content);
        is(nonempty_file($file), $want, "answers $want for $label");
    }
};

subtest 'nonempty_file - path spelling' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $plain   = _file_with(catfile($tmp_dir, 'plain.txt'), 'data');

    is(nonempty_file($plain),                 1, 'answers 1 for a plain path');
    is(nonempty_file("$tmp_dir/./plain.txt"), 1, 'answers 1 for a path with a dot component');
};

subtest 'nonempty_file - symbolic links' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $plain   = _file_with(catfile($tmp_dir, 'plain.txt'), 'data');
    my $link    = catfile($tmp_dir, 'link.txt');

SKIP: {
        skip 'symlink is not available', 2 unless (symlink($plain, $link));

        is(nonempty_file($link), 1, 'answers 1 for a link to a non-empty file');

        my $empty_target = _empty_file(catfile($tmp_dir, 'link_target.txt'));
        unlink $link;
        symlink($empty_target, $link) or die "symlink: $!";
        is(nonempty_file($link), 0, 'answers 0 for a link to an empty file');
    }
};

subtest 'nonempty_file - non-regular entries' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);

SKIP: {
        my $pipe = catfile($tmp_dir, 'pipe');
        skip 'mkfifo is not available', 1 if (system("mkfifo '$pipe' 2>/dev/null") != 0);

        is(nonempty_file($pipe), 0, 'answers 0 for a fifo');
    }
};

subtest 'nonempty_file - invalid arguments' => sub {
    my @refused = (
        [ 'an empty path', '' ],
        [ 'an undef path', undef ],
        [ 'a reference',   [] ],
    );

    foreach my $case (@refused) {
        my ($label, $arg) = @{$case};
        my $ok = eval { nonempty_file($arg); 1 };
        ok(!$ok, "refuses $label");
    }
};

subtest 'nonempty_file - missing or dangling paths' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $dangling = catfile($tmp_dir, 'dangling');
    symlink(catfile($tmp_dir, 'nowhere'), $dangling);

    my @refused = (
        [ 'a missing path',  catfile($tmp_dir, 'nonexistent') ],
        [ 'a dangling link', $dangling ],
    );

    foreach my $case (@refused) {
        my ($label, $path) = @{$case};
        my $ok = eval { nonempty_file($path); 1 };
        ok(!$ok, "refuses $label");
    }
};

subtest 'nonempty_file - directories' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $dir     = _make_dirs(catfile($tmp_dir, 'a_dir'));

    my $ok = eval { nonempty_file($dir); 1 };
    ok(!$ok, 'refuses a directory');
};

# cp_paths is split along one axis: a legal call either places a copy where
# cp -r would or keeps what cp -r would keep; an illegal one is refused before
# anything is written. Every case builds its own tree, so no case can observe
# what another one left behind.

# --- legal: where a copy lands ---

subtest 'cp_paths copies a file to a missing name' => sub {
    my $tmp      = tempdir(CLEANUP => 1);
    my $src_text = "test content\n";
    my $src      = _file_with(catfile($tmp, 'source.txt'), $src_text);
    my $dst      = catfile($tmp, 'copy.txt');

    ok(cp_paths($src, $dst), 'a file is copied to the name asked for');
    is(_content($dst), $src_text, 'and the copy holds the same bytes');
};

sub _test_copy_dir_ok {
    my ($src, $expected_dst) = @_;
    ok(-e $expected_dst, "and the copy succeeds");
    is_deeply(
        [ sort(read_dir($src)) ], [ sort(read_dir($expected_dst)) ],
        'a directory brings its entries with it'
    );
    foreach (read_dir($expected_dst)) {
        my $src_file = catfile($src,          $_);
        my $dst_file = catfile($expected_dst, $_);
        is(_content($src_file), _content($dst_file), 'and the copy holds the same bytes');
    }
}

sub _test_copy_dir {
    my ($src, $dst, $expected_dst) = @_;
    _file_with(catfile($src, "file$_.txt"),  "file$_\n") foreach 1 .. 2;
    _file_with(catfile($src, ".file$_.txt"), "file$_\n") foreach 1 .. 2;

    ok(cp_paths($src, $dst), 'a directory is copied');
    _test_copy_dir_ok($src, $expected_dst);
}

subtest 'cp_paths copies a directory to a missing name' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = catfile($tmp, 'source_dir');
    my $dst = catfile($tmp, 'copy_dir');
    _test_copy_dir($src, $dst, $dst);
};

subtest 'cp_paths copies an empty directory' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = _make_dirs(catfile($tmp, 'empty'));
    my $dst = catfile($tmp, 'empty_copy');

    ok(cp_paths($src, $dst), 'an empty directory is copied');
    ok(-d $dst,              'and the copy is a directory');
    ok(!nonempty_dir($dst),  'and the copy is empty');
};

subtest 'cp_paths copies into an existing directory' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = catfile($tmp, 'source_dir');
    my $dst = _make_dirs(catfile($tmp, 'existing'));
    _test_copy_dir($src, $dst, catfile($dst, basename($src)));
};

subtest 'cp_paths copies with a redundant separator' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = catfile($tmp, 'source_dir');
    my $dst = _make_dirs(catfile($tmp, 'existing_slash'));
    _test_copy_dir("$src/", $dst, catfile($dst, basename(canonpath($src))));
};

subtest 'cp_paths copies with redundant separators' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = catfile($tmp, 'source_dir');
    my $dst = _make_dirs(catfile($tmp, 'existing_slash'));
    _test_copy_dir("$src//", "$dst/./", catfile($dst, basename(canonpath($src))));
};

# --- legal: what an existing destination keeps ---

subtest 'cp_paths overwrites and keeps inside an existing directory' => sub {
    my $tmp        = tempdir(CLEANUP => 1);
    my $src_parent = catfile($tmp,        'from');
    my $dst_parent = catfile($tmp,        'to');
    my $src        = catfile($src_parent, 'merge_dir');
    my $dst        = catfile($dst_parent, 'merge_dir');

    my ($to_overwrite, $to_keep) = qw(ONE.txt KEEP.txt);
    my ($new_text, $old_text, $keep_text) = qw(NEW OLD KEEP);
    my $src_file  = _file_with(catfile($src, $to_overwrite), $new_text);
    my $dst_file  = _file_with(catfile($dst, $to_overwrite), $old_text);
    my $keep_file = _file_with(catfile($dst, $to_keep), $keep_text);

    is(_content($dst_file), $old_text, 'the old file has not been overwritten yet');
    ok(cp_paths($src, $dst_parent), 'an existing directory is merged by basename');
    is(_content($dst_file),  $new_text,  'and is overwritten');
    is(_content($keep_file), $keep_text, 'an entry the source does not have is kept');
};

subtest 'cp_paths copies a symbolic link inside the tree' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = catfile($tmp, 'link_src');
    my $dst = catfile($tmp, 'link_copy');

    my $src_file  = _file_with(catfile($src, 'a.txt'), "A");
    my $dst_file  = catfile($dst, 'link');
    my $link_file = catfile($src, 'link');

SKIP: {
        skip 'symlink is not available', 2 unless (symlink($src_file, $link_file));

        ok(cp_paths($src, $dst), 'a tree containing symbolic link is copied');
        ok(-l $dst_file,         'a link inside the tree is copied as a link');
        is(readlink($dst_file), $src_file, 'with the same target');
    }
};

subtest 'cp_paths copies a symbolic link given as the source' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = catfile($tmp, 'link_src');

    my $src_file = _file_with(catfile($src, 'a.txt'), "A");
    my $dst_file = catfile($tmp, 'top_link_copy');
    my $top      = catfile($tmp, 'top_link');

SKIP: {
        skip 'symlink is not available', 2 unless (symlink($src_file, $top));

        cp_paths($top, $dst_file);
        ok(-l $dst_file, 'a link given as the source is copied as a link');
        is(readlink($dst_file), $src_file, 'with the same target');
    }
};

# --- illegal: what is refused, with nothing written first ---

subtest 'cp_paths refuses a missing source' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = catfile($tmp, 'missing');
    my $dst = catfile($tmp, 'out_missing');

    my $ok = eval { cp_paths($src, $dst); 1 };
    ok(!$ok,     'a missing source is refused');
    ok(!-e $dst, 'and nothing is created at the destination');
};

subtest 'cp_paths rejects wildcard source paths' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $dir = _dir_with(catfile($tmp, 'source_dir'), 'file1.txt');

    my @cases = (
        [ 'a trailing wildcard', catfile($dir, '*') ],
        [ 'a filename pattern',  catfile($dir, '*.txt') ],
        [ 'a middle wildcard',   catfile($tmp, '*_dir', 'file1.txt') ],
        [ 'a bare wildcard',     '*' ],
    );

    for my $i (0 .. $#cases) {
        my ($label, $src) = @{ $cases[$i] };
        my $dst = catfile($tmp, "wildcard_dst_$i");

        my $ok = eval { cp_paths($src, $dst); 1 };
        ok(!$ok,     "$label is refused");
        ok(!-e $dst, "$label creates no destination");
    }
};

subtest 'cp_paths refuses an empty source' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $dst = catfile($tmp, 'out_empty');

    my $ok = eval { cp_paths('', $dst); 1 };
    ok(!$ok,     'an empty source is refused');
    ok(!-e $dst, 'and nothing is created at the destination');
};

subtest 'cp_paths refuses a directory onto a file' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = catfile($tmp, 'source_dir');
    _file_with(catfile($src, 'file1.txt'), "file1\n");

    my $keep_text = "KEEP";
    my $dst       = _file_with(catfile($tmp, 'plain_file'), $keep_text);

    my $ok = eval { cp_paths($src, $dst); 1 };
    ok(!$ok, 'a directory is not copied onto a file');
    is(_content($dst), $keep_text, 'and the refused target is left alone');
};

subtest 'cp_paths refuses a file onto itself' => sub {
    my $tmp  = tempdir(CLEANUP => 1);
    my $text = "test content\n";
    my $file = _file_with(catfile($tmp, 'source.txt'), $text);

    my $ok = eval { cp_paths($file, $file); 1 };
    ok(!$ok, 'a file copied onto itself is refused');
    is(_content($file), $text, 'and nothing at the source changes');
};

subtest 'cp_paths refuses a symbolic link onto itself' => sub {
    my $tmp  = tempdir(CLEANUP => 1);
    my $file = _file_with(catfile($tmp, 'target.txt'), 'T');
    my $link = catfile($tmp, 'self_link');

SKIP: {
        skip 'symlink is not available', 2 unless (symlink($file, $link));

        my $ok = eval { cp_paths($link, $link); 1 };
        ok(!$ok,                                 'a link copied onto itself is refused');
        ok(-l $link && readlink($link) eq $file, 'and the link is left exactly as it was');
    }
};

subtest 'cp_paths refuses a directory into itself' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = catfile($tmp, 'source_dir');
    my $dst = catfile($src, 'inner');
    _file_with(catfile($src, 'file1.txt'), "file1\n");

    my $ok = eval { cp_paths($src, $dst); 1 };
    ok(!$ok,     'a directory copied into itself is refused');
    ok(!-e $dst, 'and nothing is created inside the source');
};

subtest 'cp_paths refuses a destination that resolves into the source' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = _dir_with(catfile($tmp, 'source'), 'file.txt');
    my $in  = catfile($tmp, 'into_source');

SKIP: {
        skip 'symlink is not available', 2 unless (symlink($src, $in));

        # The destination reads as a name outside the source but resolves inside
        # it: the copy would create the directory it is walking and run away.
        my $ok = eval { cp_paths($src, catfile($in, 'copy')); 1 };
        ok(!$ok,                      'a destination inside the source through a link is refused');
        ok(!-e catfile($src, 'copy'), 'and nothing is created inside the source');
    }
};

subtest 'cp_paths refuses a destination below a file' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = _file_with(catfile($tmp, 'source.txt'), "test content\n");
    my $dst = _file_with(catfile($tmp, 'plain_file'), "KEEP");

    my $ok = eval { cp_paths($src, catfile($dst, 'sub.txt')); 1 };
    ok(!$ok, 'a destination below a file is refused');
};

subtest 'cp_paths refuses a destination below a missing directory' => sub {
    my $tmp     = tempdir(CLEANUP => 1);
    my $src     = _file_with(catfile($tmp, 'source.txt'), "test content\n");
    my $new_dir = catfile($tmp, 'new_dir');

    my $ok = eval { cp_paths($src, catfile($new_dir, 'new_file.txt')); 1 };
    ok(!$ok,         'a destination whose parent is missing is refused');
    ok(!-e $new_dir, 'and the missing parent is not created');
};

subtest 'cp_paths refuses a destination with a trailing separator that is not there' => sub {
    my $tmp   = tempdir(CLEANUP => 1);
    my $src   = _file_with(catfile($tmp, 'source.txt'), "test content\n");
    my $nodir = catfile($tmp, 'nodir');

    my $ok = eval { cp_paths($src, "$nodir/"); 1 };
    ok(!$ok,       'a trailing separator promises a directory that is not there');
    ok(!-e $nodir, 'and nothing is created at the destination');
};

subtest 'cp_paths refuses a destination written with redundant separators' => sub {
    my $tmp   = tempdir(CLEANUP => 1);
    my $src   = _file_with(catfile($tmp, 'source.txt'), "test content\n");
    my $nodir = catfile($tmp, 'nodir');

    my $ok = eval { cp_paths($src, "$tmp//nodir//"); 1 };
    ok(!$ok, 'redundant separators do not hide a missing directory');
};

subtest 'cp_paths refuses an unusable destination below a missing source' => sub {
    my $tmp   = tempdir(CLEANUP => 1);
    my $nodir = catfile($tmp, 'nodir');

    my $ok = eval { cp_paths(catfile($tmp, 'missing'), "$nodir/"); 1 };
    ok(!$ok, 'an unusable destination is refused');
};

subtest 'cp_paths refuses a wrong number of arguments' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = _file_with(catfile($tmp, 'source.txt'), "test content\n");
    my $dst = catfile($tmp, 'copy.txt');

    # [ label, flattened argument list ]
    my @cases = (
        [ 'a third argument', [ $src, $dst, 'extra' ] ],
        [ 'one argument',     [$src] ],
        [ 'no argument',      [] ],
    );
    foreach my $case (@cases) {
        my ($label, $args) = @{$case};
        my $ok = eval { cp_paths(@{$args}); 1 };
        ok(!$ok, "a call with $label is refused");
    }
    ok(!-e $dst, 'and nothing is created at the destination');
};

subtest 'cp_paths refuses a fifo' => sub {
    my $tmp  = tempdir(CLEANUP => 1);
    my $fifo = catfile($tmp, 'fifo');

SKIP: {
        skip 'mkfifo is not available', 1 unless (system("mkfifo '$fifo' 2>/dev/null") == 0);

        my $ok = eval { cp_paths($fifo, catfile($tmp, 'fifo_copy')); 1 };
        ok(!$ok, 'a fifo is refused instead of blocking forever');
    }
};

subtest 'cp_paths refuses a fifo inside the tree' => sub {
    my $tmp  = tempdir(CLEANUP => 1);
    my $tree = catfile($tmp, 'fifo_tree');
    _file_with(catfile($tree, 'a.txt'), "A");
    my $dst = catfile($tmp, 'fifo_tree_copy');

SKIP: {
        skip 'mkfifo is not available', 2 unless (system("mkfifo '$tree/pipe' 2>/dev/null") == 0);

        my $ok = eval { cp_paths($tree, $dst); 1 };
        ok(!$ok,     'a fifo inside the tree is refused');
        ok(!-e $dst, 'and nothing is written before the refusal');
    }
};

subtest 'cp_paths refuses an unreadable source directory' => sub {
    my $tmp = tempdir(CLEANUP => 1);

SKIP: {
        skip 'permissions are not enforced for root', 2 if ($> == 0);

        my $tree = _dir_with(catfile($tmp, 'locked_tree'), 'sub/file.txt');
        chmod 0000, catfile($tree, 'sub');

        my $dst = catfile($tmp, 'locked_copy');

        my $ok = eval { cp_paths($tree, $dst); 1 };
        chmod 0755, catfile($tree, 'sub');

        ok(!$ok,     'an unreadable source directory is refused');
        ok(!-e $dst, 'and nothing is written');
    }
};

subtest 'cp_paths checks the destination before reading the source tree' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $src = _dir_with(catfile($tmp, 'source'), 'file.txt');

    my $original_read_dir = \&Paimon::Utils::PATH::read_dir;
    my $read_dir_calls    = 0;

    # Failure text is intentionally not asserted. Counting directory reads makes
    # a source-tree walk observable without depending on an error message.
    no warnings 'redefine';
    local *Paimon::Utils::PATH::read_dir = sub {
        $read_dir_calls++;
        return $original_read_dir->(@_);
    };

    my $missing_dst = catfile($tmp, 'missing_dst');
    my $ok          = eval { cp_paths($src, "$missing_dst/"); 1 };
    ok(!$ok, 'an invalid destination is refused');
    is($read_dir_calls, 0, 'the source directory is not read before destination validation');

    my $valid_dst = catfile($tmp, 'valid_copy');
    $ok = eval { cp_paths($src, $valid_dst); 1 };
    ok($ok,                 'the instrumented source can still be copied') or diag $@;
    ok($read_dir_calls > 0, 'the control copy observes a source directory read');
};

# The mode of a copy is the mode cp -r leaves behind: a new entry takes the
# source mode cut to 0777 plus the sticky bit, minus the umask, while an entry
# that already existed keeps its own mode. The umask is read at run time, so the
# expectations follow whatever the test runner uses. Every scenario builds its
# own tree, so no scenario can observe what another one left behind.

subtest 'cp_paths modes a new file after cp -r' => sub {
    my $tmp  = tempdir(CLEANUP => 1);
    my $mask = umask;
    my $n    = 0;

    # [ label, source mode, expected mode of the copy ]
    my @new_files = (
        [ '0640',         0640,  0640 ],
        [ '0755',         0755,  0755 ],
        [ 'setuid 04755', 04755, 0755 ],
        [ 'setgid 02644', 02644, 0644 ],
    );
    foreach my $case (@new_files) {
        my ($label, $mode, $want) = @$case;

        my $src = _file_with(catfile($tmp, 'file_src_' . ++$n), "x", $mode);
        my $dst = catfile($tmp, "file_dst_$n");
        cp_paths($src, $dst);

        is(
            _mode($dst), sprintf('%04o', $want & ~$mask),
            "a new file from a $label source gets that mode minus the umask"
        );
    }
};

subtest 'cp_paths modes a new directory after cp -r' => sub {
    my $tmp  = tempdir(CLEANUP => 1);
    my $mask = umask;
    my $n    = 0;

    # [ label, source mode, expected mode of the copy ]
    my @new_dirs = (
        [ '0750',         0750,  0750 ],
        [ '0555',         0555,  0555 ],
        [ 'setgid 02755', 02755, 0755 ],
        [ 'sticky 01777', 01777, 01777 ],
    );
    foreach my $case (@new_dirs) {
        my ($label, $mode, $want) = @$case;

        my $src = catfile($tmp, 'dir_src_' . ++$n);
        _file_with(catfile($src, 'child.txt'), "x", 0644);
        chmod $mode, $src;

        my $dst = catfile($tmp, "dir_dst_$n");
        cp_paths($src, $dst);

        is(
            _mode($dst), sprintf('%04o', $want & ~$mask),
            "a directory from a $label source gets that mode minus the umask"
        );
        is(
            _content(catfile($dst, 'child.txt')), 'x',
            "the contents of the $label source are copied in spite of its mode"
        );
        is(
            _mode(catfile($dst, 'child.txt')), sprintf('%04o', 0644 & ~$mask),
            "a new child of the $label source gets the mode of a new file"
        );
    }
};

# An entry that already existed keeps the mode it had - except a target that
# cannot be opened for writing: that one is replaced, exactly as cp -f replaces
# it, and so takes the mode of a new entry.
subtest 'cp_paths keeps the mode of a reused target' => sub {
    my $tmp  = tempdir(CLEANUP => 1);
    my $mask = umask;
    my $n    = 0;

    # [ label, mode of the target, mode of the source, expected mode, message ]
    my @reused = (
        [
            'a writable existing file', 0600, 0644, '0600',
            'is written through in place and keeps its own mode'
        ],
        [
            'a read-only existing file', 0444, 0600, sprintf('%04o', 0600 & ~$mask),
            'cannot be opened, so it is replaced like cp -f and takes the mode of a new entry'
        ],
    );
    foreach my $case (@reused) {
        my ($label, $target_mode, $src_mode, $want, $message) = @$case;

        my $target = _file_with(catfile($tmp, 'reuse_' . ++$n . '.txt'), 'OLD', $target_mode);
        cp_paths(_file_with(catfile($tmp, "reuse_src_$n.txt"), 'NEW', $src_mode), $target);

        is(_content($target), 'NEW', "$label holds the new bytes");
        is(_mode($target),    $want, "$label $message");
    }
};

subtest 'cp_paths modes the levels of a merged tree after cp -r' => sub {
    my $tmp  = tempdir(CLEANUP => 1);
    my $mask = umask;

    # Merging into an existing tree: every level that is already there keeps its
    # mode, and only what is created takes the mode of a new entry.
    my $src_parent = catfile($tmp,        'from');
    my $dst_parent = catfile($tmp,        'to');
    my $tree_src   = catfile($src_parent, 'tree');
    _file_with(catfile($tree_src, 'top.txt'),       "SRC", 0644);
    _file_with(catfile($tree_src, qw(sub in.txt)),  "SRC", 0640);
    _file_with(catfile($tree_src, qw(sub new.txt)), "SRC", 0640);
    chmod 0755, $tree_src;
    chmod 0750, catfile($tree_src, 'sub');

    my $tree_dst = catfile($dst_parent, 'tree');
    _file_with(catfile($tree_dst, 'top.txt'),      "OLD", 0600);
    _file_with(catfile($tree_dst, qw(sub in.txt)), "OLD", 0644);
    chmod 0700, $tree_dst;
    chmod 0755, catfile($tree_dst, 'sub');

    ok(cp_paths($tree_src, $dst_parent), 'a merge into an existing tree is copied');

    # [ path below the destination, expected mode, expected content, what it is ]
    my @merged = (
        [ '.',           '0700', undef, 'an existing destination directory' ],
        [ 'sub',         '0755', undef, 'an existing directory inside it' ],
        [ 'top.txt',     '0600', 'SRC', 'an existing file' ],
        [ 'sub/in.txt',  '0644', undef, 'a nested existing file' ],
        [ 'sub/new.txt', sprintf('%04o', 0640 & ~$mask), undef, 'a nested new file' ],
    );
    foreach my $case (@merged) {
        my ($path, $want, $content, $what) = @$case;

        is(_mode(catfile($tree_dst, $path)),    $want, "$what gets the mode cp -r leaves behind");
        is(_content(catfile($tree_dst, $path)), $content, "$what is overwritten")
            if (defined $content);
    }
};

# A destination that is a symbolic link is written through: the link stays a
# link, the file behind it is overwritten, and its mode is left alone.
subtest 'cp_paths writes through a symbolic link without changing its mode' => sub {
    my $tmp  = tempdir(CLEANUP => 1);
    my $mask = umask;

SKIP: {
        my $target = _file_with(catfile($tmp, 'link_target.txt'), "OLD", 0640);
        my $link   = catfile($tmp, 'link.txt');
        skip 'symlink is not available', 7 unless (symlink($target, $link));

        my $src = _file_with(catfile($tmp, 'link_src.txt'), "NEW", 0600);

        ok(cp_paths($src, $link), 'a file copied through a link succeeds');
        ok(-l $link,              'the link is still a link, not a 0777 file in its place');
        is(_content($target), 'NEW',  'the file behind the link is overwritten');
        is(_mode($target),    '0640', 'and keeps its own mode');

        unlink $link;
        symlink(catfile($tmp, 'nowhere'), $link) or die "symlink: $!";
        cp_paths($src, $link);

        ok(-l $link, 'a dangling link stays in place');
        is(_content(catfile($tmp, 'nowhere')), 'NEW', 'and its target is created');
        is(
            _mode(catfile($tmp, 'nowhere')), sprintf('%04o', 0600 & ~$mask),
            'the created target gets the mode of a new entry'
        );
    }
};

subtest 'cp_paths copies into a directory given as a link' => sub {
    my $tmp = tempdir(CLEANUP => 1);
    my $dir = _make_dirs(catfile($tmp, 'real_dir'));

SKIP: {
        skip 'symlink is not available', 1
            unless (symlink($dir, catfile($tmp, 'link_to_dir')));

        my $src = _file_with(catfile($tmp, 'into_link_src.txt'), "IN", 0600);
        cp_paths($src, catfile($tmp, 'link_to_dir'));
        ok(
            -e catfile($dir, 'into_link_src.txt'),
            'a link to a directory takes the copy inside it'
        );
    }
};

subtest 'cp_paths reads the umask in force at the time of the call' => sub {
    my $tmp = tempdir(CLEANUP => 1);

    my $src   = _file_with(catfile($tmp, 'umask_src.txt'), "x", 0666);
    my $saved = umask 0027;
    my $ok    = eval { cp_paths($src, catfile($tmp, 'umask_dst.txt')); 1 };
    my $error = $@;
    umask $saved;

    ok($ok, 'a copy under another umask still succeeds') or diag $error;
    is(
        _mode(catfile($tmp, 'umask_dst.txt')), '0640',
        'the umask in force at the time of the call applies'
    );
};

done_testing();
