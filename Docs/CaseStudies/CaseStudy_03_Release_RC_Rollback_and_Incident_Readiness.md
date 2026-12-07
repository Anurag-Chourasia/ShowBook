# Case Study 03: Deterministic Release Candidate Verification, Non-Destructive Rollback, and Incident Readiness

**Scope**: `ShowBook` (`Scripts/release-candidate.sh`, `Scripts/rehearse-rollback.sh`,
`Docs/Runbooks/IncidentRunbook.md`, `ShowBookTests/IncidentRecoveryTests.swift`)<br>
**Tickets**: `iOS-111` (`IOS-29`, `IOS-30`, `IOS-31`)

---

## 1. Engineering Problem
Production readiness requires verifying three operational guarantees before any release cut:
1. **Zero Debug/Test Leakage in Release**: Showcase stubs (`AppStubData` / `ShowcaseStubProtocol`),
   `DeveloperSettingsView`, `SnapshotTestKit`, and `XCTest` symbols must never compile or link into a `Release` binary.
2. **Rehearsable Rollback Without Dirty-Tree Risk**: Engineers must be able to validate a rollback target commit or tag
   cleanly without mutating or losing local work.
3. **Deterministic Incident Mitigation & PII Redaction**: Network throttling (`429`), corrupted caches, Core Data load
   errors, and auth revocations must degrade safely without data loss or leaked credentials in logs.

---

## 2. Verification Pipeline & Guardrails

### 2.1 Automated Release Candidate Gate (`Scripts/release-candidate.sh`)
Running `bash Scripts/release-candidate.sh` executes a deterministic end-to-end Release audit:
1. **Integrity & Governance**: `verify_pins.py`, `verify-submodules.py`, `check_design_tokens.py`,
   `check_architecture_metrics.py --strict`, and `lint.sh`.
2. **Locked Unsigned Release Build**:
   `xcodebuild -configuration Release -destination "generic/platform=iOS Simulator" -onlyUsePackageVersionsFromResolvedFile -disableAutomaticPackageResolution CODE_SIGNING_ALLOWED=NO build`.
3. **Binary Inspection**:
   - [`Scripts/verify-snapshot-boundary.py`](../../Scripts/verify-snapshot-boundary.py) asserts `SnapshotTestKit` and
     `XCTest.framework` symbols are absent from the compiled `Release` executable.
   - [`Scripts/check_release_developer_ui.py`](../../Scripts/check_release_developer_ui.py) and
     [`Scripts/test_release_developer_ui.py`](../../Scripts/test_release_developer_ui.py) confirm `DeveloperSettingsView`,
     `DeveloperFixtures`, and `developer.*` preference keys are stripped.
4. **Provenance Manifest**: Emits `${RC_OUTPUT_DIR:-/tmp/showbook-rc}/rc-manifest.json` recording git SHA, Xcode/Swift
   versions, `dependencies.json` SHA-256, and Release binary SHA-256.

### 2.2 Non-Destructive Rollback Rehearsal (`Scripts/rehearse-rollback.sh`)
[`Scripts/rehearse-rollback.sh`](../../Scripts/rehearse-rollback.sh) resolves the target ref (`HEAD~1`, `--latest-tag`,
or `--target <ref>`), attaches a temporary detached `git worktree` under `$TMPDIR`, runs `verify_pins.py`,
`check_design_tokens.py`, `plutil -lint ShowBook.xcodeproj/project.pbxproj`, and `Package.resolved` presence checks, and
removes the temporary worktree automatically on `EXIT`.

### 2.3 Privacy-Safe Diagnostics & Verified Recovery Matrix
- **Logging Policy**: [`UnifiedLogger`](../../ShowBook/Data/Persistence/Persistence.swift) logs dynamic payloads with
  `privacy: .private`; `CommonNetworkingKit.HTTPLogger` is Debug-only and redacts `Authorization`, `Cookie`,
  `X-API-Key`, tokens, passwords, emails, URL userinfo, and fragments as `<REDACTED>`.
- **Incident Test Coverage**
  ([`ShowBookTests/IncidentRecoveryTests.swift`](../../ShowBookTests/IncidentRecoveryTests.swift)):
  - `testOfflineDiscoverFallsBackToStaleCacheAndRejectsUncachedCategory`
  - `testCorruptedSearchCacheReturnsNilWithoutCrashing`
  - `testPersistenceStoreLoadFailureDegradesGracefullyAndRecovers`
  - `testBookDetailsHandlesRateLimitServerErrorAndDiskFallback`
  - `testAuthRevocationClearsIdentityAndIsolatesBookmarks`
  - `testHTTPLoggerRedactsSensitiveHeadersQueryAndJSONBody`

---

## 3. Honest Credential & Hardware Boundaries
As recorded in [`Docs/ReleaseCandidate.md`](../ReleaseCandidate.md), Apple Distribution certificate signing,
provisioning profile selection, and App Store Connect / TestFlight upload are **credential/hardware-blocked** in
local/CI simulator environments and require an authorized macOS release host.
