#!/bin/bash
# Assemble only from the approved render, then perform one hardware-only encode.
set -euo pipefail -C
unset CDPATH
export LC_ALL=C
cd -P "$(dirname "$0")/.."
source scripts/run-paths.sh
[[ $# == 1 ]] || stop 'Expected data/out/NN.'
check_run "$1" existing
[[ ! -L build && ! -L build/sequence && -x build/sequence ]] || stop 'Missing or linked build/sequence.'
require_files "$1"/{film.nv12,audio.m4a,render.sha256}
require_free "$1"/{sequence.nv12,sequence.csv,encode.log,encode.time,encode.exit,nesting-dolls.mp4,checks}
# Only the current, repository-relative receipt authorizes an export.
/usr/bin/perl scripts/receipt.pl render "${1##*/}"
root=$PWD
cd -P "$1"
movie=nesting-dolls.mp4
pcm=a0edc1e8c1927dc4adede2475d6ff1edf3a910ad20e2162fea840b106eea957c

actual=$(ffmpeg -nostdin -hide_banner -v error -xerror -i audio.m4a \
    -map 0:a:0 -c:a pcm_s16le -f s16le - | shasum -a 256 | awk '{print $1}')
[[ $actual == "$pcm" ]] || { echo 'Unexpected 20-second soundtrack.' >&2; exit 1; }

# The assembler checks the source before exclusive creation, then rereads the output.
records=$("$root/build/sequence" assemble)
printf '%s\n' "$records" >sequence.csv
TIMEFORMAT='encode_mux_process_seconds=%3R'
if { time ffmpeg -hide_banner -nostdin -n -xerror -noauto_conversion_filters \
    -f rawvideo -pixel_format nv12 -video_size 3840x2160 -framerate 24 \
    -color_range tv -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
    -chroma_sample_location center -i sequence.nv12 -i audio.m4a \
    -map 0:v:0 -map 1:a:0 -map_metadata -1 -map_chapters -1 -fps_mode:v passthrough \
    -c:v h264_videotoolbox -profile:v high -q:v 90 \
    -allow_sw 0 -require_sw 0 -realtime 0 -g 48 -pix_fmt +nv12 \
    -color_primaries bt709 -color_trc bt709 -colorspace bt709 -color_range tv \
    -chroma_sample_location center -c:a copy -movflags +faststart "$movie" \
    >encode.log 2>&1; } 2>encode.time; then
    echo 'encode exit 0' >encode.exit
    cat encode.time
else
    rc=$?
    echo 'Hardware encode failed. No retry or fallback.' >&2
    tail -n 12 encode.log >&2 || true
    exit "$rc"
fi
exec /bin/bash "$root/scripts/verify.sh" "$1"
