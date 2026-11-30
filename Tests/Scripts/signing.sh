#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
source scripts/lib/bundle.sh

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
calls="$scratch/calls"
codesign() {
    if [[ $1 == --verify ]]; then
        echo verify >> "$calls"
        return "${verify_status:-0}"
    fi
    echo "$3" >> "$calls"
    if [[ $3 == - ]]; then return "${adhoc_status:-0}"; fi
    if [[ ${named_status:-0} != 0 ]]; then
        echo 'error: unknown error -26276=ffffffffffff995c' >&2
        return "$named_status"
    fi
}

check_signing() {
    local status=0
    : > "$calls"
    sign_bundle "ByteLife Dev.app" debug > "$scratch/output" 2>&1 || status=$?
    if [[ $status != "$1" || $(cat "$calls") != "$2" ]]; then
        cat "$scratch/output" >&2
        printf 'Expected exit status %s and signing steps [%s]. Got %s and [%s].\n' \
            "$1" "$2" "$status" "$(cat "$calls")" >&2
        exit 1
    fi
}

unset BYTELIFE_DEV_SIGN_IDENTITY
check_signing 0 $'ByteLife Local\nverify'
named_status=1 check_signing 0 $'ByteLife Local\n-\nverify'
named_status=1 BYTELIFE_DEV_SIGN_IDENTITY='ByteLife Local' check_signing 1 'ByteLife Local'
named_status=1 adhoc_status=1 check_signing 1 $'ByteLife Local\n-'
verify_status=1 BYTELIFE_DEV_SIGN_IDENTITY=- check_signing 1 $'-\nverify'
echo "The signing regression checks passed."
