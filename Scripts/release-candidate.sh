#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -z "${DEVELOPER_DIR:-}" && -d "/Applications/Xcode 27.1.app/Contents/Developer" ]]; then
    export DEVELOPER_DIR="/Applications/Xcode 27.1.app/Contents/Developer"
fi

RC_OUTPUT_DIR="${RC_OUTPUT_DIR:-/tmp/showbook-rc}"
DERIVED_DATA="${RC_DERIVED_DATA:-/tmp/ShowBookRCDerived}"
mkdir -p "$RC_OUTPUT_DIR"

echo "=== [ShowBook] Release Candidate Build & Verification ==="
python3 Scripts/verify_pins.py
python3 Scripts/verify-submodules.py
python3 Scripts/check_design_tokens.py
python3 Scripts/check_architecture_metrics.py --strict
bash Scripts/lint.sh

echo "--> Building Release configuration (unsigned simulator RC)..."
xcrun xcodebuild -project ShowBook.xcodeproj -scheme ShowBook -configuration Release \
    -destination "generic/platform=iOS Simulator" \
    -derivedDataPath "$DERIVED_DATA" \
    -onlyUsePackageVersionsFromResolvedFile -disableAutomaticPackageResolution \
    -scmProvider system SDKROOT=iphonesimulator CODE_SIGNING_ALLOWED=NO build

RELEASE_APP="$DERIVED_DATA/Build/Products/Release-iphonesimulator/ShowBook.app"
RELEASE_BINARY="$RELEASE_APP/ShowBook"

echo "--> Verifying Release boundary and developer UI exclusion..."
python3 Scripts/verify-snapshot-boundary.py "$RELEASE_BINARY"
python3 Scripts/check_release_developer_ui.py "$RELEASE_BINARY"
python3 Scripts/test_release_developer_ui.py

MANIFEST_PATH="$RC_OUTPUT_DIR/rc-manifest.json"
python3 - "$RELEASE_BINARY" "$MANIFEST_PATH" <<'PY'
import hashlib, json, subprocess, sys
from datetime import datetime, timezone
from pathlib import Path

binary = Path(sys.argv[1])
manifest_path = Path(sys.argv[2])
git_sha = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
branch = subprocess.check_output(["git", "rev-parse", "--abbrev-ref", "HEAD"], text=True).strip()
xcode_ver = subprocess.check_output(["xcrun", "xcodebuild", "-version"], text=True).strip().splitlines()
swift_ver = subprocess.check_output(["xcrun", "swiftc", "--version"], text=True).strip().splitlines()[0]
pins_sha = hashlib.sha256(Path("Scripts/dependencies.json").read_bytes()).hexdigest()
bin_sha = hashlib.sha256(binary.read_bytes()).hexdigest()

manifest = {
    "app": "ShowBook",
    "generated_at_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "git_sha": git_sha,
    "git_branch": branch,
    "xcode_version": " | ".join(xcode_ver),
    "swift_version": swift_ver,
    "dependencies_json_sha256": pins_sha,
    "release_binary_path": str(binary),
    "release_binary_sha256": bin_sha,
    "gates": {
        "verify_pins": "passed",
        "verify_submodules": "passed",
        "check_design_tokens": "passed",
        "check_architecture_metrics": "passed",
        "swiftlint": "passed",
        "verify_snapshot_boundary": "passed",
        "check_release_developer_ui": "passed",
        "test_release_developer_ui": "passed",
    },
    "distribution_signing": "blocked: Apple Distribution certificate, provisioning profile, and App Store Connect credentials required",
}
manifest_path.write_text(json.dumps(manifest, indent=2) + "\n")
print(f"Wrote RC manifest: {manifest_path}")
PY

echo "=== [ShowBook] Release Candidate Verification Succeeded ==="
