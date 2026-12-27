use strict;
use warnings;
use Test::More;
use lib "lib";
use Term::ANSIColor qw(:constants);
use Paimon::Utils::DEBUG;

# Helpers ############################
sub dies_like {
    my ($code, $expected, $desc) = @_;

    eval { $code->() };
    like($@, $expected, $desc);
}

sub capture {
    my ($code) = @_;

    my $output = '';
    open(my $fh, '>', \$output) or die "Cannot capture STDOUT: $!\n";
    my $old_fh = select($fh);

    eval { $code->() };
    my $error = $@;

    select($old_fh);
    close($fh);

    die $error if ($error);

    return $output;
}

# Collects what a caller of warning() sees on STDERR.
sub grab_warning {
    my ($code) = @_;

    my @captured;
    {
        local $SIG{__WARN__} = sub { push @captured, @_ };
        $code->();
    }

    return join '', @captured;
}

# Formats the current local date the way ftime() does, without the time part.
sub local_date {
    my ($sec, $min, $hour, $day, $mon, $year) = localtime();

    return sprintf('%d-%02d-%02d', $year + 1900, $mon + 1, $day);
}

# Builds an excu_shell() executor that records the command it is asked to run
# and returns the status held in $$status_ref, so no real process is started.
sub stub_executor {
    my ($status_ref, $seen_ref) = @_;

    return sub {
        push @{$seen_ref}, shift;
        return ${$status_ref};
    };
}

# ftime ##############################
subtest 'ftime - dash separator' => sub {
    my @cases = (
        [ {},             'ftime() uses the dash separator by default' ],
        [ { space => 0 }, 'ftime(space => 0) keeps the dash separator' ],
    );

    foreach my $case (@cases) {
        my ($opts, $desc) = @{$case};
        like(ftime(%{$opts}), qr/\A\d{4}-\d{2}-\d{2}-\d{2}-\d{2}-\d{2}\z/, $desc);
    }
};

subtest 'ftime - space separator' => sub {
    like(
        ftime(space => 1),
        qr/\A\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\z/,
        'ftime(space => 1) separates date and time with a space'
    );
};

subtest 'ftime - current date' => sub {
    my $before = local_date();
    my $got    = ftime();
    my $after  = local_date();

    my $matches = ($got =~ /\A\Q$before\E-/) || ($got =~ /\A\Q$after\E-/);
    ok($matches, 'ftime() uses the current date');
};

# warning ############################
subtest 'warning - message' => sub {
    my $text = grab_warning(sub { warning('test warning') });

    like($text, qr/\AWARN: test warning/, 'prefixes the message with WARN:');
    like($text, qr/ at \S+ line \d+/,     'appends the caller location');
};

subtest 'warning - single line' => sub {
    my $text = grab_warning(sub { warning('test warning') });

    is(scalar(() = $text =~ /\n/g), 1, 'emits exactly one line');
    unlike($text, qr/\n\s+at /, 'keeps the location on the message line');
};

subtest 'warning - multiple arguments' => sub {
    my $text = grab_warning(sub { warning('first', 'second') });

    like($text, qr/\AWARN: first second/, 'joins multiple arguments with a space');
};

# stop ###############################
subtest 'stop - message' => sub {
    dies_like(
        sub { stop('test error') },
        qr/\AERROR: test error/,
        'prefixes the message with ERROR:'
    );
};

subtest 'stop - call site' => sub {
    eval { stop('test error') };
    my ($header) = split /\n/, "$@";

    like(
        $header,
        qr/\AERROR: test error at \Q@{[__FILE__]}\E line \d+\.\z/,
        'names the calling file and line'
    );
    unlike($header, qr/Paimon\/Utils\/DEBUG\.pm/, 'does not point into the module itself');
};

subtest 'stop - stack trace' => sub {
    eval { stop('test error') };
    my $error = $@;

    like($error, qr/\n\t\S/,                 'carries an indented stack trace');
    like($error, qr/called at \S+ line \d+/, 'lists the calling frames');
};

