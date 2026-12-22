# Read the renderer transcript on the host. No render or GPU API calls.
use strict;
use warnings;
my $mode=shift // "";
my $count=({cold=>3,repeat=>18,film=>240})->{$mode} or die "Unknown mode\n";
my @pose=(0,168,239);
my (@gpu,@wall,%kernels,$device,$pass,$input,$filmbytes);
my ($sumgpu,$sumwall,$last)=(0,0,0);
while (<STDIN>) {
    if (/^mode=(\w+) device=(.+) unified=1 discovery_ms=[\d.]+ samples=4 size=3840x2160$/) {
        die "Unexpected device record\n" if $1 ne $mode || $device;
        $device=$2;
    } elsif (/^input_prepare_ms=[\d.]+ input_hashes=7 poses=(\d+)$/) {
        die "Pose count\n" unless $1==($mode eq 'film'?240:3);
        ++$input;
    } elsif (/^kernel=(\w+) simd_width=([1-9]\d*) max_threads=([1-9]\d*)$/) {
        ++$kernels{$1};
    } elsif (/^trial=(\d+) frame=(\d+) status=completed start=(\d+\.\d+) end=(\d+\.\d+) gpu_ms=(\d+\.\d+) wall_ms=(\d+\.\d+)$/) {
        my ($trial,$frame,$start,$end,$g,$w)=($1,$2,$3,$4,$5,$6);
        my $n=@gpu;
        my $round=$mode eq 'repeat'?int($n/3):0;
        my $want=$mode eq 'film'?$n:$pose[($n+$round)%3];
        die "Unexpected order at command $n\n" if $trial!=$round || $frame!=$want || $pass;
        die "Invalid device interval at frame $frame\n"
            unless $start>0 && $end>$start && $start>=$last && $g>0 && $w>0 && abs(1000*($end-$start)-$g)<.005;
        $last=$end;
        push @gpu,$g; push @wall,$w;
        if ($mode ne 'repeat' || $trial) { $sumgpu+=$g; $sumwall+=$w; }
    } elsif (/^film_render_to_close_ms=[\d.]+ nv12_bytes=2985984000$/) {
        ++$filmbytes;
    } elsif (/^PASS mode=(\w+) commands=(\d+) main_to_close_ms=(\d+\.\d+)$/) {
        die "Invalid completion\n" unless $1 eq $mode && $2==$count && $3>0 && @gpu==$count;
        ++$pass;
    } elsif (/^(?:trial|mode|kernel|PASS|Stopped)/) {
        die "Invalid or failed render entry\n";
    }
}
die "Incomplete execution evidence\n" unless $pass && $pass==1 && $device && $input && $input==1 &&
    @gpu==$count && ($mode ne 'film' || $filmbytes);
for my $kernel (qw(projectTriangles cover auxiliary boxBlur focusMix beauty packVideo)) {
    die "Missing or repeated $kernel\n" unless ($kernels{$kernel}//0)==1;
}
printf "device=%s mode=%s complete=%d timed=%d gpu_sum_ms=%.6f wall_sum_ms=%.6f\n",
       $device,$mode,$count,$mode eq 'repeat'?15:$count,$sumgpu,$sumwall;
if($mode eq 'repeat') {
    for my $k (0..2) {
        my @idx=map {3*$_+(($k-$_)%3)} 1..5;
        my @g=sort {$a<=>$b} @gpu[@idx];
        my @w=sort {$a<=>$b} @wall[@idx];
        printf "frame=%d warm_median_gpu_ms=%.6f warm_median_wall_ms=%.6f\n",$pose[$k],$g[2],$w[2];
    }
}
