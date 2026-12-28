package Paimon::Utils::PATH;

use strict;
use warnings;

use Cwd                   qw/abs_path/;
use File::Basename        qw/dirname/;
use File::Copy            qw/copy/;
use File::Spec::Functions qw(
    canonpath
    catdir
    catfile
    catpath
    rel2abs
    splitdir
    splitpath
);

use Paimon::Utils::DEBUG qw(stop);
use Paimon::Utils::Check qw(
    require_all_nonempty_scalars
    require_dir
    require_nonempty
    require_nonempty_scalar
    require_only_keys
    require_ref
);

require Exporter;
our @ISA    = qw(Exporter);
our @EXPORT = qw(
    cp_paths
    dir_has
    nonempty_dir
    nonempty_file
    read_dir
    real_path
    rm_paths
);

sub real_path {
    my ($path, %opts) = @_;

    require_nonempty_scalar($path, '$path');
    require_only_keys(\%opts, ['must_work'], 'opts');
    $opts{must_work} //= 0;

    # abs_path() answers "/tmp/x" lexically when only the last component is
    # missing but gives up on "/tmp/x/" - an XS detail, not a documented
    # difference. canonpath() drops the trailing separators so that both
    # spellings ask the same question, and it does that with the rules of the
    # current platform: "/", "///" and "C:\" keep their root, while on Unix a
    # trailing backslash is part of the file name and is left in place.
    my $name = canonpath($path);

    my $real = abs_path($name);

    if (!defined $real) {
        return undef unless ($opts{must_work});

        stop("real_path: cannot resolve '$path'");
    }

    # abs_path() also resolves a missing last component and the target of a
    # dangling link, so existence has to be checked separately.
    if (!-e $real) {
        return undef unless ($opts{must_work});

        stop("real_path: '$path' resolved to '$real', which does not exist.");
    }

    return $real;
}

sub rm_paths {
    my ($paths, %opts) = @_;

    $paths = [$paths] unless (ref $paths);
    require_ref($paths, "ARRAY", "\$paths");
    require_all_nonempty_scalars($paths, "\$paths");
    require_nonempty($paths, "\$paths");
    require_only_keys(\%opts, [qw(force recursive)], "opts");

    $opts{force}     //= 1;
    $opts{recursive} //= 1;

    my @errors;
    my $removed = 0;

    foreach my $given (@$paths) {

        # canonpath() applies the rules of the platform: trailing separators,
        # repeated separators and a leading './' go, a root keeps its shape, and
        # on Unix a backslash stays part of the name because it is no separator
        # there.
        my $path = canonpath($given);

        my $error = _rm_guard($given, $opts{recursive});
        if (defined $error) {
            push @errors, $error;
            next;
        }

        my @stat = lstat($path);
        unless (@stat) {
            next if ($opts{force});
            push @errors, "rm_paths: cannot remove '$path': $!";
            next;
        }

        # A trailing separator is the request to remove a directory, as it is in
        # dir_has() and cp_paths(). canonpath() above dropped it, so without this
        # check a plain file or a symbolic link would be removed where rm refuses
        # the name with "Not a directory".
        my (undef, $last) = _split_last($given);
        if ($last eq '' && !-d _) {
            push @errors, "rm_paths: cannot remove '$given': Not a directory";
            next;
        }

        my $done;
        if (-l _) {
            $done = _rm_file($path, \@errors, $opts{force});
        } elsif (-d _) {
            unless ($opts{recursive}) {
                push @errors, "rm_paths: cannot remove '$path': Is a directory";
                next;
            }
            $done = _rm_tree($path, \@errors, $opts{force});
        } else {
            $done = _rm_file($path, \@errors, $opts{force});
        }
        $removed++ if ($done);
    }

    stop(join("\n", @errors)) if (@errors);

    return $removed;
}

# The refusals rm makes on the path itself. Such a refusal is a failure of that
# one path, not of the call, so it is returned as a message and the caller goes
# on with the rest.
sub _rm_guard {
    my ($given, $recursive) = @_;

    # A last component of '.' or '..' is refused in every spelling, including
    # 'dir/.' and 'dir/./'. The name is read as written and with the separators
    # of the platform, because canonpath() collapses exactly those two components
    # into the parent directory, which is the removal rm refuses to perform.
    my @parts = _components($given);

    if (@parts && ($parts[-1] eq '.' || $parts[-1] eq '..')) {
        return "rm_paths: cannot remove '$given': refusing to remove '.' or '..'";
    }

    return unless ($recursive);

    # No component is left once the name is split, so the path is a filesystem
    # root on this platform: '/' anywhere, and 'C:\' or '\server\share' where a
    # drive letter or a leading separator names a volume. On Unix 'C:\' is an
    # ordinary relative name.
    unless (grep { $_ ne '' } @parts) {
        return "rm_paths: cannot remove '$given': refusing to remove a filesystem root";
    }

    return;
}

