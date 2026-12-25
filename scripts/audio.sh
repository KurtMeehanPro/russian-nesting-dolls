#!/bin/bash
# Assemble and verify the lossless soundtrack on the host. No video input.
set -euo pipefail -C
unset CDPATH
export LC_ALL=C
cd -P "$(dirname "$0")/.."
source scripts/run-paths.sh
[[ $# == 1 ]] || stop 'Expected data/out/NN.'
dir=$1
check_run "$dir" existing
target="$dir/audio.m4a"
require_free "$target"
[[ ! -L assets ]] || stop 'Linked asset directory.'
require_files assets/taps.flac assets/frames.csv scripts/contacts.pl

ff=(ffmpeg -nostdin -v error -n -xerror)
"${ff[@]}" -i assets/taps.flac -map 0:a:0 -c:a pcm_s16le -f s16le - |
    /usr/bin/perl scripts/contacts.pl |
    "${ff[@]}" -f s16le -ar 48000 -ac 2 -i - -map 0:a:0 -map_metadata -1 \
        -fflags +bitexact -flags:a +bitexact -c:a alac -sample_fmt s16p "$target"

# Verify the entire decoded track including the original first half.
digest=$("${ff[@]}" -i "$target" -map 0:a:0 -c:a pcm_s16le -f s16le - |
    shasum -a 256 | awk '{print $1}')
[[ $digest == a0edc1e8c1927dc4adede2475d6ff1edf3a910ad20e2162fea840b106eea957c ]] || {
    echo 'Decoded soundtrack mismatch.' >&2
    exit 1
}
printf 'PASS 960000 stereo sample frames, 48 kHz, ALAC, PCM SHA-256 %s\n' "$digest"
