#!/bin/bash
# Exercise the public commands in a disposable tree. No renderer is present.
set -euo pipefail
unset CDPATH
export LC_ALL=C
cd -P "$(dirname "$0")/.."
root=$PWD
[[ -d build && ! -L build && -x build/host-test && -x build/video-check ]]
tmp=$(mktemp -d "$root/build/path-tests.XXXXXXXX")
trap 'cd "$root"; rm -rf "$tmp"' EXIT
mkdir "$tmp/scripts" "$tmp/build"
cp scripts/*.{sh,pl} "$tmp/scripts/"
cd "$tmp"
# Use only the newly built host sequence tool. Called without arguments
# it exits with a known diagnostic before touching any file.
for tool in render host-test video-check sequence; do ln "$root/build/sequence" "build/$tool"; done
echo fixture >build/portrait.pam
mkdir -p assets/models
echo mesh >assets/models/inner.obj
shasum -a 256 assets/models/inner.obj >inputs.sha256
shasum -a 256 build/portrait.pam inputs.sha256 >build/products.sha256

negative=0
reject() {
    local pattern=$1
    shift
    if "$@" >result 2>&1 || ! grep -Eq "$pattern" result; then
        echo "Expected rejection ($pattern) from $*" >&2
        cat result >&2
        exit 1
    fi
    negative=$((negative+1))
}
film() { /bin/bash scripts/film.sh "$@"; }
probe() { "$root/build/host-test" --run-path "$@"; }
migrate() { /bin/bash scripts/migrate.sh "$@"; }
receipt() { /usr/bin/perl scripts/receipt.pl "$@"; }

film preflight 01 | grep 'data/out/01'
[[ ! -e data && ! -e out ]]
for path in assets/models/inner.obj assets/models build/portrait.pam build/products.sha256 inputs.sha256; do
    mv "$path" saved
    ln -s "$tmp/saved" "$path"
    reject 'linked input|Linked input' film preflight 01
    unlink "$path"
    mv saved "$path"
done
# A deliberate failure at the host check proves the actual render entry point
# reserves the right directory without launching audio or the renderer.
reject 'Expected assemble, verify, planar or self-test' film render 02
[[ -d data/out/02 && ! -e out ]]
reject Occupied film preflight 02
rmdir data/out/02 data/out data
for id in 00 0 1 100 -1 ' 01' '01 ' '1a' 01/ ../01 '/01' 'a/../01' $'01\n'; do
    reject 'Expected data/out/NN' film preflight "$id"
    reject 'Expected data/out/NN' probe cold "data/out/$id"
    reject 'Usage' receipt render "$id"
done
for path in out/01 /data/out/01 data/out/00 data/out/../01 data/out/01/ data//out/01; do
    for tool in audio export verify; do
        reject 'Expected data/out/NN' /bin/bash "scripts/$tool.sh" "$path"
    done
    reject 'Expected data/out/NN' "$root/build/video-check" "$path"
done

# Links to a real directory and dangling links must both stop before any I/O below them.
mkdir elsewhere
d=data/out/01
for part in data data/out "$d"; do
    for link in "$tmp/elsewhere" "$tmp/missing"; do
        ln -s "$link" "$part"
        reject 'linked|Occupied' film preflight 01
        reject 'linked|Occupied' film render 01
        reject 'linked' film export 01
        for tool in audio export verify; do
            reject 'linked' /bin/bash "scripts/$tool.sh" "$d"
        done
        reject 'unsafe directory' probe cold "$d"
        reject 'unsafe directory' "$root/build/video-check" "$d"
        reject LINKED receipt render 01
        unlink "$part"
    done
    echo occupied >"$part"
    reject 'Invalid|Occupied' film preflight 01
    rm "$part"
    mkdir "$part"
done
[[ -z $(ls -A elsewhere) && ! -e missing ]]
reject Occupied film render 01
reject 'Missing or linked input' film export 01
film preflight 99 | grep 'data/out/99'
probe cold "$d"
probe film "$d"
for link in "$tmp/inputs.sha256" "$tmp/missing"; do
    ln -s "$link" "$d/frames.rgb"
    reject Occupied probe cold "$d"
    reject 'unsafe input' probe repeat "$d"
    unlink "$d/frames.rgb"
    ln -s "$link" "$d/film.rgb"
    reject Occupied probe film "$d"
    reject 'unsafe input' "$root/build/video-check" "$d"
    unlink "$d/film.rgb"
    ln -s "$link" "$d/film.nv12"
    reject Occupied probe film "$d"
    reject 'Missing or linked input' /bin/bash scripts/export.sh "$d"
    unlink "$d/film.nv12"
    ln -s "$link" "$d/audio.m4a"
    reject Occupied /bin/bash scripts/audio.sh "$d"
    unlink "$d/audio.m4a"
    ln -s "$link" "$d/render.sha256"
    reject 'Missing or linked input' film export 01
    unlink "$d/render.sha256"
done

# A length-only sparse fixture exercises the repeat reader without generating any image.
perl -e 'open my $f, ">", shift or die; truncate($f,74649600) or die' "$d/frames.rgb"
probe repeat "$d"
mv "$d/frames.rgb" "$d/film.rgb"
ln -s "$tmp/missing" "$d/film.nv12"
reject 'unsafe input: film.nv12' "$root/build/video-check" "$d"
rm "$d/film.nv12" "$d/film.rgb"

if [[ ${1:-} != --no-media ]]; then
    cp "$root"/assets/{frames.csv,taps.flac} assets/
    /bin/bash scripts/audio.sh "$d"
    reject Occupied /bin/bash scripts/audio.sh "$d"
    rm "$d/audio.m4a"
else
    echo 'Skipping ALAC creation for the no-media run.'
fi

# Use text markers for all evidence. The same nine names are required for both receipts.
parts=(cold.log repeat.log film.log frames.rgb film.rgb film.nv12 audio.m4a)
make_receipt() {
    local run=$1 name
    for name in "${parts[@]}"; do echo "$name" >"$run/$name"; done
    shasum -a 256 build/products.sha256 inputs.sha256 "$run"/{cold.log,repeat.log,film.log,frames.rgb,film.rgb,film.nv12,audio.m4a} >"$run/render.sha256"
}
make_receipt "$d"
receipt render 01 >/dev/null
reject unexpected receipt legacy-render 01
cp "$d/render.sha256" clean
for path in ../01/film.rgb data/out/99/film.rgb /tmp/film.rgb out/01/film.rgb; do
    sed "s|data/out/01/film.rgb|$path|" clean >"$d/render.sha256"
    reject unexpected receipt render 01
done
cat clean clean >"$d/render.sha256"
reject duplicate receipt render 01
head -n 8 clean >"$d/render.sha256"
reject Incomplete receipt render 01
sed 's|data/out/01/|out/01/|g' clean >"$d/render.sha256"
reject unexpected film export 01
cp clean "$d/render.sha256"
for name in "${parts[@]}" render.sha256; do
    mv "$d/$name" saved
    ln -s "$tmp/saved" "$d/$name"
    reject LINKED receipt render 01
    unlink "$d/$name"
    mv saved "$d/$name"
done
for name in nesting-dolls.mp4 sequence.nv12 sequence.csv encode.log encode.time encode.exit; do
    ln -s "$tmp/inputs.sha256" "$d/$name"
    reject "Invalid $name" /bin/bash scripts/verify.sh "$d"
    unlink "$d/$name"
    echo fixture >"$d/$name"
done
rm "$d"/{nesting-dolls.mp4,sequence.nv12,sequence.csv,encode.log,encode.time,encode.exit}
for name in sequence.nv12 sequence.csv encode.log encode.time encode.exit nesting-dolls.mp4 checks; do
    ln -s "$tmp/missing" "$d/$name"
    reject Occupied /bin/bash scripts/export.sh "$d"
    if [[ $name == checks ]]; then reject Occupied /bin/bash scripts/verify.sh "$d"; fi
    unlink "$d/$name"
done
echo changed >>"$d/film.rgb"
reject MISMATCH film export 01
[[ ! -e $d/sequence.nv12 ]]

# Migrate only explicitly selected runs. A collision on the second ID must block both.
mkdir -p out/{01,99} out/other
make_receipt out/99
mkdir out/99/checks
(
    cd out/99
    accepted=(nesting-dolls.mp4 sequence.csv encode.{log,time,exit} checks/{stream.log,timeline.log,decoded-audio.sha256,turn.log,layout.log,quality.log})
    for path in "${accepted[@]}"; do echo "$path" >"$path"; done
    shasum -a 256 "${accepted[@]}" >checks/accepted.sha256
)
before=$(stat -f '%d:%i' out/99)
cp out/99/render.sha256 original
cp out/99/checks/accepted.sha256 accepted
reject Occupied migrate move 99 01
reject Duplicate migrate move 99 99
reject Expected migrate move ../99
ln -s missing out/99/link
reject Symlink migrate move 99
unlink out/99/link
ln -s missing data/out/99
reject Occupied migrate move 99
unlink data/out/99
migrate check 99
[[ -d out/99 && ! -e data/out/99 ]]
migrate move 99
m=data/out/99
[[ ! -e out/99 && -d out/other && -d out/01 && $(stat -f '%d:%i' "$m") == "$before" ]]
receipt legacy-render 99 >/dev/null
receipt accepted 99 >/dev/null
reject unexpected receipt render 99
reject Occupied film export 99
rm "$m"/{film.nv12,frames.rgb,film.rgb}
reject MISSING receipt legacy-render 99
[[ $(grep -c '^MISSING:' result) == 3 && ! -e $m/film.nv12 ]]
receipt accepted 99 >/dev/null
(cd "$m" && shasum -a 256 -c --quiet checks/accepted.sha256)
cmp original "$m/render.sha256"
cmp accepted "$m/checks/accepted.sha256"
mv "$m/checks" saved-checks
ln -s "$tmp/saved-checks" "$m/checks"
reject LINKED receipt accepted 99
echo "PASS disposable paths, migration and receipts, $negative rejections."
