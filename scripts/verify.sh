#!/bin/bash
# Host-only checks, including every packet, decoded frame and lossless audio sample.
set -euo pipefail -C
unset CDPATH
export LC_ALL=C
cd -P "$(dirname "$0")/.."
source scripts/run-paths.sh
[[ $# == 1 ]] || stop 'Expected data/out/NN.'
check_run "$1" existing
[[ ! -L build && ! -L build/sequence && -x build/sequence ]] || stop 'Missing or linked build/sequence.'
require_free "$1/checks"
root=$PWD
cd -P "$1"
movie=nesting-dolls.mp4
pcm=a0edc1e8c1927dc4adede2475d6ff1edf3a910ad20e2162fea840b106eea957c

for input in "$movie" sequence.nv12 sequence.csv encode.log encode.time encode.exit; do
    [[ ! -L $input && -f $input && -s $input ]] || { echo "Invalid $input" >&2; exit 2; }
done
grep -qx 'encode exit 0' encode.exit
grep -Fq '(h264_videotoolbox)' encode.log
grep -Fq 'Stream #1:0 -> #0:1 (copy)' encode.log
if grep -Ei 'ignored|unsupported|not supported|not available|not been used|falling back' encode.log; then
    echo 'Inspect encoder warnings.' >&2; exit 1
fi
mkdir checks
ffmpeg -nostdin -hide_banner -v info -xerror -i "$movie" -map 0 -c copy -f null - >checks/stream.log 2>&1
grep -F 'Duration: 00:00:20.00' checks/stream.log
grep -m 1 -E 'Video: h264 .*yuv420p\(tv, bt709.*3840x2160.*24 fps' checks/stream.log

timeline() {
    local rules="$root/scripts/timeline.awk"
    local ff=(ffmpeg -v error -nostdin -hide_banner -xerror -copyts -err_detect explode -i "$movie" -map 0)
    "${ff[@]}" -c copy -f framecrc - | awk -v mode=packets -v codec=h264 -f "$rules" || return 1
    "${ff[@]}" -fps_mode:v passthrough -c:v rawvideo -c:a pcm_s16le -f framecrc - |
        awk -v mode=decode -v codec=h264 -f "$rules"
}
timeline | tee checks/timeline.log
actual=$(ffmpeg -v error -nostdin -hide_banner -xerror -err_detect explode -i "$movie" \
    -map 0:a:0 -c:a pcm_s16le -f s16le - | shasum -a 256 | awk '{print $1}')
[[ $actual == "$pcm" ]] || { echo 'Lossless audio check failed.' >&2; exit 1; }
printf '%s\n' "$actual" >checks/decoded-audio.sha256

# The two source frames at the turn are identical. Allow predictive coding residuals.
ffmpeg -v error -xerror -nostdin -hide_banner -noauto_conversion_filters -i "$movie" -filter_complex \
    "[0:v]trim=start_frame=239:end_frame=241,format=yuv420p,split[a][b];[a]trim=end_frame=1,setpts=PTS-STARTPTS[x];[b]trim=start_frame=1,setpts=PTS-STARTPTS[y];[x][y]ssim=stats_file=-" \
    -an -frames:v 1 -f null - |
awk '/^n:/ {for(i=1;i<=NF;i++)if($i~/^All:/){split($i,p,":"); value=p[2]+0;n++}}
END{printf "Frames 239 and 240, SSIM %.6f\n",value;exit(n!=1 || value<0.990)}' |
tee checks/turn.log

# Score exactly matching sample indices. Reject any automatic format conversion.
bytes=$(stat -f %z "$movie")
if "$root/build/sequence" planar 2>checks/layout.log |
    ffmpeg -nostdin -v error -hide_banner -xerror -noauto_conversion_filters \
        -f rawvideo -pixel_format yuv420p -color_range tv -colorspace bt709 -color_primaries bt709 \
        -color_trc bt709 -video_size 3840x2160 -framerate 24 -i pipe:0 \
        -i "$movie" -filter_complex \
        "[0:v]format=yuv420p,settb=1/24,setpts=N,split=2[a][b];[1:v]format=yuv420p,settb=1/24,setpts=N,split=2[c][d];[c][a]ssim=stats_file=-[s];[d][b]psnr=stats_file=-[p]" \
        -map '[s]' -map '[p]' -f null - |
    awk -v bytes="$bytes" -f "$root/scripts/quality.awk" >checks/quality.log; then
    grep -Fx '480 exact NV12 layout round trips' checks/layout.log
    tail -n 2 checks/quality.log
else
    rc=$?
    cat checks/layout.log >&2
    tail -n 2 checks/quality.log >&2
    exit "$rc"
fi
receipt=$(shasum -a 256 "$movie" sequence.csv encode.{log,time,exit} \
    checks/{stream.log,timeline.log,decoded-audio.sha256,turn.log,layout.log,quality.log})
printf '%s\n' "$receipt" >checks/accepted.sha256
echo "Verified $1/$movie. Inspect the turnaround, settling taps and fine texture."
