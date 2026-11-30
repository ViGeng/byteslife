#!/usr/bin/env bash
# The two entry points share bundle metadata, signing and installation.

valid_bundle_version() {
    [[ "$1" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]
}

default_bundle_version() {
    local tag version checkout
    local matches=()
    checkout=$(git -C "$REPO_ROOT" rev-parse --show-toplevel 2>/dev/null) || checkout=
    if [[ "$checkout" == "$REPO_ROOT" ]]; then
        while IFS= read -r tag; do
            if valid_bundle_version "${tag#v}"; then
                matches+=(--match "$tag")
            fi
        done < <(git -C "$REPO_ROOT" tag --list 'v[0-9]*')
        if (( ${#matches[@]} )) && tag=$(git -C "$REPO_ROOT" describe --tags --abbrev=0 "${matches[@]}" 2>/dev/null); then
            printf '%s\n' "${tag#v}"
            return
        fi
    fi
    version=$(cat "$REPO_ROOT/VERSION")
    if ! valid_bundle_version "$version"; then
        echo "error: VERSION must contain a version of the form X.Y.Z." >&2
        return 1
    fi
    printf '%s\n' "$version"
}

check_bundle_destination() {
    local bundle=$1 expected_id=$2
    if [[ -e "$bundle" || -L "$bundle" ]]; then
        if [[ -L "$bundle" || ! -d "$bundle" ]] ||
            [[ $(plutil -extract CFBundleIdentifier raw -o - "$bundle/Contents/Info.plist" 2>/dev/null) != "$expected_id" ]]; then
            echo "error: $bundle already exists and does not identify the expected app ($expected_id)." >&2
            return 1
        fi
    fi
}

build_bundle() {
    local bundle=$1 bundle_id=$2 configuration=$3 version=$4 universal=$5
    local app_name binary bin_dir
    app_name=$(basename "$bundle" .app)
    local build_args=(-c "$configuration" --product ByteLifeApp --disable-netrc --disable-keychain)
    if [[ "$universal" == true ]]; then
        build_args+=(--arch arm64 --arch x86_64)
    fi
    echo "==> Building $app_name $version ($configuration)"
    swift build "${build_args[@]}"
    bin_dir=$(swift build "${build_args[@]}" --show-bin-path) || {
        echo "error: SwiftPM could not locate the build output for $app_name." >&2
        return 1
    }
    binary="$bin_dir/ByteLifeApp"
    if [[ ! -x "$binary" ]]; then
        echo "error: swift build did not produce $binary." >&2
        return 1
    fi

    mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
    cp "$binary" "$bundle/Contents/MacOS/ByteLifeApp"
    cp "$REPO_ROOT/assets/AppIcon.icns" "$bundle/Contents/Resources/AppIcon.icns"
    cat > "$bundle/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key>
    <string>${bundle_id}</string>
    <key>CFBundleName</key>
    <string>${app_name}</string>
    <key>CFBundleExecutable</key>
    <string>ByteLifeApp</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon.icns</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>CFBundleShortVersionString</key>
    <string>${version}</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>ByteLife counts how many Bluetooth peripherals connect during the day. It never reads device names, addresses, or any data they carry.</string>
    <key>NSLocationUsageDescription</key>
    <string>ByteLife uses this permission to read the connected Wi-Fi name and group your daily traffic on this Mac.</string>
    <key>NSLocationWhenInUseUsageDescription</key>
    <string>ByteLife uses this permission to read the connected Wi-Fi name and group your daily traffic on this Mac.</string>
</dict>
</plist>
PLIST

    sign_bundle "$bundle" "$configuration"
}

sign_bundle() {
    local bundle=$1 configuration=$2 signer=- signing_error
    if [[ "$configuration" == debug ]]; then
        signer=${BYTELIFE_DEV_SIGN_IDENTITY:-ByteLife Local}
    fi
    if [[ "$signer" != - ]]; then
        echo "==> Signing ${bundle##*/} with $signer"
        if ! signing_error=$(codesign --force --sign "$signer" "$bundle" 2>&1); then
            if [[ -n ${BYTELIFE_DEV_SIGN_IDENTITY:-} ]]; then
                printf 'The requested signing identity failed.\n%s\n' "$signing_error" >&2
                return 1
            fi
            echo "The optional ByteLife Local identity could not sign this build. Retrying with ad hoc signing." >&2
            signer=-
        fi
    fi
    if [[ "$signer" == - ]]; then
        echo "==> Signing ${bundle##*/} ad hoc"
        codesign --force --sign - "$bundle" || return 1
    fi
    codesign --verify --strict "$bundle"
}

publish_bundle() {
    local staged=$1 destination=$2 bundle_id=$3 mode=install
    check_bundle_destination "$destination" "$bundle_id"
    if [[ -d "$destination" ]]; then
        mode=replace
    fi
    # An exchange preserves the old installation until the complete signed bundle takes its place.
    swift - "$staged" "$destination" "$mode" <<'SWIFT'
import Darwin

let args = CommandLine.arguments
let flags = args[3] == "replace" ? RENAME_SWAP : RENAME_EXCL
if renamex_np(args[1], args[2], UInt32(flags)) != 0 {
    perror("Could not install the app bundle")
    exit(1)
}
SWIFT
}
