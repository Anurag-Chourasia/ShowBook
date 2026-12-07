# ShowBook Test Lanes & Execution Budgets

**Target Simulator**: `platform=iOS Simulator,name=iPhone 11,OS=27.0`<br>
**Toolchain**: Xcode 27.1 (`SWIFT_STRICT_CONCURRENCY=complete`)

---

## 1. Overview & Lane Architecture
ShowBook organizes automated verification into five test lanes plus Release Candidate validation to balance fast PR
feedback with deep regression, visual snapshot, migration, and throughput coverage.

```mermaid
flowchart LR
    PR["Pull Request"] --> Fast["Fast Lane<br/>141/141 + Coverage Gate"]
    PR --> Smoke["UI Smoke Lane<br/>31/31 Critical Journeys"]
    PR --> Snap["Snapshot Lane<br/>8/8 Visual Baselines"]
    Snap --> Main["Main / Scheduled"]
    Main --> Int["Integration Lane<br/>22/22 Migrations & Services"]
    Main --> Perf["Performance Lane<br/>5/5 Throughput Benchmarks"]
    Main --> RC["Release Candidate<br/>Unsigned Build + Boundary Guards"]
```

---

## 2. Lane Mapping & Observed Results (`iPhone 11, iOS 27.0`)

| Lane | Scope & Test Classes | Trigger | Observed Result | Budget / Threshold | Artifact Generated |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Fast Lane** | `verify_pins.py`, `check_design_tokens.py`, `test_dependencies.py`, `verify_flake_quarantine.py`, `verify-snapshot-baselines.py`, `TestSupport/run-networking-tests.py`, and 21 unit suites (`DeveloperFixtureResourceTests`, `BookItemViewModelTests`, `BookDetailsTests`, `BookmarkSaveLifetimeTests`, `BookmarkButtonViewModelTests`, `TextFieldObserverTests`, `PrivacyManifestTests`, `UserViewModelTests`, `IdentityActivationRecoveryTests`, `AuthenticationFlagTests`, `DomainUseCasesTests`, `DashboardViewModelTests`, `BookmarkViewModelTests`, `PersistenceRelationshipTests`, `BookmarkUUIDMigrationTests`, `RiskBasedIsolationAndConcurrencyTests`, `DiscoverServiceTests`, `UserSettingsViewTests`, `AccessibilityJourneyTests`, `LocalizationAndRTLJourneyTests`, `IncidentRecoveryTests`) | Every PR & Push | **141/141 passed** | Domain/Data **`91.77%`** (`>= 85%`), ViewModels **`80.59%`** (`>= 80%`); `< 200s` | `ShowBookFast.xcresult` |
| **UI Smoke Lane** | `DashboardViewModelTests`, `SearchNavigationRenderingTests`, `AccessibilityJourneyTests`, `LocalizationAndRTLJourneyTests` | Every PR & Push | **31/31 passed** | `< 60s` | `ShowBookSmoke.xcresult` |
| **Snapshot Lane** | `verify-snapshot-boundary.py`, `verify-snapshot-baselines.py`, `SearchNavigationRenderingTests`, `DeveloperDiscoverRenderingTests`, `BookCatalogRenderingTests` (CI recording flags rejected) | Every PR & Push | **8/8 passed** | 0 visual regressions | `ShowBookSnapshots.xcresult` |
| **Integration Lane** | `verify-snapshot-baselines.py`, `BookmarkViewModelTests`, `PersistenceRelationshipTests`, `BookmarkUUIDMigrationTests`, `RiskBasedIsolationAndConcurrencyTests`, `DiscoverServiceTests` | Merge to `main`, Scheduled, Dispatch | **22/22 passed** | `< 60s` | `ShowBookIntegration.xcresult` |
| **Performance Lane** | `PerformanceTests` (`testBookCatalogCacheThroughput`, `testBookmarkBatchPersistenceThroughput`, `testSearchResponseDecodingThroughput`, `testBookDetailsAndEditionsDecodingThroughput`, `testSignpostIntervalsCompleteWithoutRegression`) | Merge to `main`, Scheduled, Dispatch | **5/5 passed** | `< 45s` | `ShowBookPerformance.xcresult` |

---

## 3. CLI Script Entry Points

Run any lane or static gate from repository root with `DEVELOPER_DIR="/Applications/Xcode 27.1.app/Contents/Developer"`:

- **Static Gates**:
  - `bash Scripts/lint.sh`
  - `python3 Scripts/check_architecture_metrics.py --strict`
  - `python3 Scripts/check_design_tokens.py`
  - `python3 Scripts/verify_pins.py`
- **Test Lanes**:
  - `bash Scripts/test-fast.sh`
  - `bash Scripts/test-smoke.sh`
  - `bash Scripts/test-snapshots.sh`
  - `bash Scripts/test-integration.sh`
  - `bash Scripts/test-performance.sh`
  - `bash Scripts/test-all-lanes.sh`
- **Release & Rollback**:
  - `bash Scripts/release-candidate.sh`
  - `bash Scripts/rehearse-rollback.sh HEAD~1`

---

## 4. Artifact Retention & CI Diagnostics
- All lanes capture `.xcresult` bundles under `${RUNNER_TEMP:-/tmp}` via `-resultBundlePath`.
- GitHub Actions (`.github/workflows/ci.yml`) uploads `.xcresult` bundles and any snapshot `.diff.png` artifacts under
  `showbook-test-results` using `actions/upload-artifact@v7`.
- `Scripts/test-fast.sh` enforces Domain/Data (`>= 85%`) and ViewModels (`>= 80%`) line coverage via
  `python3 Scripts/check_coverage.py "$result" --governance`.
