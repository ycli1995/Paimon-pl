use strict;
use warnings;
use Test::More;
use lib "lib";
use Paimon::Utils::ReadWrite;
use File::Temp qw(tempdir);

# Helpers ############################
sub slurp {
    my ($file, $encoding) = @_;

    my $layer = defined $encoding ? ":encoding($encoding)" : ':raw';
    open my $fh, "<$layer", $file or die "open $file: $!";
    local $/;
    my $content = <$fh>;
    close $fh;

    return $content // '';
}

sub write_text {
    my ($file, $content) = @_;

    open my $fh, '>', $file or die "create $file: $!";
    print $fh $content;
    close $fh;

    return $file;
}

# read_lines ########################
subtest 'read_lines - round trip' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/test_lines.txt";

    my $lines = [ 'line1', 'line2', 'line3' ];
    write_lines($tmp_file, $lines);

    ok(-e $tmp_file, 'write_lines creates the file');
    is_deeply(
        read_lines($tmp_file), $lines,
        'read_lines returns the lines written by write_lines'
    );
};

subtest 'read_lines - empty file' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/empty.txt";

    write_lines($tmp_file, []);

    is_deeply(
        read_lines($tmp_file), [],
        'read_lines returns an empty array for an empty file'
    );
};

subtest 'read_lines - last line without newline' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = write_text("$tmp_dir/no_eol.txt", "line1\nline2");

    is_deeply(
        read_lines($tmp_file), [ 'line1', 'line2' ],
        'read_lines keeps the last line when it has no trailing newline'
    );
};

subtest 'read_lines - CRLF line endings' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = write_text("$tmp_dir/crlf.txt", "line1\r\nline2\r\n");

    is_deeply(
        read_lines($tmp_file), [ 'line1', 'line2' ],
        'read_lines drops the carriage return under the default trim'
    );
};

subtest 'read_lines - blank lines' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/blank.txt";

    my $lines_with_blanks = [ 'line1', '', 'line2', ' ', 'line3' ];
    write_lines($tmp_file, $lines_with_blanks);

    is_deeply(
        read_lines($tmp_file), [ 'line1', 'line2', 'line3' ],
        'blank and whitespace-only lines are skipped by default'
    );
    is_deeply(
        read_lines($tmp_file, filter_blank => 0), [ 'line1', '', 'line2', '', 'line3' ],
        'filter_blank => 0 keeps blank lines, which the default trim empties'
    );
    is_deeply(
        read_lines($tmp_file, filter_blank => 0, trim => 0), $lines_with_blanks,
        'filter_blank => 0 and trim => 0 keep both kinds of blank line as written'
    );
    is_deeply(
        read_lines($tmp_file, trim => 0), [ 'line1', 'line2', 'line3' ],
        'a whitespace-only line is still skipped with trim => 0'
    );
};

subtest 'read_lines - filter' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/filter.txt";

    write_lines($tmp_file, [ 'keep 1', '# comment', '', 'keep 2' ]);

    is_deeply(
        read_lines($tmp_file, filter => ['^#']),
        [ 'keep 1', 'keep 2' ],
        'lines matched by filter are dropped along with the blank lines'
    );
    is_deeply(
        read_lines($tmp_file, filter => ['^#'], filter_blank => 0),
        [ 'keep 1', '', 'keep 2' ],
        'filter_blank => 0 still keeps the blank line'
    );
};

subtest 'read_lines - trim' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/trim.txt";

    my $lines_with_spaces = [ '  line1  ', ' line2 ' ];
    write_lines($tmp_file, $lines_with_spaces);

    is_deeply(
        read_lines($tmp_file), [ 'line1', 'line2' ],
        'leading and trailing whitespace is stripped by default'
    );
    is_deeply(
        read_lines($tmp_file, trim => 0), $lines_with_spaces,
        'trim => 0 preserves the whitespace'
    );
};

