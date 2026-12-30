use strict;
use warnings;
use Test::More;
use lib "lib";
use Paimon::Catalog;

subtest 'dump_catalog with single level' => sub {
    my $root = Paimon::Catalog->new();
    $root->subtree('file1.txt', 'File One');
    $root->subtree('file2.txt', 'File Two');

    is(
        $root->dump_catalog(),
        <<'EXPECTED',
├── file1.txt    File One
└── file2.txt    File Two
EXPECTED
        'siblings use the branch and ending markers'
    );
};

subtest 'dump_catalog with nested levels' => sub {
    my $root = Paimon::Catalog->new();

    my $child1 = $root->subtree('child1', 'Child1');
    $child1->subtree('grandchild1.txt', 'Grandchild1');
    $child1->subtree('grandchild2.txt', 'Grandchild2');

    $root->subtree('child2.txt', 'Child2');

    is(
        $root->dump_catalog(),
        <<'EXPECTED',
├── child1    Child1
│   ├── grandchild1.txt    Grandchild1
│   └── grandchild2.txt    Grandchild2
└── child2.txt    Child2
EXPECTED
        'grandchildren are indented under their parent'
    );
};

subtest 'dump_catalog with empty catalog' => sub {
    my $root = Paimon::Catalog->new();

    is($root->dump_catalog(), '', 'empty catalog returns empty string');
};

subtest 'dump_catalog with single child' => sub {
    my $root = Paimon::Catalog->new();
    $root->subtree('only_child.txt', 'Only Child');

    is(
        $root->dump_catalog(),
        "└── only_child.txt    Only Child\n",
        'single child uses the ending marker'
    );
};

subtest 'complex tree structure' => sub {
    my $root = Paimon::Catalog->new();

    my $branch1 = $root->subtree('branch1', 'Branch 1');
    $branch1->subtree('leaf1.txt', 'Leaf 1');
    $branch1->subtree('leaf2.txt', 'Leaf 2');

    my $branch2   = $root->subtree('branch2', 'Branch 2');
    my $subbranch = $branch2->subtree('subbranch', 'Subbranch');
    $subbranch->subtree('deepleaf.txt', 'Deep Leaf');

    $root->subtree('branch3.txt', 'Branch 3');

    is(
        $root->dump_catalog(),
        <<'EXPECTED',
├── branch1    Branch 1
│   ├── leaf1.txt    Leaf 1
│   └── leaf2.txt    Leaf 2
├── branch2    Branch 2
│   └── subbranch    Subbranch
│       └── deepleaf.txt    Deep Leaf
└── branch3.txt    Branch 3
EXPECTED
        'every branch, leaf and deep leaf is rendered in order'
    );
};

subtest 'new builds an empty root' => sub {
    my $root = Paimon::Catalog->new();

    is($root->{parent}, undef, 'root has no parent');
    is($root->{file},   '',    'file defaults to an empty string');
    is($root->{name},   '',    'name defaults to an empty string');
    is_deeply($root->{subtrees}, [], 'root has no subtrees');
    is($root->dump_catalog(), '', 'an empty root dumps nothing');

    my $with_options = eval { Paimon::Catalog->new(file => 'x.txt') };
    ok(!defined $with_options, 'new rejects options');
};

subtest 'subtree creates and attaches a node' => sub {
    my $root  = Paimon::Catalog->new();
    my $child = $root->subtree('child.txt', 'Child');

    is($child->{parent},               $root,             'the node records its parent');
    is(scalar(@{ $root->{subtrees} }), 1,                 'the node is added to the parent');
    is($root->dump_catalog(), "└── child.txt    Child\n", 'the node is dumped under the root');
};

subtest 'subtree requires a non-empty file and name' => sub {
    my $root = Paimon::Catalog->new();

    my $no_name = eval { $root->subtree('file.txt') };
    ok(!defined $no_name, 'subtree without a name dies');

    my $no_file = eval { $root->subtree() };
    ok(!defined $no_file, 'subtree without a file dies');

    my $empty_name = eval { $root->subtree('file.txt', '') };
    ok(!defined $empty_name, 'subtree with an empty name dies');

    my $empty_file = eval { $root->subtree('', 'Name') };
    ok(!defined $empty_file, 'subtree with an empty file dies');

    is(scalar(@{ $root->{subtrees} }), 0, 'no subtree was added');
};

subtest 'dump_catalog is repeatable' => sub {
    my $root = Paimon::Catalog->new();

    my $first_child = $root->subtree('a', 'A');
    $first_child->subtree('a1.txt', 'A1');

    my $second_child = $root->subtree('b', 'B');
    $second_child->subtree('b1.txt', 'B1');

    my $first  = $root->dump_catalog();
    my $second = $root->dump_catalog();

    is($second, $first, 'a repeated dump returns the same text');
};

subtest 'dump_catalog indents every level' => sub {
    my $root = Paimon::Catalog->new();

    my $a   = $root->subtree('a', 'A');
    my $a1  = $a->subtree('a1', 'A1');
    my $a1x = $a1->subtree('a1x', 'A1X');
    $a1x->subtree('deep1.txt', 'D1');
    $a1x->subtree('deep2.txt', 'D2');

    my $b = $root->subtree('b', 'B');
    $b->subtree('b1.txt', 'B1');

    is(
        $root->dump_catalog(),
        <<'EXPECTED',
├── a    A
│   └── a1    A1
│       └── a1x    A1X
│           ├── deep1.txt    D1
│           └── deep2.txt    D2
└── b    B
    └── b1.txt    B1
EXPECTED
        'every level is indented'
    );
};

subtest 'dump_catalog handles a deep chain' => sub {
    my $root = Paimon::Catalog->new();
    my $node = $root;
    $node = $node->subtree("level$_", "Level $_") for (1 .. 150);

    my @warnings;
    local $SIG{__WARN__} = sub { push @warnings, @_ };

    my @lines = split /\n/, $root->dump_catalog();

    is(scalar(@warnings), 0,   'no deep recursion warning');
    is(scalar(@lines),    150, 'every level is dumped');
    is(
        $lines[149], ('    ' x 149) . '└── level150    Level 150',
        'the deepest line is fully indented'
    );
};

done_testing();