# abort ##############################
subtest 'abort - message' => sub {
    eval { abort('test error') };

    is(
        $@, "ERROR: test error\n",
        'prefixes the message with ERROR: and ends the line'
    );
};

subtest 'abort - multiple arguments' => sub {
    eval { abort('first', 'second') };

    is($@, "ERROR: first second\n", 'joins multiple arguments with a space');
};

subtest 'abort - catchable' => sub {
    eval { abort('handled') };

    like($@, qr/\AERROR: handled/, 'leaves the message in $@');
};

# message ############################
subtest 'message - format' => sub {
    local $Paimon::Utils::DEBUG::COLOR = 0;

    my @cases = (
        [ 'Info',    'test info',    'message outputs info message' ],
        [ 'Error',   'test error',   'message outputs error message' ],
        [ 'Warning', 'test warning', 'message outputs warning message' ],
    );

    foreach my $case (@cases) {
        my ($word, $text, $desc) = @{$case};
        my $output = capture(sub { message($word, $text) });

        like(
            $output,
            qr/\A\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\]\[\Q$word\E\] \Q$text\E\n\z/,
            $desc
        );
    }
};

subtest 'message - colour' => sub {
    local $Paimon::Utils::DEBUG::COLOR = 1;

    my @cases = (
        [ 'Error',   RED,    'Error is printed in red' ],
        [ 'Warning', YELLOW, 'Warning is printed in yellow' ],
        [ 'Info',    GREEN,  'any other label is printed in green' ],
    );

    foreach my $case (@cases) {
        my ($word, $color, $desc) = @{$case};
        my $output = capture(sub { message($word, 'probe') });

        ok(index($output, '[' . $color . $word . RESET . ']') >= 0, $desc);
    }
};

subtest 'message - colour auto-detection' => sub {
    my $output  = capture(sub { message('Error', 'probe') });
    my $colored = ($output =~ /\e\[/) ? 1 : 0;

    is($colored, (-t STDOUT ? 1 : 0), 'colours follow the terminal only');
};

subtest 'message - word default' => sub {
    local $Paimon::Utils::DEBUG::COLOR = 0;

    my @warnings;
    my $output;
    {
        local $SIG{__WARN__} = sub { push @warnings, @_ };
        $output = capture(sub { message(undef, 'test info') });
    }

    like(
        $output,
        qr/\A\[[^\]]+\]\[Info\] test info\n\z/,
        'an undefined word falls back to Info'
    );
    is(scalar @warnings, 0, 'reports no uninitialized value');
};

subtest 'message - multiple arguments' => sub {
    local $Paimon::Utils::DEBUG::COLOR = 0;

    my $output = capture(sub { message('Info', 'first', 'second') });

    like(
        $output,
        qr/\A\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\]\[Info\] first second\n\z/,
        'joins multiple messages with spaces'
    );
};

subtest 'message - defined empty or zero word' => sub {
    local $Paimon::Utils::DEBUG::COLOR = 0;

    my @cases = (
        [ '',  'an empty string is kept as the label' ],
        [ '0', 'the string 0 is kept as the label' ],
    );

    foreach my $case (@cases) {
        my ($word, $desc) = @{$case};
        my $output = capture(sub { message($word, 'probe') });

        like(
            $output,
            qr/\A\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\]\[\Q$word\E\] probe\n\z/,
            $desc
        );
    }
};

# excu_shell #########################
subtest 'excu_shell - printing' => sub {
    my $cmd    = 'make all';
    my $status = 0;
    my @seen;
    my $exec = stub_executor(\$status, \@seen);

    my @cases = (
        [ {}, "$cmd\n", 'prints the command by default' ],
        [ { print => 1 },             "$cmd\n", 'prints the command when print is true' ],
        [ { print => 0 },             '',       'stays quiet when print is false' ],
        [ { run   => 0 },             "$cmd\n", 'prints the command when run is false' ],
        [ { run   => 0, print => 0 }, "$cmd\n", 'run false forces printing' ],
    );

    foreach my $case (@cases) {
        my ($opts, $expected, $desc) = @{$case};
        my $output = capture(sub { excu_shell($cmd, %{$opts}, system => $exec) });
        is($output, $expected, $desc);
    }
};