subtest 'read_lines - invalid arguments' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/test_lines.txt";
    write_lines($tmp_file, ['line1']);

    ok(
        !eval { read_lines($tmp_dir); 1 },
        'read_lines dies for a directory'
    );
    ok(
        !eval { read_lines($tmp_file, trim_blanks => 1); 1 },
        'read_lines dies for an unknown option'
    );
    ok(
        !eval { read_lines("$tmp_dir/missing.txt"); 1 },
        'read_lines dies for a missing file'
    );
};

# write_lines ######################
subtest 'write_lines - one line per element' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/one_per_line.txt";

    write_lines($tmp_file, [ 'line1', 'line2', 'line3' ]);

    is(
        slurp($tmp_file), "line1\nline2\nline3\n",
        'each element becomes one newline-terminated line'
    );
};

subtest 'write_lines - empty list' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/empty_list.txt";

    write_lines($tmp_file, []);

    ok(-e $tmp_file, 'write_lines creates the file for an empty list');
    is(
        slurp($tmp_file), '',
        'write_lines writes nothing for an empty list'
    );
};

subtest 'write_lines - empty element' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/empty_element.txt";

    write_lines($tmp_file, ['']);

    is(
        slurp($tmp_file), "\n",
        'an empty string element becomes one blank line'
    );
};

subtest 'write_lines - overwrites existing content' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/overwrite.txt";

    write_lines($tmp_file, [ 'old1', 'old2' ]);
    write_lines($tmp_file, ['new']);

    is(
        slurp($tmp_file), "new\n",
        'write_lines truncates the file before writing'
    );
};

subtest 'write_lines - invalid arguments' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/test_lines.txt";

    ok(
        !eval { write_lines($tmp_file, 'line1'); 1 },
        'write_lines dies for a non-array line list'
    );
    ok(
        !eval { write_lines('', ['line1']); 1 },
        'write_lines dies for an empty file name'
    );
};

subtest 'write_lines - unwritable target' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/no_such_dir/test_lines.txt";

    ok(
        !eval { write_lines($tmp_file, ['line1']); 1 },
        'write_lines dies when the target directory does not exist'
    );
};

# read_yaml ########################
subtest 'read_yaml - round trip' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/round_trip.yaml";

    my $data = {
        name   => 'test',
        value  => 42,
        list   => [ 'a', 'b', 'c' ],
        nested => { x => 1, y => 2 },
    };
    write_yaml($tmp_file, $data);

    is_deeply(
        read_yaml($tmp_file), $data,
        'read_yaml returns the structure written by write_yaml'
    );
};

subtest 'read_yaml - nested document' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/document.yaml";

    my $content = <<'YAML';
name: alice
numbers:
  - 1
  - 2
items:
  first:
    id: 1
    tags:
      - x
      - y
  second:
    id: 2
YAML
    open my $fh, '>', $tmp_file or die "create $tmp_file: $!";
    print $fh $content;
    close $fh;

    my $expected = {
        name    => 'alice',
        numbers => [ 1, 2 ],
        items   => {
            first  => { id => 1, tags => [ 'x', 'y' ] },
            second => { id => 2 },
        },
    };

    my $data = read_yaml($tmp_file);
    is_deeply(
        $data, $expected,
        'read_yaml parses a nested document'
    );

    my @keys = keys %{$data};
    is_deeply(
        \@keys, [ 'name', 'numbers', 'items' ],
        'read_yaml preserves the key order of the document'
    );

    my @nested_keys = keys %{ $data->{items} };
    is_deeply(
        \@nested_keys, [ 'first', 'second' ],
        'read_yaml preserves the key order of the nested document'
    );
};

subtest 'read_yaml - top-level array document' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/array.yaml";

    my $arr = [ 1, 2, 3 ];
    write_yaml($tmp_file, $arr);

    is_deeply(
        read_yaml($tmp_file), $arr,
        'read_yaml returns a top-level array document'
    );
};

subtest 'read_yaml - empty and comment-only files' => sub {
    my $tmp_dir   = tempdir(CLEANUP => 1);
    my $empty     = "$tmp_dir/empty.yaml";
    my $commented = "$tmp_dir/commented.yaml";

    my $fh;

    open $fh, '>', $empty or die "create $empty: $!";
    close $fh;

    open $fh, '>', $commented or die "create $commented: $!";
    print $fh "# only a comment\n";
    close $fh;

    is(read_yaml($empty),     undef, 'read_yaml returns undef for an empty file');
    is(read_yaml($commented), undef, 'read_yaml returns undef for a comment-only file');
};

