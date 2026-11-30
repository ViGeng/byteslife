#!/usr/bin/env bash
# This entry point packages the release app for distribution.
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$REPO_ROOT/scripts/lib/bundle.sh"

if [[ ${1:-} == --dev ]]; then
    shift
    exec "$REPO_ROOT/scripts/install-dev.sh" "$@"
fi

usage() {
    echo "Usage: $0 [--version X.Y.Z] [--universal]"
}

version=
universal=false
while (( $# )); do
    case "$1" in
        --version)
            if [[ $# -lt 2 ]] || ! valid_bundle_version "$2"; then
                usage >&2
                exit 2
            fi
            version=$2
            shift 2
            ;;
        --universal) universal=true; shift ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
done
if [[ -z "$version" ]]; then
    version=$(default_bundle_version)
fi
cd "$REPO_ROOT"
mkdir -p dist
bundle_id=com.vigeng.bytelife
bundle="$REPO_ROOT/dist/ByteLife.app"
check_bundle_destination "$bundle" "$bundle_id"
staging=$(mktemp -d "$REPO_ROOT/dist/.bytelife.XXXXXX")
trap 'rm -rf "$staging"' EXIT
build_bundle "$staging/ByteLife.app" "$bundle_id" release "$version" "$universal"
publish_bundle "$staging/ByteLife.app" "$bundle" "$bundle_id"
echo "==> Packaged $bundle"
