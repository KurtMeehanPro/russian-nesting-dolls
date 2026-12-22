#!/bin/bash
# The only render path is Metal. Export is a separate hardware operation.
set -euo pipefail -C
unset CDPATH
export LC_ALL=C
cd -P "$(dirname "$0")/.."
stop() { printf 'Stopped. %s\n' "$*" >&2; exit 2; }
usage='Usage: bash scripts/film.sh preflight|render|export NN (01 through 99)'
[[ $# == 2 ]] || stop "$usage"
case "$1" in preflight|render|export) ;; *) stop "$usage" ;; esac
case "$2" in 0[1-9]|[1-9][0-9]) dir="out/$2" ;; *) stop "$usage" ;; esac
[[ ! -L out && ! -L $dir && ! -L build ]] || stop 'Linked directory.'
if [[ $1 == export ]]; then
    [[ -d $dir && -f $dir/render.sha256 && ! -L $dir/render.sha256 ]] || stop 'No verified render.'
else
    [[ ! -e $dir ]] || stop "Occupied $dir. Keep it and use a fresh ID."
    [[ ! -e out || ( -d out && -w out ) ]] || stop 'Output root unavailable.'
fi

[[ -f build/products.sha256 ]] || stop 'Run bash scripts/build.sh first.'
shasum -a 256 -c --quiet build/products.sha256
shasum -a 256 -c --quiet inputs.sha256
for tool in render host-test sequence video-check; do
    [[ -x build/$tool && ! -L build/$tool ]] || stop "Missing build/$tool"
done
# Check compiled codec support only. This does not request a hardware session.
require_features() {
    local list=$1
    shift
    ffmpeg -hide_banner "$list" | awk -v names="$*" -v list="$list" '
        {seen[$2]=1}
        END{
            n=split(names,need," ")
            for(i=1;i<=n;i++) if(!(need[i] in seen)) {
                print "Missing FFmpeg", list, need[i]
                bad=1
            }
            exit bad
        }' || stop 'Required FFmpeg support unavailable.'
}
require_features -encoders h264_videotoolbox alac pcm_s16le rawvideo
require_features -decoders png flac alac h264 pcm_s16le rawvideo
require_features -filters ssim psnr trim split format settb setpts
volume=.
[[ ! -d out ]] || volume=out
need=10000000
if [[ $1 == export ]]; then need=6500000; fi
df -kP "$volume" | awk -v need="$need" 'NR==2 && $4>=need {ok=1} END{exit !ok}' ||
    stop "Need $need KiB free for this operation."
if [[ $1 == export ]]; then
    shasum -a 256 -c --quiet "$dir/render.sha256"
    exec /bin/bash scripts/export.sh "$dir"
fi
if [[ $1 == preflight ]]; then
    echo "PASS host preflight for $dir. No device tested or ID reserved."
    exit 0
fi

# A fresh ID is claimed atomically. Keep partial work for diagnosis on error.
mkdir -p out
mkdir "$dir"
build/host-test
/bin/bash scripts/audio.sh "$dir"
stage() {
    local phase=$1 rc
    if build/render "$phase" "$dir" >"$dir/$phase.log" 2>&1; then
        /usr/bin/perl scripts/proof.pl "$phase" <"$dir/$phase.log"
    else
        rc=$?
        echo "Metal $phase failed. No retry or fallback." >&2
        tail -n 12 "$dir/$phase.log" >&2 || true
        exit "$rc"
    fi
}
stage cold
echo "54878d21f231410733269b3f4978ad63af896c87247c01e50221767623f662fb  $dir/frames.rgb" |
    shasum -a 256 -c -
stage repeat
stage film
cmp "$dir/frames.rgb" "$dir/film.rgb"
build/video-check "$dir"
echo "4950fa88b7fb3354449993efd8069341d836ec585f41f2985291bc84a0b2de3c  $dir/film.nv12" |
    shasum -a 256 -c -
receipt=$(shasum -a 256 build/products.sha256 inputs.sha256 \
    "$dir"/{cold.log,repeat.log,film.log,frames.rgb,film.rgb,film.nv12,audio.m4a})
printf '%s\n' "$receipt" >"$dir/render.sha256"
echo "PASS verified forward render and soundtrack in $dir"