subtest 'read_yaml - invalid arguments' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/broken.yaml";

    open my $fh, '>', $tmp_file or die "create $tmp_file: $!";
    print $fh "key: [1, 2\n";
    close $fh;

    ok(
        !eval { read_yaml($tmp_dir); 1 },
        'read_yaml dies for a directory'
    );
    ok(
        !eval { read_yaml("$tmp_dir/missing.yaml"); 1 },
        'read_yaml dies for a missing file'
    );
    ok(
        !eval { read_yaml(''); 1 },
        'read_yaml dies for an empty file name'
    );
    ok(
        !eval { read_yaml($tmp_file); 1 },
        'read_yaml dies for malformed YAML'
    );
};

# write_yaml #######################
subtest 'write_yaml - expected text' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);

    my $hash_file = "$tmp_dir/hash.yaml";
    is(
        write_yaml($hash_file, { key => 'value' }), 1,
        'write_yaml returns 1'
    );
    is(
        slurp($hash_file), "---\nkey: value\n",
        'write_yaml writes a one-key mapping'
    );

    my $list_file = "$tmp_dir/list.yaml";
    write_yaml($list_file, [ 1, 2, 3 ]);
    is(
        slurp($list_file), "---\n- 1\n- 2\n- 3\n",
        'write_yaml writes a top-level sequence'
    );
};

subtest 'write_yaml - empty structures' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);

    my $hash_file = "$tmp_dir/empty_hash.yaml";
    write_yaml($hash_file, {});
    is_deeply(
        read_yaml($hash_file), {},
        'an empty mapping survives a round trip'
    );

    my $list_file = "$tmp_dir/empty_list.yaml";
    write_yaml($list_file, []);
    is_deeply(
        read_yaml($list_file), [],
        'an empty sequence survives a round trip'
    );
};

subtest 'write_yaml - non-ASCII content' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/utf8.yaml";

    my $text = "\x{4e2d}\x{6587}";
    my $data = { name => $text };
    write_yaml($tmp_file, $data);

    is(
        slurp($tmp_file, 'UTF-8'), "---\nname: $text\n",
        'write_yaml encodes non-ASCII values as UTF-8'
    );
    is_deeply(
        read_yaml($tmp_file), $data,
        'non-ASCII values survive a round trip'
    );
};

subtest 'write_yaml - overwrites existing content' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/overwrite.yaml";

    write_yaml($tmp_file, { old => 1, extra => 'a longer value' });
    write_yaml($tmp_file, { new => 2 });

    is(
        slurp($tmp_file), "---\nnew: 2\n",
        'write_yaml truncates the file before writing'
    );
};

subtest 'write_yaml - invalid target' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);

    ok(
        !eval { write_yaml($tmp_dir, { key => 'value' }); 1 },
        'write_yaml dies when the target is a directory'
    );
    ok(
        !eval { write_yaml("$tmp_dir/no_such_dir/out.yaml", { key => 'value' }); 1 },
        'write_yaml dies when the target directory does not exist'
    );
};

# read_table #######################
subtest 'read_table - default tab separated' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/table.tsv";

    my $arr = [ [ 'a', 'b', 'c' ], [ '1', '2', '3' ], [ '4', '5', '6' ] ];
    write_lines($tmp_file, [ map { join("\t", @{$_}) } @{$arr} ]);

    is_deeply(
        read_table($tmp_file), $arr,
        'read_table returns one array reference per line, including the first'
    );
};

subtest 'read_table - header option' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/header.tsv";

    my $arr = [ [ 'a', 'b', 'c' ], [ '1', '2', '3' ], [ '4', '5', '6' ] ];
    write_lines($tmp_file, [ map { join("\t", @{$_}) } @{$arr} ]);

    is_deeply(
        read_table($tmp_file, header => 0), $arr,
        'header => 0 keeps the first line'
    );

    shift @{$arr};
    is_deeply(
        read_table($tmp_file, header => 1), $arr,
        'header => 1 skips the first line'
    );

};

