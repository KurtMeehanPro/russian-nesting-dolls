# Shared by the shell entry points after changing to the repository root.
stop() { printf 'Stopped. %s\n' "$*" >&2; exit 2; }

require_files() {
    local file
    for file in "$@"; do
        [[ ! -L $file && -f $file ]] || stop "Missing or linked input $file"
    done
}

# shasum follows links, even when the target has identical bytes. Check the
# repository paths in the two build manifests before opening their contents.
verify_manifest() {
    local parent line path
    local format='^[0-9a-f]{64}  (inputs\.sha256|((assets|assets/models|shaders|src|scripts|tests|build)/[A-Za-z0-9_][A-Za-z0-9_.-]*))$'
    for parent in build assets assets/models shaders src scripts tests; do
        [[ ! -L $parent ]] || stop "Linked input directory $parent"
    done
    require_files "$1"
    while IFS= read -r line || [[ -n $line ]]; do
        [[ $line =~ $format ]] || stop "Invalid path or record in $1"
        path=${BASH_REMATCH[1]}
        require_files "$path"
    done <"$1"
    shasum -a 256 -c --quiet "$1"
}

require_free() {
    local path
    for path in "$@"; do
        [[ ! -L $path && ! -e $path ]] || stop "Occupied destination $path"
    done
}

# Check each component before looking below it, including broken links.
check_run() {
    local path
    case "$1" in
        data/out/0[1-9]|data/out/[1-9][0-9]) ;;
        *) stop 'Expected data/out/NN (01 through 99).' ;;
    esac
    for path in data data/out; do
        [[ ! -L $path && ( ! -e $path || -d $path ) ]] || stop "Invalid or linked $path"
    done
    case "$2" in
        fresh) require_free "$1" ;;
        existing) [[ ! -L $1 && -d $1 ]] || stop "Missing or linked run $1" ;;
        *) stop 'Invalid run check.' ;;
    esac
}

make_output_root() {
    local path
    for path in data data/out; do
        [[ ! -L $path ]] || stop "Linked $path"
        [[ -d $path ]] || mkdir "$path"
    done
}