# Walk a real directory - a symbolic link is never followed - and rmdir it once
# it is empty. Returns 1 when the directory is gone.
sub _rm_tree {
    my ($dir, $errors, $force) = @_;

    opendir(my $dh, $dir) or do {
        push @$errors, "rm_paths: cannot remove '$dir': $!";
        return 0;
    };

    # readdir reports failure through $! only, so capture it before grep or
    # closedir can run.
    $! = 0;
    my @raw_entries = readdir($dh);
    my $read_error  = $!;
    closedir($dh);

    my @entries = grep { $_ ne '.' && $_ ne '..' } @raw_entries;

    # A partial listing would leave entries behind and turn the rmdir below into
    # a misleading failure, so a failed read stops this directory here.
    if ($read_error) {
        push @$errors, "rm_paths: cannot remove '$dir': $read_error";
        return 0;
    }

    my $failed = 0;
    foreach my $entry (@entries) {
        my $path = catfile($dir, $entry);

        my @stat = lstat($path);
        unless (@stat) {
            push @$errors, "rm_paths: cannot remove '$path': $!";
            $failed = 1;
            next;
        }

        if (-d _ && !-l _) {
            $failed = 1 unless _rm_tree($path, $errors, $force);
        } else {
            $failed = 1 unless _rm_file($path, $errors, $force);
        }
    }

    return 1 if (rmdir($dir));

    # An entry that is still there keeps the directory from going as well. rm
    # reports that once, at the entry, not again for every directory above it.
    push @$errors, "rm_paths: cannot remove '$dir': $!" unless ($failed);
    return 0;
}

sub _rm_file {
    my ($path, $errors, $force) = @_;

    return 1 if (unlink($path));
    my $errno = $!;

    # Windows keeps a read-only attribute POSIX does not have, and -f clears it.
    # Only the owner write bit is added, so the rest of the mode survives, and
    # never through a link, which would hit the target.
    if ($force && !-l $path) {
        my $mode = (stat($path))[2];
        if (defined $mode && chmod(($mode & 07777) | 0200, $path)) {
            return 1 if (unlink($path));
            $errno = $!;
        }
    }

    push @$errors, "rm_paths: cannot remove '$path': $errno";
    return 0;
}

sub nonempty_dir {
    my ($dir) = @_;

    require_dir($dir, '$dir');

    opendir(my $dh, $dir) or stop("nonempty_dir: cannot open directory '$dir': $!");

    # Stop at the first entry; nothing below the entries is inspected. $! is
    # cleared first because readdir() does not touch it at end of directory, so
    # a value left over from an earlier call would look like a read error.
    $! = 0;
    my $has_entry = 0;
    while (defined(my $entry = readdir($dh))) {
        next if ($entry eq '.' || $entry eq '..');
        $has_entry = 1;
        last;
    }
    my $error = $!;
    closedir($dh);

    stop("nonempty_dir: cannot read directory '$dir': $error") if ($error);

    return $has_entry;
}

sub nonempty_file {
    my ($path) = @_;

    require_nonempty_scalar($path, '$path');

    # One stat answers the whole question. -e, -d, -f and -s would each go to
    # the filesystem again, and the entry could change between two of them, so
    # the answer would describe no single moment. stat() follows a symbolic
    # link, which is what the predicates did too, and it fills the "_" cache
    # that the tests below read instead of asking again.
    my @stat       = stat($path);
    my $stat_error = $!;

    # A missing entry, a dangling link and a permission failure all fail stat();
    # report the errno captured immediately after the call.
    unless (@stat) {
        stop("nonempty_file: cannot stat '$path': $stat_error");
    }
    stop("nonempty_file: '$path' is a directory, not a file") if (-d _);

    return 0 unless (-f _);    # fifo, socket, device node: no content to measure

    return $stat[7] ? 1 : 0;
}

sub read_dir {
    my ($dir) = @_;

    require_dir($dir, '$dir');

    opendir(my $dh, $dir) or stop("read_dir: cannot open directory '$dir': $!");

    # A read error ends the list exactly like end-of-directory does, so errno
    # is cleared first and inspected once readdir() has returned.
    $! = 0;
    my @entries = readdir($dh);
    my $errno   = $!;
    closedir($dh);

    stop("read_dir: cannot read directory '$dir': $errno") if ($errno);

    return grep { $_ ne '.' && $_ ne '..' } @entries;
}

