# ShowBook Release Candidate & Rollback Guide

Tickets: **IOS-29**, **IOS-30**

---

## 1. Automated Release Candidate Verification (`Scripts/release-candidate.sh`)

Run the full pre-release verification pipeline locally or in CI:

```bash
export DEVELOPER_DIR="/Applications/Xcode 27.1.app/Contents/Developer"
bash Scripts/release-candidate.sh
```

What `Scripts/release-candidate.sh` verifies:
1. **Dependency & Submodule Integrity**: `Scripts/verify_pins.py`, `Scripts/verify-submodules.py`.
2. **Design Token & Architecture Governance**: `Scripts/check_design_tokens.py`, `Scripts/check_architecture_metrics.py --strict`, `Scripts/lint.sh`.
3. **Deterministic Release Build**: Unsigned `Release` build for `generic/platform=iOS Simulator` using `-onlyUsePackageVersionsFromResolvedFile -disableAutomaticPackageResolution`.
4. **Release Security & Boundary Guards**:
   - `Scripts/verify-snapshot-boundary.py` confirms `SnapshotTestKit` and `XCTest.framework` are absent from the Release binary.
   - `Scripts/check_release_developer_ui.py` confirms developer UI types, `DeveloperFixtures`, and `developer.*` preference keys are excluded from the Release binary.
   - `Scripts/test_release_developer_ui.py` runs unit verification for the Release guard regexes.
5. **Artifact Manifest**: Emits `${RC_OUTPUT_DIR:-/tmp/showbook-rc}/rc-manifest.json` with git SHA, Xcode/Swift versions, `dependencies.json` SHA-256, and Release binary SHA-256.

---

## 2. Non-Destructive Rollback Rehearsal (`Scripts/rehearse-rollback.sh`)

Rehearse rolling back to a prior commit or release tag without modifying the active working tree:

```bash
bash Scripts/rehearse-rollback.sh HEAD~1
# or against a specific tag / ref:
bash Scripts/rehearse-rollback.sh --target <tag-or-sha>
```

`Scripts/rehearse-rollback.sh` creates a temporary detached `git worktree`, verifies `verify_pins.py`, `check_design_tokens.py`, `plutil -lint ShowBook.xcodeproj/project.pbxproj`, and `Package.resolved`, and removes the temporary worktree automatically on exit.

---

## 3. Credential / Hardware-Blocked Distribution Steps

The following App Store Connect & signing steps are **credential/hardware-blocked** in automated simulator environments and must be executed from a release macOS host with Apple Developer credentials:

1. **Archive with Distribution Signing**:
   - Supply an Apple Distribution certificate and App Store provisioning profile in Xcode Signing & Capabilities (or CI keychain + `-exportOptionsPlist`).
   - Run `xcodebuild archive -project ShowBook.xcodeproj -scheme ShowBook -configuration Release -destination "generic/platform=iOS" -archivePath <path>.xcarchive`.
2. **Export & TestFlight Upload**:
   - Export `.ipa` with `xcodebuild -exportArchive` and upload via `xcrun altool` / App Store Connect API key (`AuthKey_<KEY_ID>.p8`).
3. **Physical Device Smoke Verification**:
   - Install the TestFlight build on physical hardware to verify Keychain access control, Core Data upgrade from App Store production data, and `MetricKit` crash/hang reporting.
