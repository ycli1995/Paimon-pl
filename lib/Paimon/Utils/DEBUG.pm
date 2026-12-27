package Paimon::Utils::DEBUG;

use strict;
use warnings;

use Carp            qw(carp confess);
use Term::ANSIColor qw(:constants);

require Exporter;
our @ISA    = qw(Exporter);
our @EXPORT = qw(
    abort
    excu_shell
    ftime
    message
    stop
    warning
);

sub ftime {
    my (%opts) = @_;
    $opts{space} //= 0;

    my ($sec, $min, $hour, $day, $mon, $year, $wday, $yday, $isdst) = localtime();
    $year += 1900;
    $mon  += 1;

    my $pattern =
        $opts{space} ? "%d-%02d-%02d %02d:%02d:%02d" :
        "%d-%02d-%02d-%02d-%02d-%02d";

    my $ftime = sprintf($pattern, $year, $mon, $day, $hour, $min, $sec);
    return $ftime;
}

sub warning {
    carp "WARN: @_";
}

sub stop {

    # Skip this frame so the reported location is the caller, not the confess
    # call inside this module. Carp then lets the header carry the call site.
    local $Carp::CarpLevel = 1;

    confess "ERROR: @_";
}

sub abort {
    die "ERROR: @_\n";
}

# Whether message() writes ANSI color: undefined means "only on a terminal".
our $COLOR;

sub message {
    my $label    = shift // 'Info';
    my $color_on = defined $COLOR ? $COLOR : -t STDOUT;

    if ($color_on) {
        my $color =
            $label eq 'Error'   ? RED :
            $label eq 'Warning' ? YELLOW :
            GREEN;
        $label = $color . $label . RESET;
    }
    my $time = ftime(space => 1);

    print "[$time][$label] @_\n";
}

sub excu_shell {
    my ($cmd, %opts) = @_;

    my $print = $opts{print} // 1;
    my $run   = $opts{run}   // 1;
    $print = 1 unless ($run);

    print $cmd . "\n" if ($print);
    return unless $run;

    # Default executor: \&CORE::system cannot be called directly in Perl 5.22+,
    # use a wrapper subroutine (statement form calls system, returns $?,
    # consistent with system return value semantics).
    my $exec   = $opts{system} // sub { system(@_); return $?; };
    my $status = $exec->($cmd);

    # Only a defined numeric zero is a success. Testing truthiness would read an
    # executor that returns its captured output as a failure, and would also
    # reject the string '0', which is a perfectly valid success status.
    return if (defined $status && $status =~ /\A-?[0-9]+\z/ && $status == 0);

    my $reason = _shell_failure_reason($status);
    stop("<excu_shell>: command failed ($reason): $cmd");
}

# Translates a $?-style wait status into the short reason quoted by
# excu_shell() in its error message. A value that system() cannot produce is
# rejected instead of being decoded into a bogus signal or exit code.
sub _shell_failure_reason {
    my ($status) = @_;

    return 'no exit status was returned by the executor' unless (defined $status);

    my $is_int = ($status =~ /\A-?[0-9]+\z/);
    return 'the command could not be started' if ($is_int && $status == -1);

    my $signal  = $is_int ? ($status & 127) : 0;
    my $exit    = $is_int ? ($status >> 8)  : 0;
    my $is_wait = ($is_int && $status >= 0 && $signal <= 64 && !($signal && $exit));

    return "executor returned '$status', which is not a wait status" unless ($is_wait);

    return "killed by signal $signal" . ($status & 128 ? ' (core dumped)' : '') if ($signal);
    return "exit $exit";
}

1;
