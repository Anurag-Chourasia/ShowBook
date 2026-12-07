# ShowBook Incident Response & Diagnostics Runbook

Ticket: **IOS-31**

---

## 1. Privacy-Safe Diagnostics & Logging Policy

ShowBook enforces strict PII and secret redaction across all production and debug telemetry:

| Mechanism | Layer | Guarantee |
| :--- | :--- | :--- |
| `UnifiedLogger` (`FoundationKit`) | App / Data | Logs via `os.Logger` with `privacy: .private` on all dynamic strings. |
| `HTTPLogger` (`CommonNetworkingKit`) | Network (DEBUG opt-in only) | Redacts `Authorization`, `Proxy-Authorization`, `Cookie`, `Set-Cookie`, `X-API-Key`, `token`, `access_token`, `refresh_token`, `password`, `email`, URL userinfo, fragments, and matching JSON/form keys as `<REDACTED>`. |
| `AppRuntime` (`#if DEBUG`) | Configuration | `developer.*` flags and `HTTPLogger.console` are compiled out of Release binaries (`Scripts/check_release_developer_ui.py`). |

### Collecting Safe Local Diagnostics

```bash
python3 Scripts/collect_logs_and_generate_stubs.py
```

Never attach raw `Secrets.xcconfig`, Keychain exports, or unredacted user emails/JWTs to incident tickets.

---

## 2. Incident Triage & Mitigation Matrix

### Scenario A: Open Library HTTP `429` Rate Limiting or `5xx` Outage
- **Symptoms**: Search or Book/Edition details fail with `BookDetailsError.rateLimited` / `.serverError` or `NSURLErrorDomain` errors.
- **Automated App Behavior**:
  - `BookDetailsService` and `DiscoverService` pace outbound calls (400 ms request spacing) and fall back to cached disk responses (`BookDetailsCache` / `Discover-v2`) when remote requests fail.
  - `BookSearchRepositoryImpl` falls back to `BookCatalogCache` on transport failure.
- **Operator Actions**:
  1. Verify reproduction via `IncidentRecoveryTests` (`testBookDetailsHandlesRateLimitServerErrorAndDiskFallback`, `testOfflineDiscoverFallsBackToStaleCacheAndRejectsUncachedCategory`).
  2. Confirm `User-Agent` header in `BookDetailsService` and `DiscoverService` remains intact.
  3. Communicate degraded-mode status (cached data remains readable; new uncached queries show retry prompt).

### Scenario B: Offline / Corrupted Local Cache or Core Data Store Load Failure
- **Symptoms**: `PersistenceController.storeLoadError != nil`; users see `StoreLoadErrorRecoveryView` or `errorStorageUnavailable` alert in `BookmarkView`.
- **Automated App Behavior**:
  - `PersistenceController` guards all reads/writes (`guard storeLoadError == nil`) so existing SQLite files are **never deleted or overwritten** on transient open/migration errors.
  - `BookCatalogCache.load` discards unreadable/corrupted JSON safely (`return nil`).
  - `StoreLoadErrorRecoveryView` lets users retry `PersistenceController.retryLoadingStore`.
- **Operator Actions**:
  1. Check `ShowBookV1`–`ShowBookV7` schema integrity with `PersistenceRelationshipTests` and `BookmarkUUIDMigrationTests`.
  2. Run `IncidentRecoveryTests.testPersistenceStoreLoadFailureDegradesGracefullyAndRecovers`.
  3. If a schema regression shipped, execute rollback (Section 3).

### Scenario C: Authentication Outage / Token Revocation
- **Symptoms**: Supabase Auth returns `401`/`403`, session refresh fails, or `UserViewModel` cloud activation throws `IdentityMigrationError`.
- **Automated App Behavior**:
  - `UserViewModel.clearCloudAccount()` invalidates the active bookmark session, removes `LoggedInUserUUID` / `LoggedInUserEmail` / profile keys from `UserDefaults`, clears `cloudUser` and `cloudSession`, and sets `isLoggedIn = false`.
  - `UserViewModel.abandonCloudActivation()` rolls back pending activation and delegates sign-out without altering legacy bookmarks.
- **Operator Actions**:
  1. Verify `Config.xcconfig` (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`) and Keychain/AuthKit configuration (`UserViewModelTests.testSupabaseConfigurationIsResolvedFromBuildConfiguration`).
  2. If `AuthKit` or `supabase-swift` pin regression is suspected, verify `Scripts/verify_pins.py` and `Scripts/test_dependencies.py`.

### Scenario D: Release Binary Contamination / Critical Regression
- **Trigger**: Any detection of `DeveloperSettingsView`, `DeveloperFixtures`, `SnapshotTestKit`, or `XCTest` in a Release build, or critical crash spike post-release.
- **Immediate Actions**:
  1. Halt TestFlight/App Store rollout in App Store Connect.
  2. Run `bash Scripts/release-candidate.sh` on the candidate SHA to verify binary boundaries.
  3. Rehearse and validate the last known-good tag/commit: `bash Scripts/rehearse-rollback.sh --target <last-good-sha-or-tag>`.

---

## 3. Rollback & Recovery Procedure

1. Identify the last known-good tag or merge commit on `main`.
2. Run a non-destructive rehearsal:
   ```bash
   bash Scripts/rehearse-rollback.sh --target <last-good-sha-or-tag>
   ```
3. Create a revert/hotfix branch from `main`, run `bash Scripts/release-candidate.sh` and the serialized test lanes (`bash Scripts/test-all-lanes.sh`), and submit an emergency PR for review and merge.