sub dir_has {
    my ($dir, $names) = @_;

    require_dir($dir, '$dir');

    $names = [$names] unless (ref $names);
    require_ref($names, "ARRAY", "\$names");
    require_nonempty($names, "\$names");
    require_all_nonempty_scalars($names, "\$names");

    foreach my $name (@$names) {

        # An empty last component means the name was written with a trailing
        # separator, which is the request to find a directory.
        my $file  = _dir_has_guard($name);
        my $entry = catfile($dir, $name);

        # catfile() drops a trailing separator, so a name that asked for a
        # directory is answered with -d instead of being handed over as written.
        return 0 unless ($file eq '' ? (-d $entry ? 1 : 0) : (lstat($entry) ? 1 : 0));
    }
    return 1;
}

# A name is a path relative to $dir: it must not climb out of it by spelling.
# A final '.' is not an entry name, and no '..' component is allowed; an
# earlier '.' is harmless and is left for path resolution. The last component
# is returned, empty exactly when the name ends with a separator, so that the
# caller can tell a request for a directory from a plain name without
# splitting the name a second time.
sub _dir_has_guard {
    my ($name) = @_;

    # splitpath() and splitdir() read the separators of this platform, so a
    # backslash separates directories on Windows and is an ordinary character in
    # a Unix file name, where '\a' names a file next to the current directory.
    my ($volume, $directories, $file) = splitpath($name);

    # A volume is a drive letter on Windows, where 'C:a' resolves against that
    # drive rather than $dir, and a leading empty component is a separator at the
    # start of the name.
    if ($volume ne '' || ($directories ne '' && (splitdir($directories))[0] eq '')) {
        stop("dir_has: '$name' must be a relative path inside the directory");
    }

    # splitpath() gives a trailing '.' or '..' to the directory part, and a name
    # written with a trailing separator ends in an empty component: both are
    # dropped so that the question is about the component written last.
    my @parts = _components($name);
    my $last  = @parts ? $parts[-1] : '';

    stop("dir_has: '.' and '..' are not entries: $name") if ($last eq '.' || $last eq '..');

    stop("dir_has: '$name' must not contain '..'") if (grep { $_ eq '..' } @parts);

    return $file;
}

# The components of a path, read with the rules of the platform: splitdir()
# treats a backslash as a separator on Windows and as part of the name on Unix,
# where 'a\' names one directory. A trailing separator shows up as an empty final
# component and goes, and splitpath() hands a trailing '.' or '..' over as part
# of the directory, so the two are put back together instead of asking for the
# last component alone.
sub _components {
    my ($path) = @_;

    my (undef, $directories, $last) = splitpath($path);

    my @parts = ($directories eq '') ? () : splitdir($directories);
    push @parts, $last if ($last ne '');
    pop @parts while (@parts && $parts[-1] eq '');

    return @parts;
}

# The copy is done entry by entry, on File::Copy/copy for the bytes and on mkdir,
# chmod and symlink for everything cp does around them, so that every decision cp
# makes - write through an existing file, merge into an existing directory, refuse
# a directory that would have to replace a file - is made here.
sub cp_paths {
    my ($src, $dst) = @_;

    stop("cp_paths: takes exactly two arguments") if (@_ != 2);
    require_nonempty_scalar($src, '$src');
    require_nonempty_scalar($dst, '$dst');

    # The source is parsed first because the name the copy lands under
    # comes from it, and that is string work only. The destination is settled
    # next, with the two stats it needs, and it is settled before the source
    # tree is walked: reading that tree is the expensive part of this call, so
    # a destination that cannot take the copy is refused before it is paid for.
    my ($source, $name) = _copy_source($src);
    $dst = _check_copy_dst($dst, $name);

    _check_copy_source($source);
    _check_copy_overlap($source, $dst);

    my $umask = umask();
    _copy_entry($source, $dst, $umask);

    return 1;
}

