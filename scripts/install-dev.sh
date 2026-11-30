#!/usr/bin/env bash
# This entry point builds and installs the local development app.
set -euo pipefail
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$REPO_ROOT/scripts/lib/bundle.sh"

usage() {
    echo "Usage: $0 [--destination DIRECTORY] [--no-launch]"
}

destination="$HOME/Applications"
launch=true
while (( $# )); do
    case "$1" in
        --destination)
            if [[ $# -lt 2 || -z ${2:-} || ${2:-} == --* ]]; then
                usage >&2
                exit 2
            fi
            destination=$2
            shift 2
            ;;
        --no-launch) launch=false; shift ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
done
mkdir -p -- "$destination"
destination=$(cd -- "$destination" && pwd -P)
if [[ ${BYTELIFE_DEV_INSTALL_LOCK:-} != "$destination" ]]; then
    args=(--destination "$destination")
    if [[ "$launch" == false ]]; then
        args+=(--no-launch)
    fi
    exec /usr/bin/lockf -k "$destination/.bytelife-dev-install.lock" \
        env BYTELIFE_DEV_INSTALL_LOCK="$destination" "$REPO_ROOT/scripts/install-dev.sh" "${args[@]}"
fi

cd "$REPO_ROOT"
bundle_id=com.vigeng.bytelife.dev
bundle="$destination/ByteLife Dev.app"
check_bundle_destination "$bundle" "$bundle_id"
version=$(default_bundle_version)
staging=$(mktemp -d "$destination/.bytelife.XXXXXX")
trap 'rm -rf "$staging"' EXIT
build_bundle "$staging/ByteLife Dev.app" "$bundle_id" debug "$version" false

if [[ "$launch" == true ]]; then
    # The previous development process needs time to flush its database before restarting.
    swift - "$bundle_id" <<'SWIFT'
import AppKit

let apps = NSRunningApplication.runningApplications(withBundleIdentifier: CommandLine.arguments[1])
for app in apps {
    _ = app.terminate()
}
let deadline = ProcessInfo.processInfo.systemUptime + 5
while apps.contains(where: { !$0.isTerminated }) {
    guard ProcessInfo.processInfo.systemUptime < deadline else {
        FileHandle.standardError.write(Data("Could not quit ByteLife Dev. The previous app is still running.\n".utf8))
        exit(1)
    }
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
}
SWIFT
fi
publish_bundle "$staging/ByteLife Dev.app" "$bundle" "$bundle_id"
echo "==> Installed $bundle"
if [[ "$launch" == true ]]; then
    open "$bundle"
fi
