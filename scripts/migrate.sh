#!/bin/bash
# One-time migration only. Stop writers first. Check every selected ID before moving any.
set -euo pipefail
unset CDPATH
export LC_ALL=C
cd -P "$(dirname "$0")/.."
source scripts/run-paths.sh
usage='Usage: bash scripts/migrate.sh check|move NN [NN ...]'
[[ $# -ge 2 ]] || stop "$usage"
case "$1" in check|move) action=$1 ;; *) stop "$usage" ;; esac
shift
[[ ! -L out && -d out ]] || stop 'Missing or linked legacy root.'
seen=' '
for id in "$@"; do
    src="out/$id"
    dst="data/out/$id"
    check_run "$dst" fresh
    [[ $seen != *" $id "* ]] || stop "Duplicate ID $id"
    seen+="$id "
    [[ ! -L $src && -d $src ]] || stop "Missing or linked $src"
    links=$(find "$src" -type l -print) || stop "Cannot inspect $src"
    [[ -z $links ]] || stop "Symlink under $src"
    parent=.
    for p in data data/out; do
        [[ ! -d $p ]] || parent=$p
    done
    [[ $(stat -f %d "$src") == "$(stat -f %d "$parent")" ]] || stop 'Cross-volume move refused.'
    printf 'Checked %s -> %s\n' "$src" "$dst"
done
[[ $action == move ]] || exit 0

make_output_root
for id in "$@"; do
    src="out/$id"
    dst="data/out/$id"
    check_run "$dst" fresh
    [[ ! -L out && ! -L $src && -d $src ]] || stop "Changed source $src"
    before=$(stat -f '%d:%i' "$src")
    [[ ${before%:*} == "$(stat -f %d data/out)" ]] || stop 'Cross-volume move refused.'
    # Pass the parent. A no-clobber skip can still exit zero on macOS.
    /bin/mv -n "$src" data/out/
    [[ ! -e $src && ! -L $src && ! -L $dst && -d $dst &&
       $(stat -f '%d:%i' "$dst") == "$before" ]] || stop "Check both locations for run $id."
    echo "Moved $dst with directory identity $before"
done