subtest 'read_table - header only file' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/header_only.tsv";

    my $arr = [ [ 'a', 'b', 'c' ] ];
    write_lines($tmp_file, [ map { join("\t", @{$_}) } @{$arr} ]);

    is_deeply(
        read_table($tmp_file, header => 1), [],
        'header => 1 leaves no data row'
    );
    is_deeply(
        read_table($tmp_file), $arr,
        'the first line is a data row by default'
    );
};

subtest 'read_table - custom separator' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);

    my $arr     = [ [ 'a', 'b', 'c' ], [ '1', '2', '3' ] ];
    my %all_sep = ('comma' => ',', 'dot' => '.');
    foreach (keys %all_sep) {
        my $sep      = $all_sep{$_};
        my $tmp_file = "$tmp_dir/$_.txt";
        write_lines($tmp_file, [ map { join($sep, @{$_}) } @{$arr} ]);

        is_deeply(
            read_table($tmp_file, sep => $sep), $arr,
            qq'sep => $sep, splits on a $sep'
        );
    }
};

subtest 'read_table - trailing empty field' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/trailing.tsv";

    my $arr = [ [ 'a', 'b', '' ], [ '1', '2', '' ] ];
    write_lines($tmp_file, [ map { join("\t", @{$_}) } @{$arr} ]);

    is_deeply(
        read_table($tmp_file), $arr,
        'an empty field at the end of a line is kept'
    );
};

subtest 'read_table - CRLF line endings' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);

    my $arr      = [ [ 'a', 'b' ], [ '1', '2' ] ];
    my $tmp_file = write_text(
        "$tmp_dir/crlf.tsv",
        join("\r\n", map { join("\t", @{$_}) } @{$arr}) . "\r\n"
    );

    is_deeply(
        read_table($tmp_file), $arr,
        'the carriage return is not part of the last field'
    );
};

subtest 'read_table - empty file' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/empty.tsv";

    write_lines($tmp_file, []);

    is_deeply(read_table($tmp_file), [], 'read_table returns an empty table');
};

subtest 'read_table - column count mismatch' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);

    my $short = "$tmp_dir/short.tsv";
    my $long  = "$tmp_dir/long.tsv";

    my $arr1 = [ [ 'a', 'b', 'c' ], [ '1', '2' ] ];
    my $arr2 = [ [ 'a', 'b' ], [ '1', '2', '3' ] ];
    write_lines($short, [ map { join("\t", @{$_}) } @{$arr1} ]);
    write_lines($long,  [ map { join("\t", @{$_}) } @{$arr2} ]);

    ok(!eval { read_table($short); 1 }, 'read_table dies when a line has fewer columns');
    ok(!eval { read_table($long);  1 }, 'read_table dies when a line has more columns');
    ok(
        !eval { read_table($short, header => 1); 1 },
        'read_table uses the header line as the column count when header => 1'
    );
};

subtest 'read_table - invalid arguments' => sub {
    my $tmp_dir = tempdir(CLEANUP => 1);
    my $ok_file = "$tmp_dir/ok.tsv";
    write_lines($ok_file, ['a']);

    ok(
        !eval { read_table($tmp_dir); 1 },
        'read_table dies for a directory'
    );
    ok(
        !eval { read_table("$tmp_dir/missing.tsv"); 1 },
        'read_table dies for a missing file'
    );
    ok(
        !eval { read_table($ok_file, sepp => ','); 1 },
        'read_table dies for an unknown option'
    );
};

# filter_lines ######################
subtest 'filter_lines - removes matching lines' => sub {
    my $lines    = [ 'keep 1', '# comment', 'keep 2', 'set -e' ];
    my $patterns = [ '^#',     '^set -e$' ];

    my @input = @{$lines};

    is_deeply(
        filter_lines(\@input, $patterns),
        [ 'keep 1', 'keep 2' ],
        'a line matching any pattern is dropped'
    );
    is_deeply(
        \@input, $lines,
        'the input array is left intact'
    );
};

