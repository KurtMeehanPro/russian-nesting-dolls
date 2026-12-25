# Read-only verification. Never use a receipt as an unrestricted list of paths.
use strict;
use warnings;
use Digest::SHA;
use Fcntl qw(O_RDONLY O_NOFOLLOW O_NONBLOCK);
use FindBin qw($RealBin);

@ARGV == 2 && $ARGV[0] =~ /\A(?:render|legacy-render|accepted)\z/
    && $ARGV[1] =~ /\A(?:0[1-9]|[1-9][0-9])\z/
    or die "Usage: perl scripts/receipt.pl render|legacy-render|accepted NN (01 through 99)\n";
my ($mode, $id) = @ARGV;
chdir "$RealBin/.." or die "Cannot enter repository root: $!\n";
my $dir = "data/out/$id";
my (%paths, $receipt);
if ($mode eq 'accepted') {
    $receipt = "$dir/checks/accepted.sha256";
    # The accepted receipt is relative to its run, even after relocation.
    for (qw(nesting-dolls.mp4 sequence.csv encode.log encode.time encode.exit
            checks/stream.log checks/timeline.log checks/decoded-audio.sha256
            checks/turn.log checks/layout.log checks/quality.log)) {
        $paths{$_} = "$dir/$_";
    }
} else {
    $receipt = "$dir/render.sha256";
    my $prefix = $mode eq 'legacy-render' ? "out/$id" : $dir;
    for (qw(build/products.sha256 inputs.sha256)) { $paths{$_} = $_; }
    for (qw(cold.log repeat.log film.log frames.rgb film.rgb film.nv12 audio.m4a)) {
        $paths{"$prefix/$_"} = "$dir/$_";
    }
}

sub input {
    my ($path) = @_;
    my $prefix = '';
    for my $part (split m{/}, $path) {
        $prefix .= $part;
        die "LINKED: $prefix\n" if -l $prefix;
        return undef unless -e $prefix;
        $prefix .= '/';
    }
    die "Not a regular file: $path\n" unless -f $path;
    sysopen(my $f, $path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        or die "Cannot open $path: $!\n";
    binmode $f;
    return $f;
}

my $manifest = input($receipt) or die "MISSING: $receipt\n";
my %expected;
while (<$manifest>) {
    chomp;
    /\A([a-f0-9]{64})  (.+)\z/ && exists $paths{$2} && !exists $expected{$2}
        or die "Invalid, duplicate or unexpected entry in $receipt at line $.\n";
    $expected{$2} = $1;
}
close $manifest or die "Cannot close $receipt: $!\n";
die "Incomplete receipt: $receipt\n" unless keys(%expected) == keys(%paths);

my $failed = 0;
for my $name (sort keys %paths) {
    my $path = $paths{$name};
    my $file = input($path);
    if (!$file) { print STDERR "MISSING: $path\n"; $failed++; next; }
    my $actual = Digest::SHA->new(256)->addfile($file)->hexdigest;
    close $file or die "Cannot close $path: $!\n";
    if ($actual ne $expected{$name}) { print STDERR "MISMATCH: $path\n"; $failed++; next; }
    print "OK: $path\n";
}
exit($failed ? 1 : 0);