# Settle the destination: refuse it when it cannot take the copy, and answer
# the name the copy finally lands at, so that no later step decides it again.
# The trailing separator is read here, before canonpath() drops it, because cp
# reads a destination written with one as a directory that has to exist already.
# The source contributes nothing but its basename: an existing destination
# directory keeps the basename of the source.
sub _check_copy_dst {
    my ($dst, $name) = @_;

    my ($parent, $last) = _split_last($dst);
    my $wants_dir = ($last eq '');

    $dst    = canonpath($dst);
    $parent = canonpath($parent);
    $parent = '.' if ($parent eq '');

    # A trailing separator demands a directory that is already there; without
    # it, canonpath() would silently drop the separator. No directory is ever
    # created to receive a copy, except the one a directory source becomes when
    # the destination itself is missing.
    if ($wants_dir && !-d $dst) {
        stop("cp_paths: cannot copy to '$dst': not an existing directory");
    }

    # cp refuses a name whose parent directory is missing instead of creating it,
    # and the copy is refused here for the same reason: a parent that is not a
    # directory cannot be made into one behind the caller's back.
    stop("cp_paths: cannot copy to '$dst': no such directory '$parent'")  unless (-e $parent);
    stop("cp_paths: cannot copy to '$dst': '$parent' is not a directory") unless (-d $parent);

    return -d $dst ? catfile($dst, $name) : $dst;
}

# The kind of an entry, decided in one place so that the tree check and the copy
# itself cannot disagree about what is copyable: '' when nothing is there,
# 'other' for a fifo, a socket or a device node.
sub _kind {
    my ($path) = @_;

    return '' unless (lstat($path));
    return 'link' if (-l _);
    return 'file' if (-f _);
    return 'dir'  if (-d _);
    return 'other';
}

# Split a path with the rules of the platform: the directory part keeps its
# trailing separator, and the last component is empty exactly when the path ends
# with one. Telling a directory from its contents goes through here instead of
# looking for a separator by hand, so "/" and "\" are whatever splitpath() says
# they are on this platform.
sub _split_last {
    my ($path) = @_;

    my ($volume, $directories, $last) = splitpath($path);

    return (catpath($volume, $directories, ''), $last);
}

# cp keeps the rwx bits and the sticky bit, drops setuid and setgid, and lets the
# umask take its cut. The rule is the same for a file and for a directory: cp
# uses S_IRWXUGO|S_ISVTX as the mask when it is not preserving modes.
sub _mode_bits {
    my ($src_mode, $umask) = @_;

    return ($src_mode & 01777) & ~$umask;
}

# Source paths are literal. In particular, '*' is rejected instead of being
# expanded or treated as part of a supported trailing wildcard. Returns the
# normalized source and its basename, which a filesystem root does not have.
sub _copy_source {
    my ($src) = @_;

    stop("cp_paths: wildcards are not supported: $src") if (index($src, '*') >= 0);

    my $source = canonpath($src);
    my (undef, $name) = _split_last($source);

    stop("cp_paths: cannot copy a filesystem root: '$source'") if ($name eq '');

    return ($source, $name);
}

# A fifo cannot be read without blocking, and a socket or a device node cannot be
# recreated by copy(); the whole tree is checked before anything is written so
# that a refusal leaves the destination untouched.
sub _check_copy_source {
    my ($path) = @_;

    my $kind = _kind($path);

    stop("cp_paths: Cannot find '$path'") unless ($kind);

    return if ($kind eq 'link' || $kind eq 'file');

    if ($kind eq 'dir') {
        _check_copy_source(catfile($path, $_)) foreach (read_dir($path));
        return;
    }

    stop("cp_paths: cannot copy '$path': not a regular file, directory or symlink");
}

# The components of a path with '.' and '..' folded away, used to compare two
# names without guessing at the separator.
sub _path_parts {
    my ($path) = @_;

    my @parts;
    foreach my $part (splitdir(rel2abs($path))) {
        next if ($part eq '' || $part eq '.');
        if ($part eq '..') {
            pop @parts;
            next;
        }
        push @parts, $part;
    }

    return @parts;
}

# cp refuses to copy a directory into itself, and so does this: the walk would
# otherwise keep finding the entries it is creating. Both names are resolved
# first, because a destination can reach the source through a symbolic link
# while reading as a name somewhere else - the walk would then run away inside
# the source until a name grows too long. The destination itself may not exist
# yet, so the comparison is made on the directory that has to hold it, and every
# caller has already established that this directory exists.
sub _check_copy_overlap {
    my ($from, $to) = @_;

    return unless (_kind($from) eq 'dir');

    my ($holder) = _split_last($to);
    $holder = '.' if ($holder eq '');

    my $source_real = abs_path($from);
    my $holder_real = abs_path($holder);

    # A name that cannot be resolved is left to the copy itself, which reports
    # why the write fails.
    return unless (defined $source_real && defined $holder_real);

    my @source = _path_parts($source_real);
    my @target = _path_parts($holder_real);
    return if (@target < @source);

    my $inside = 1;
    for my $i (0 .. $#source) {
        $inside = 0 if ($source[$i] ne $target[$i]);
    }
    return unless ($inside);

    stop("cp_paths: cannot copy a directory, '$from', into itself, '$to'");
}

