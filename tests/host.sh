#!/bin/bash
# No renderer, Metal discovery or VideoToolbox session.
set -euo pipefail
unset CDPATH
export LC_ALL=C
cd -P "$(dirname "$0")/.."
if [[ $# != 0 && ( $# != 1 || $1 != --no-media ) ]]; then
    echo 'Usage: bash tests/host.sh [--no-media]' >&2
    exit 2
fi
for f in scripts/*.sh tests/*.sh; do /bin/bash -n "$f"; done
for f in scripts/*.pl; do /usr/bin/perl -c "$f"; done
source scripts/run-paths.sh
verify_manifest inputs.sha256
verify_manifest build/products.sha256
build/host-test
build/sequence self-test
/bin/bash tests/proof.sh
/bin/bash tests/metrics.sh
bad_args() {
    local rc=0
    /bin/bash "$@" >/dev/null 2>&1 || rc=$?
    if [[ $rc != 2 ]]; then echo "Unexpected status for $*" >&2; exit 1; fi
}
for id in 00 1 100 ../01 01/ 1a '-1' '02 extra'; do
    bad_args scripts/film.sh preflight "$id"
done
bad_args scripts/film.sh preflight 01 extra
bad_args scripts/film.sh unsupported 01
bad_args scripts/export.sh data/out/00
bad_args scripts/verify.sh data/out/00
echo 'PASS 12 invalid commands rejected'
/bin/bash tests/paths.sh "$@"
if /usr/bin/perl scripts/contacts.pl </dev/null >/dev/null 2>&1; then
    echo 'Empty audio accepted.' >&2; exit 1
fi
echo 'PASS empty audio input rejected. Host suite complete.'