subtest 'excu_shell - running' => sub {
    my $cmd    = 'make all';
    my $status = 0;
    my @seen;
    my $exec = stub_executor(\$status, \@seen);

    my @cases = (
        [ {}, 1, 'runs the command by default' ],
        [ { run => 1 }, 1, 'runs the command when run is true' ],
        [ { run => 0 }, 0, 'does not run the command when run is false' ],
    );

    foreach my $case (@cases) {
        my ($opts, $times, $desc) = @{$case};
        @seen = ();
        capture(sub { excu_shell($cmd, %{$opts}, system => $exec) });
        is(scalar @seen, $times, $desc);
    }

    @seen = ();
    capture(sub { excu_shell($cmd, system => $exec) });
    is_deeply(\@seen, [$cmd], 'the executor receives the command, once');
};

subtest 'excu_shell - success' => sub {
    my $cmd = 'make all';

    my @cases = (
        [ 0,   'a numeric zero status is a success' ],
        [ '0', 'a string zero status is a success too' ],
    );

    foreach my $case (@cases) {
        my ($status, $desc) = @{$case};
        my @seen;
        my $exec = stub_executor(\$status, \@seen);

        ok(eval { excu_shell($cmd, print => 0, system => $exec); 1 }, $desc);
    }

    my $status = 0;
    my @seen;
    my $exec   = stub_executor(\$status, \@seen);
    my $result = excu_shell($cmd, print => 0, system => $exec);

    is($result, undef, 'returns nothing when the command succeeds');
};

subtest 'excu_shell - failure' => sub {
    my $cmd = 'make all';

    my @cases = (
        [ 256,   'exit 1',                           'reports a non-zero exit status' ],
        [ 512,   'exit 2',                           'reports the decoded exit code' ],
        [ 32512, 'exit 127',                         'reports the exit code of a missing command' ],
        [ 9,     'killed by signal 9',               'reports a signalled process' ],
        [ 137,   'killed by signal 9 (core dumped)', 'reports a core dump' ],
        [ 139,   'killed by signal 11 (core dumped)', 'reports a segfault' ],
        [ -1,    'the command could not be started',  'reports a command that never started' ],
        [ undef, 'no exit status was returned by the executor', 'reports a missing status' ],
    );

    foreach my $case (@cases) {
        my ($status, $reason, $desc) = @{$case};
        my @seen;
        my $exec = stub_executor(\$status, \@seen);

        my $expected = qr/\AERROR: \Q<excu_shell>: command failed ($reason): $cmd\E/;
        dies_like(
            sub { excu_shell($cmd, print => 0, system => $exec) },
            $expected,
            $desc
        );
    }
};

subtest 'excu_shell - invalid status' => sub {
    my $cmd = 'make all';

    my @cases = (
        [ 'abc', 'rejects a non-numeric status' ],
        [ '0.0', 'rejects a fractional status' ],
        [ 127,   'rejects a signal number that cannot exist' ],
        [ 263,   'rejects a status with both signal and exit parts' ],
        [ -2,    'rejects a negative status other than -1' ],
    );

    foreach my $case (@cases) {
        my ($status, $desc) = @{$case};
        my @seen;
        my $exec = stub_executor(\$status, \@seen);

        my $reason   = "executor returned '$status', which is not a wait status";
        my $expected = qr/\AERROR: \Q<excu_shell>: command failed ($reason): $cmd\E/;
        dies_like(
            sub { excu_shell($cmd, print => 0, system => $exec) },
            $expected,
            $desc
        );
    }
};

subtest 'excu_shell - default executor' => sub {
    my $perl     = qq{"$^X"};
    my $ok_cmd   = qq{$perl -e "exit 0"};
    my $fail_cmd = qq{$perl -e "exit 3"};

    is(excu_shell($ok_cmd, print => 0), undef, 'accepts a zero exit status');
    dies_like(
        sub { excu_shell($fail_cmd, print => 0) },
        qr/\(exit 3\): /,
        'reports a non-zero exit status'
    );
};

done_testing();