sub _copy_entry {
    my ($from, $to, $umask) = @_;

    my $kind = _kind($from);
    stop("cp_paths: cannot access '$from': $!") unless ($kind);

    if ($kind eq 'other') {
        stop("cp_paths: cannot copy '$from': not a regular file, directory or symlink");
    }

    my @stat = lstat($from);

    return _copy_link($from, $to)                  if ($kind eq 'link');
    return _copy_dir($from, $to, $umask, $stat[2]) if ($kind eq 'dir');
    return _copy_file($from, $to, $umask, $stat[2]);
}

sub _copy_link {
    my ($from, $to) = @_;

    my $target = readlink($from);
    stop("cp_paths: cannot read the link '$from': $!") unless (defined $target);

    stop("cp_paths: cannot overwrite directory '$to' with a symbolic link") if (-d $to);

    # A link copied onto itself would be removed and then created again: the copy
    # would report success, and a symlink() that fails afterwards would leave the
    # source gone. The links themselves are compared, as in _copy_file().
    if (-l $to) {
        my @other = lstat($to);
        my @mine  = lstat($from);
        if (@other && @mine && $other[0] == $mine[0] && $other[1] == $mine[1]) {
            stop("cp_paths: '$from' and '$to' are the same file");
        }
    }

    # unlink() removes the link itself and never what it points at.
    if (-e $to || -l $to) {
        unlink($to) or stop("cp_paths: cannot remove '$to': $!");
    }
    symlink($target, $to) or stop("cp_paths: cannot create the link '$to': $!");
    return;
}

sub _copy_dir {
    my ($from, $to, $umask, $src_mode) = @_;

    # A link to a directory is the directory cp would merge into. Anything else
    # that is already there cannot be replaced by a directory.
    my $merge = -d $to;

    unless ($merge || _kind($to) eq '') {
        stop("cp_paths: cannot overwrite non-directory '$to' with directory '$from'");
    }

    my $mode;
    unless ($merge) {
        $mode = _mode_bits($src_mode, $umask);

        # The owner bits are forced on while the copy runs, so that a restrictive
        # source mode cannot block the write; the final mode goes on afterwards.
        mkdir($to, $mode | 0700) or stop("cp_paths: cannot create directory '$to': $!");
    }

    _copy_entry(catfile($from, $_), catfile($to, $_), $umask) foreach (read_dir($from));

    return if ($merge);

    # After the contents: a restrictive mode would otherwise block the copy.
    chmod($mode, $to) or stop("cp_paths: cannot set the mode of '$to': $!");
    return;
}

sub _copy_file {
    my ($from, $to, $umask, $src_mode) = @_;

    # A directory cannot be replaced by a file; cp says the same and keeps it.
    if (-d $to) {
        stop("cp_paths: cannot overwrite directory '$to' with non-directory '$from'");
    }

    my $kept = 0;

    # -e follows links: a dangling link holds no file yet, so it is written
    # through and its target is created.
    if (-e $to) {
        stop("cp_paths: cannot overwrite '$to': not a regular file") unless (-f $to || -l $to);

        my @other = stat($to);
        my @mine  = stat($from);
        if (@other && @mine && $other[0] == $mine[0] && $other[1] == $mine[1]) {
            stop("cp_paths: '$from' and '$to' are the same file");
        }

        $kept = 1;
    }

    unless (copy($from, $to)) {
        my $reason = $!;

        # cp -f: a destination that cannot be opened for writing is removed and
        # written anew, so its old mode goes with it.
        stop("cp_paths: cannot copy '$from' to '$to': $reason") unless ($kept && -e $to && !-d $to);

        unlink($to) or stop("cp_paths: cannot remove '$to': $!");
        $kept = 0;
        copy($from, $to) or stop("cp_paths: cannot copy '$from' to '$to': $!");
    }

    return if ($kept);

    # An existing file was written through in place and keeps its own mode; a
    # new one, and one that had to be recreated, takes the mode cp gives it.
    my $mode = _mode_bits($src_mode, $umask);
    chmod($mode, $to) or stop("cp_paths: cannot set the mode of '$to': $!");
    return;
}

1;
