#!/usr/bin/env bash
# Usage: scripts/publish.sh <artifact dir>   (needs TAG, COMMIT, SHA256, GITHUB_REPOSITORY, GH_TOKEN)
set -euo pipefail

dir="${1:?usage: publish.sh <artifact dir>}"
: "${TAG:?}" "${COMMIT:?}" "${SHA256:?}" "${GITHUB_REPOSITORY:?}"
zip="BattleBuddy-${TAG}.zip"
notes="$(dirname "$0")/../CHANGELOG.md"

fail() {
    echo "::error::$*" >&2
    exit 1
}

[[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "$TAG is not a vX.Y.Z tag."
[[ -s "$notes" ]] || fail "CHANGELOG.md is missing or empty."
[[ -f "$dir/$zip" && -f "$dir/$zip.sha256" ]] || fail "$dir holds no $zip with its checksum."
(cd "$dir" && echo "$SHA256  $zip" | sha256sum --check --strict -) || fail "$zip is not the zip CI validated."
(cd "$dir" && sha256sum --check --strict "$zip.sha256") || fail "$zip.sha256 does not match $zip."

# The tag may have been moved while the release waited for approval.
tagged=$(gh api "repos/$GITHUB_REPOSITORY/commits/refs/tags/$TAG" --jq .sha)
[[ "$tagged" == "$COMMIT" ]] || fail "$TAG points at $tagged, but the zip was built from $COMMIT."

latest=$(gh api --method GET "repos/$GITHUB_REPOSITORY/actions/workflows/check.yml/runs" \
    -f head_sha="$COMMIT" -f branch=main -f event=push -f per_page=100 \
    --jq '.workflow_runs | sort_by(.run_number) | last | "\(.status // "missing") \(.conclusion // "none")"')
[[ "$latest" == "completed success" ]] ||
    fail "The latest check run of main for $COMMIT is '$latest', not 'completed success'."

gh release create "$TAG" "$dir/$zip" "$dir/$zip.sha256" \
    --repo "$GITHUB_REPOSITORY" --verify-tag --title "$TAG" --notes-file "$notes"
