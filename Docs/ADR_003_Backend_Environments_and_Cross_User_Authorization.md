# ADR 003: Backend Environment Separation, Cross-User Authorization, and Disaster Recovery

## Status
Accepted

## Scope
`AuthKit` (`0.27.1`), `ShowBook` (`ShowBook/Configuration/`, `ShowBook/App/AppDI.swift`, `ShowBook/Data/Persistence/`,
`ShowBook/Presentation/ViewModels/`)

---

## 1. Context & Objectives
When cloud authentication is enabled in ShowBook, the client and backend must enforce strict security and operational
isolation:
1. **Environment Isolation**: Development and staging sessions must never collide with production Keychain entries or
   database records.
2. **Configuration Hygiene**: Client endpoint settings must flow through `.xcconfig` build configurations rather than
   hardcoded literals in Swift source or documentation.
3. **Cross-User Authorization**: User A must never read, mutate, or delete User B's local Core Data bookmarks or remote
   Supabase rows.
4. **Token Revocation & Recovery**: Signing out or encountering revoked sessions must invalidate identity immediately
   without leaving stale bookmarks visible.
5. **Operational Readiness**: Credential rotation and disaster recovery steps must align with ShowBook's actual
   `.xcconfig` and rollback tooling.

---

## 2. Environment Architecture & `.xcconfig` Resolution

### 2.1 Build Configuration Separation
- [`ShowBook/Configuration/Config.xcconfig`](../ShowBook/Configuration/Config.xcconfig) defines `SUPABASE_URL` and
  `SUPABASE_PUBLISHABLE_KEY` and includes `#include? "Secrets.xcconfig"`.
- [`ShowBook/Configuration/Secrets.xcconfig.template`](../ShowBook/Configuration/Secrets.xcconfig.template) provides the
  local override template; `Secrets.xcconfig` is gitignored so local or CI overrides never enter version control.
- [`ShowBook/Info.plist`](../ShowBook/Info.plist) binds `$(SUPABASE_URL)` and `$(SUPABASE_PUBLISHABLE_KEY)`, verified at
  test time by `UserViewModelTests.testSupabaseConfigurationIsResolvedFromBuildConfiguration()`.

### 2.2 Multi-Environment Keychain Storage Isolation
`AuthKit` (`0.27.1`) provides `AuthEnvironment` (`.production`, `.staging`) with distinct Keychain session storage keys:
- **Production Session Key**: `com.anurag.demo.ShowBook.supabase.session`
- **Staging Session Key**: `com.anurag.demo.ShowBook.supabase.staging.session`

In `Release` builds, `AUTHKIT_ENABLED` is governed exclusively by `Info.plist` and debug environment overrides in
`ShowBook/Developer/` are excluded from compilation (`#if DEBUG`) and verified absent by
[`Scripts/check_release_developer_ui.py`](../Scripts/check_release_developer_ui.py).

---

## 3. Cross-User Authorization & Session Revocation

### 3.1 Remote PostgreSQL Row-Level Security (RLS)
Any user-owned remote Supabase tables enforce database-level Row-Level Security (`auth.uid() = user_id`) for `SELECT`,
`INSERT`, `UPDATE`, and `DELETE` across `authenticated` roles, denying unauthenticated or cross-user mutations
independently of client logic.

### 3.2 Local Core Data Isolation & Revocation Handling
- [`UserViewModel.clearCloudAccount()`](../ShowBook/Presentation/ViewModels/UserViewModel+CloudAccount.swift)
  invalidates `PersistenceController.invalidateBookmarkSession()`, clears `LoggedInUserUUID`, `LoggedInUserEmail`, and
  cached profile `UserDefaults` keys, resets `cloudUser` and `cloudSession`, and sets `isLoggedIn = false`.
- [`PersistenceController.activateCloudIdentity`](../ShowBook/Data/Persistence/Persistence+Migration.swift) rejects
  conflicting UUID ownership (`IdentityMigrationError.conflictingOwner`), preventing an email collision from reassigning
  an existing library owner.

---

## 4. Operational Runbooks

### 4.1 Publishable Key Rotation (`SUPABASE_PUBLISHABLE_KEY`)
1. Generate a replacement publishable key in the Supabase project dashboard while keeping the previous key active during
   the rollout window.
2. Update `SUPABASE_PUBLISHABLE_KEY` in
   [`ShowBook/Configuration/Config.xcconfig`](../ShowBook/Configuration/Config.xcconfig) (or CI `Secrets.xcconfig`),
   never committing `Secrets.xcconfig` or `service_role` keys.
3. Run `bash Scripts/release-candidate.sh` and `bash Scripts/test-fast.sh` (verifying
   `testSupabaseConfigurationIsResolvedFromBuildConfiguration()`).
4. Once legacy client traffic drains, revoke the deprecated publishable key in the dashboard.

### 4.2 Disaster Recovery & Rollback
- **Database Restore**: Use Supabase Point-in-Time Recovery (PITR) into a staging project first, validate row counts and
  foreign-key integrity, then promote. Clients whose sessions were created after the restore point fail token refresh
  cleanly and transition to `.unauthenticated`.
- **Client Release Rollback**: Rehearse rollback against the last known-good commit or tag via
  [`Scripts/rehearse-rollback.sh`](../Scripts/rehearse-rollback.sh) and follow
  [`Docs/Runbooks/IncidentRunbook.md`](Runbooks/IncidentRunbook.md).

---

## 5. Verification
- [`ShowBookTests/UserViewModelTests.swift`](../ShowBookTests/UserViewModelTests.swift):
  `testSupabaseConfigurationIsResolvedFromBuildConfiguration`, `testExistingLibraryOwnerIsNeverReassignedByEmail`,
  `testAbandonDelegatesSignOutWithoutDeletingLegacyData`.
- [`ShowBookTests/IncidentRecoveryTests.swift`](../ShowBookTests/IncidentRecoveryTests.swift):
  `testAuthRevocationClearsIdentityAndIsolatesBookmarks`, `testHTTPLoggerRedactsSensitiveHeadersQueryAndJSONBody`.
