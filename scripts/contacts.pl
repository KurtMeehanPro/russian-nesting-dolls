# Read ten seconds of stereo s16le from stdin and write twenty to stdout.
# The first half stays intact. Reuse the four taps at the return contacts.
use strict;
use warnings;
use Digest::SHA 'sha256_hex';

binmode STDIN;
binmode STDOUT;
my $src = do { local $/; <STDIN> };
my $locked = '68d7a10736b8879e3dd6fe090c0cc2f75f9e46fdb925f4de751ab6c62341533a';
die "Source PCM mismatch\n" unless length($src)==1920000 && sha256_hex($src) eq $locked;

open my $poses, '<:raw', 'assets/frames.csv' or die "Read poses: $!\n";
my @csv = <$poses>;
chomp @csv;
close $poses or die "Closing poses: $!\n";
my @header=split /,/,shift @csv;
my @rows;
for(@csv){
    my %pose; @pose{@header}=split /,/;
    die "Frame order" unless $pose{frame}==scalar(@rows);
    push @rows,\%pose;
}
die "Expected 240 poses" unless @rows==240;
# Name, original sound frame, first seated output frame, moving piece,
# reference lower and its interior floor or assembled offset in model space.
my @events=(
    ['inner',192,335,'inner','middle_bottom',.0268],
    ['middle-cap',144,378,'middle_top','middle_bottom',0],
    ['middle-body',96,431,'middle_bottom','outer_bottom',.04],
    ['outer-cap',48,474,'outer_top','outer_bottom',0]
);
my $mix=$src . ("\0" x length($src));
# 48 kHz at 24 fps gives 2,000 samples per channel per frame.
my $span=9600; # 200 ms per contact including the natural decay.
for my $e(@events){
    my ($name,$cue,$expected,$part,$base,$offset)=@$e;
    my @gap;
    for my $f (0..239){
        my $row=$rows[$f];
        $gap[$f]=$row->{$part."_y"}-$row->{$base."_y"}-$offset;
    }
    my ($f)=grep {abs($gap[$_])<1e-7 && $gap[$_+1]>1e-7} reverse(0..238);
    die "$name no seating found" unless defined $f;
    my $out=479-$f;
    die "$name unexpected pose" unless $out==$expected;
    for my $axis(qw(x z)){
        die "$name horizontal drift" if abs($rows[$f]{$part."_".$axis}-$rows[$f]{$base."_".$axis})>1e-7;
    }
    my $start=$out*2000;
    my $tap=substr($src,$cue*2000*4,$span*4);
    die "Bad excerpt" unless length($tap)==$span*4 && $start+$span<=960000;
    substr($mix,$start*4,length($tap))=$tap;
    my @pcm=unpack("s<*",$tap);
    my ($peak,$tail,$first,$last)=(0,0,0,0);
    for(my $i=0;$i<@pcm;$i++){
        my $x=abs($pcm[$i]);$peak=$x if $x>$peak;
        $tail=$x if $i>=@pcm-1200 && $x>$tail;
        $first+=$x*$x if $i<1920; $last+=$x*$x if $i>=@pcm-1920;
    }
    die "$name invalid envelope" unless $peak>4000 && $peak<10000 && $tail<=8 && $first>10000*$last;
    printf STDERR "%s output=%d time_s=%.9f sample=%d pose=%d gap_before=%.7f gap_after=%.7f motif_s=%.1f peak=%d final_12.5ms_peak=%d tap_sha256=%s\n",
           $name,$out,$out/24,$start,$f,$gap[$f+1],abs($gap[$f]),$cue/24,$peak,$tail,sha256_hex($tap);
}
die "Length" unless length($mix)==3840000;
die "Changed first ten seconds" unless substr($mix,0,1920000) eq $src;
die "Audible transition" if substr($mix,4*456000,4*48000) =~ /[^\0]/;
die "Nonzero end" if substr($mix,-2400*4) =~ /[^\0]/;
die "Unexpected mix\n" unless sha256_hex($mix) eq
    'a0edc1e8c1927dc4adede2475d6ff1edf3a910ad20e2162fea840b106eea957c';
print STDOUT $mix or die "Write PCM: $!\n";
close STDOUT or die "Close PCM: $!\n";
