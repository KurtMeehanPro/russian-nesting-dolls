#!/bin/bash
# Build the single v6 renderer and its host checks with upstream LLVM.
set -euo pipefail
unset CDPATH
export LC_ALL=C
cd -P "$(dirname "$0")/.."
die() { echo "$*" >&2; exit 2; }
[[ $(uname -sm) == "Darwin arm64" ]] || die 'This build targets Apple silicon macOS.'
: "${LLVM_BIN:?Set LLVM_BIN to the upstream LLVM 23.1.4 bin directory}"
LLVM_BIN=$(cd -P "$LLVM_BIN" && pwd)
export PATH="$LLVM_BIN:$PATH"
export SDKROOT="${SDKROOT:-/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk}"
[[ -d $SDKROOT && -x $LLVM_BIN/clang++ && -x $LLVM_BIN/ld64.lld ]] ||
    die 'Missing macOS SDK or upstream clang++ and ld64.lld.'
version=$("$LLVM_BIN/clang++" --version)
[[ $version == "clang version 23.1.4 "* ]] || die 'Expected upstream clang++ 23.1.4.'
printf '%s\n' "$version" | head -n 1
[[ ! -L build ]] || die 'Refusing linked build directory.'
mkdir -p build
export TMPDIR="$PWD/build"
shasum -a 256 -c --quiet inputs.sha256

# Stage everything together so a failed compile cannot mark a partial build ready.
stage=$(mktemp -d build/compile.XXXXXXXX)
ffmpeg -nostdin -v error -n -xerror -i assets/portrait.png -frames:v 1 -pix_fmt rgba \
    -c:v pam -f image2pipe - >"$stage/portrait.pam"
echo "150098ff83bf5ca982f99435d505c16360d86a731fb58ff13d6bbbb0a61df58b  $stage/portrait.pam" |
    shasum -a 256 -c --quiet -
compile() {
    "$LLVM_BIN/clang++" -std=c++17 -O3 -DNDEBUG -Wall -Wextra -fno-modules \
        -isysroot "$SDKROOT" -fuse-ld=lld -fno-lto "$@"
}
compile -fobjc-arc -fblocks src/renderer.mm -framework Metal -framework Foundation -lobjc -o "$stage/render"
compile -fobjc-arc -fblocks -DSCENE_TEST -iquote tests src/renderer.mm -framework Foundation -lobjc -o "$stage/host-test"
compile src/video-check.cpp -o "$stage/video-check"
compile src/sequence.cpp -o "$stage/sequence"
for name in render host-test video-check sequence portrait.pam; do
    mv -f "$stage/$name" "build/$name"
done
shasum -a 256 src/* tests/host-tests.hpp scripts/*.sh scripts/*.pl scripts/*.awk inputs.sha256 \
    build/{render,host-test,video-check,sequence,portrait.pam} >"$stage/products.sha256"
mv -f "$stage/products.sha256" build/products.sha256
rmdir "$stage"
echo 'PASS host build. Shaders will compile on the GPU host at runtime.'
