#!/usr/bin/env bash
# A tag push starts release.yml. The maintainer's GitHub CLI updates the tap after CI publishes.
set -euo pipefail
cd "$(dirname "$0")/.."

usage() { echo "Usage: $0 [--resume] X.Y.Z"; }
die() { echo "error: $*" >&2; exit 1; }

resume=false
case "${1:-}" in
    --help|-h) usage; exit 0 ;;
    --resume) resume=true; shift ;;
esac
[[ $# -eq 1 ]] || { usage >&2; exit 2; }
number='(0|[1-9][0-9]*)'
version_pattern="^${number}\.${number}\.${number}$"
version=$1
[[ $version =~ $version_pattern ]] || die "Use a version such as 0.11.0."
tag="v$version"
source_repo="ViGeng/byteslife"
tap_repo="ViGeng/homebrew-tap"
zip="ByteLife-$version.zip"
github_api() { gh api --hostname github.com "$@"; }

# Check both URLs because Git permits origin to fetch from one repository and push to another.
shopt -s nocasematch
origin_pattern='^(https://github\.com/|git@github\.com:|ssh://git@github\.com/)vigeng/byteslife(\.git)?/?$'
for direction in fetch push; do
    if [[ $direction == push ]]; then
        url=$(git remote get-url --push --all origin)
    else
        url=$(git remote get-url --all origin)
    fi
    [[ $url =~ $origin_pattern ]] || die "The origin $direction URL must identify $source_repo on GitHub."
done
shopt -u nocasematch

command -v gh >/dev/null || die "Install the GitHub CLI before releasing."
remote_tag_commit() {
    # Annotated tags expose a separate peeled commit. Lightweight tags have only the direct ref.
    git ls-remote --tags origin "refs/tags/$tag" "refs/tags/$tag^{}" |
        awk '$2 ~ /\^\{\}$/ { peeled = $1; next } { direct = $1 } END { print peeled ? peeled : direct }'
}
if $resume; then
    commit=$(remote_tag_commit)
    [[ -n $commit ]] || die "The remote tag $tag does not exist."
    if ! git show-ref --verify --quiet "refs/tags/$tag"; then
        git fetch --no-tags origin "refs/tags/$tag:refs/tags/$tag"
    fi
    [[ $(git rev-parse "refs/tags/$tag^{commit}") == "$commit" ]] || die "The local and remote tags disagree."
else
    [[ $(git symbolic-ref --short -q HEAD) == main ]] || die "Start a new release from main."
    worktree=$(git status --porcelain --untracked-files=normal)
    [[ -z $worktree ]] || die "Commit your intended changes before releasing."
    commit=$(git rev-parse HEAD)
    git cat-file -e "$commit:.github/workflows/release.yml" || die "The release workflow must be committed."
    if git show-ref --verify --quiet "refs/tags/$tag"; then die "$tag already exists locally. Use --resume for a pushed tag."; fi
    latest=$(git ls-remote --tags --refs origin 'refs/tags/v*' |
        awk '{ sub(/^refs\/tags\/v/, "", $2); if ($2 ~ /^[0-9]+\.[0-9]+\.[0-9]+$/) print $2 }' |
        sort -V | tail -n 1)
    [[ $latest != "$version" ]] || die "$tag already exists on GitHub. Use --resume $version."
    if [[ -n $latest && $(printf '%s\n' "$latest" "$version" | sort -V | tail -n 1) != "$version" ]]; then
        die "$tag is older than the latest remote version v$latest."
    fi
    echo "Pushing main and $tag at $commit."
    git push --atomic --no-follow-tags origin "$commit:refs/heads/main" "$commit:refs/tags/$tag"
    git -c tag.gpgSign=false tag "$tag" "$commit" || die "The push succeeded. Run $0 --resume $version to continue."
fi

echo "To continue after an interruption, run $0 --resume $version."
release_info() {
    gh release view "$tag" --repo "github.com/$source_repo" --json tagName,body,isDraft,isPrerelease \
        --jq 'select(.isDraft == false and .isPrerelease == false) |
              [.tagName, ([.body | split("\n")[] | select(startswith("<!-- bytelife-release-commit: "))] | join(" "))] | @tsv'
}
# A published release can outlive its Actions run history. CI records the built commit in its notes.
info=""
if $resume; then info=$(release_info 2>/dev/null || true); fi
if [[ -z $info ]]; then
    echo "Waiting for the GitHub build for $tag."
    run_id=""
    while true; do
        run=$(github_api --method GET "repos/$source_repo/actions/runs" -f event=push -f head_sha="$commit" -F per_page=100 \
            --jq "first(.workflow_runs[] | select(.path == \".github/workflows/release.yml\" and .display_title == \"Release $tag\") | [.id,.status,.conclusion] | @tsv) // empty")
        if [[ -n $run ]]; then
            read -r id status conclusion <<< "$run"
            if [[ $run_id != "$id" ]]; then
                run_id=$id
                echo "https://github.com/$source_repo/actions/runs/$run_id"
            fi
            if [[ $status == completed ]]; then
                [[ $conclusion == success ]] || die "The release build ended with $conclusion. Fix or rerun the build before resuming."
                break
            fi
        fi
        [[ -n $run_id || $SECONDS -lt 180 ]] || die "GitHub has not reported a tag build. Check the Actions page and resume."
        [[ $SECONDS -lt 3600 ]] || die "The build is still pending. Resume when GitHub finishes it."
        sleep 10
    done
    info=$(release_info)
fi
[[ $info == "$tag"$'\t'"<!-- bytelife-release-commit: $commit -->" ]] || die "The published release must identify $tag at $commit."
[[ $(remote_tag_commit) == "$commit" ]] || die "The remote tag changed while the release was running."

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
gh release download "$tag" --repo "github.com/$source_repo" --dir "$work" --pattern "$zip" --pattern "$zip.sha256"
digest=$(shasum -a 256 "$work/$zip" | awk '{print $1}')
printf '%s  %s\n' "$digest" "$zip" | cmp -s - "$work/$zip.sha256" || die "The ZIP does not match the published checksum."

# Use one snapshot for the content and the optimistic-lock SHA. A concurrent tap update must win or fail cleanly.
endpoint="repos/$tap_repo/contents/Casks/bytelife.rb"
snapshot=$(github_api "$endpoint" --jq '[.sha, (.content | gsub("\n"; ""))] | @tsv')
read -r blob encoded <<< "$snapshot"
printf '%s' "$encoded" | base64 -D > "$work/old.rb"
old_version=$(sed -nE 's/^  version "([^"]+)"$/\1/p' "$work/old.rb")
old_digest=$(sed -nE 's/^  sha256 "([0-9a-f]{64})"$/\1/p' "$work/old.rb")
[[ $old_version =~ $version_pattern && $old_digest =~ ^[0-9a-f]{64}$ ]] || die "The existing Homebrew cask has an unexpected format."
if [[ $old_version == "$version" ]]; then
    [[ $old_digest == "$digest" ]] || die "Homebrew already lists $version with a different checksum."
    echo "Homebrew already lists ByteLife $version with the verified checksum."
    exit 0
fi
[[ $(printf '%s\n' "$old_version" "$version" | sort -V | tail -n 1) == "$version" ]] || die "Homebrew already lists the newer version $old_version."
sed -E -e "s/^  version \"[^\"]+\"$/  version \"$version\"/" \
    -e "s/^  sha256 \"[0-9a-f]{64}\"$/  sha256 \"$digest\"/" "$work/old.rb" > "$work/new.rb"
github_api --method PUT "$endpoint" -f "sha=$blob" -f "message=bytelife $version" \
    -f "content=$(base64 < "$work/new.rb" | tr -d '\n')" >/dev/null
echo "ByteLife $version is available from GitHub Releases and Homebrew."