subtest 'filter_lines - no matching pattern' => sub {
    is_deeply(
        filter_lines([ 'a', 'b' ], ['^#']),
        [ 'a', 'b' ],
        'every line is kept when no pattern matches'
    );
};

subtest 'filter_lines - empty patterns' => sub {
    is_deeply(
        filter_lines([ 'a', 'b' ], []),
        [ 'a', 'b' ],
        'an empty pattern list keeps every line'
    );
};

subtest 'filter_lines - empty lines' => sub {
    is_deeply(
        filter_lines([], ['^#']),
        [],
        'an empty line list gives an empty array reference'
    );
};

subtest 'filter_lines - repeated matching lines' => sub {
    is_deeply(
        filter_lines([ 'x', 'y', 'x' ], ['^y$']),
        [ 'x', 'x' ],
        'every occurrence of a matching line is dropped'
    );
};

subtest 'filter_lines - invalid arguments' => sub {
    my @cases = (
        [ '$lines must be an array reference',    [ 'a',     ['^#'] ] ],
        [ '$patterns must be an array reference', [ [],      '^#' ] ],
        [ 'a line element must be a scalar',      [ [ [] ],  ['^#'] ] ],
        [ 'a line element must be defined',       [ [undef], ['^#'] ] ],
        [ 'a pattern element must be a scalar',   [ [],      [ [] ] ] ],
    );

    foreach my $case (@cases) {
        my ($message, $args) = @{$case};

        ok(!eval { filter_lines(@{$args}); 1 }, $message);
    }
};

# read_shell #######################
subtest 'read_shell - filters matching lines' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/script.sh";

    my $lines = [ '#!/bin/bash', 'set -e', 'echo "hello world"', '# comment', 'ls -la' ];
    write_lines($tmp_file, $lines);

    is_deeply(
        read_shell($tmp_file, [ '^#', '^set -e$' ]),
        [ 'echo "hello world"', 'ls -la' ],
        'read_shell keeps only the lines not matched by $filters'
    );
};

subtest 'read_shell - invalid arguments' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/script.sh";
    write_lines($tmp_file, ['echo "hello"']);

    ok(
        !eval { read_shell($tmp_file, '^#'); 1 },
        'read_shell dies when $filters is not an array reference'
    );
    ok(
        !eval { read_shell($tmp_file); 1 },
        'read_shell dies when $filters is missing'
    );
};

# write_shell ######################
subtest 'write_shell - shebang, set -euo pipefail and commands' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/script.sh";

    my $cmds = [ 'echo "task 1"', 'mkdir -p output', 'echo "task 2"' ];
    write_shell($tmp_file, $cmds);

    is(
        slurp($tmp_file),
        "#!/bin/bash\nset -euo pipefail\necho \"task 1\"\nmkdir -p output\necho \"task 2\"\n",
        'the shebang and set -euo pipefail come first, then one line per command'
    );
};

subtest 'write_shell - skips empty and undefined commands' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/skip.sh";

    write_shell($tmp_file, [ 'echo "a"', '', undef, '0', 'echo "b"' ]);

    is(
        slurp($tmp_file),
        "#!/bin/bash\nset -euo pipefail\necho \"a\"\n0\necho \"b\"\n",
        'empty strings and undef are skipped, while "0" is written'
    );
};

subtest 'write_shell - empty command list' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/empty.sh";

    write_shell($tmp_file, []);

    is(
        slurp($tmp_file),
        "#!/bin/bash\nset -euo pipefail\n",
        'an empty command list writes only the two header lines'
    );
};

subtest 'write_shell - invalid arguments' => sub {
    my $tmp_dir  = tempdir(CLEANUP => 1);
    my $tmp_file = "$tmp_dir/script.sh";

    ok(
        !eval { write_shell('', ['echo 1']); 1 },
        '$file must be a non-empty string'
    );
    ok(
        !eval { write_shell($tmp_file, 'echo 1'); 1 },
        '$cmds must be an array reference'
    );
    ok(
        !eval { write_shell($tmp_file, [ [] ]); 1 },
        'a command element must be a scalar'
    );
};

done_testing();
