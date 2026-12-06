#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

TARGET_REF="${1:-HEAD~1}"
if [[ "${TARGET_REF}" == "--latest-tag" ]]; then
    TARGET_REF="$(git describe --tags --abbrev=0)"
elif [[ "${TARGET_REF}" == "--target" ]]; then
    TARGET_REF="${2:?Missing target ref after --target}"
fi

RESOLVED_SHA="$(git rev-parse --verify "${TARGET_REF}^{commit}")"
TMP_WORKTREE="$(mktemp -d "${TMPDIR:-/tmp}/showbook-rollback-XXXXXX")"

cleanup() {
    git worktree remove --force "$TMP_WORKTREE" >/dev/null 2>&1 || rm -rf "$TMP_WORKTREE"
}
trap cleanup EXIT

echo "=== [ShowBook] Non-Destructive Rollback Rehearsal ==="
echo "Target ref : $TARGET_REF ($RESOLVED_SHA)"
echo "Worktree   : $TMP_WORKTREE"

git worktree add --detach --quiet "$TMP_WORKTREE" "$RESOLVED_SHA"

(
    cd "$TMP_WORKTREE"
    python3 Scripts/verify_pins.py
    python3 Scripts/check_design_tokens.py
    plutil -lint ShowBook.xcodeproj/project.pbxproj >/dev/null
    test -f ShowBook.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved
    echo "Rollback worktree checks passed at $RESOLVED_SHA"
)

echo "=== [ShowBook] Rollback Rehearsal Succeeded (working tree untouched) ==="
