# ADR 001: Core Data Persistence Injection, Schema Migration, and Recoverable Store Loading

## Status
Accepted

## Scope
`ShowBook` (`ShowBook/App/AppDI.swift`, `ShowBook/App/ShowBookApp.swift`, `ShowBook/Data/Persistence/`,
`ShowBook/Presentation/ViewModels/UserViewModel*`)

---

## 1. Context
ShowBook persists user-owned book bookmarks, cover image data, ratings, local account profiles, and user preferences in
Core Data (`ShowBook.xcdatamodeld`). As the codebase evolved from local email-keyed accounts to Clean Architecture with
opt-in `AuthKit` cloud identity, persistence faced four operational risks:
1. **Implicit Singleton Pollution**: Direct calls to `PersistenceController.shared` from SwiftUI views and ViewModels
   prevented isolated in-memory unit testing and masked lifecycle dependencies.
2. **Mutable Email Identity Coupling**: Legacy `BookEntity` rows scoped bookmarks by `email`. When users linked a cloud
   identity or changed email addresses, bookmarks risked becoming orphaned or leaking across accounts.
3. **Unrecoverable Launch Crashes**: Calling `fatalError` or deleting SQLite store files upon transient persistent store
   load errors destroys user data silently.
4. **Schema Evolution Continuity**: Existing user libraries created on earlier model versions (`ShowBook` through
   `ShowBookV6`) must migrate cleanly to `ShowBookV7.xcdatamodel`.

---

## 2. Decision

### 2.1 Explicit Composition Root Injection
- [`ShowBookApp`](../ShowBook/App/ShowBookApp.swift) and [`AppDI`](../ShowBook/App/AppDI.swift) inject
  `PersistenceController` into repositories (`BookmarkRepositoryImpl`, `UserPreferenceRepositoryImpl`), ViewModels
  (`UserViewModel`, `BookmarkViewModel`, `BookmarkButtonViewModel`, `BookItemViewModel`), and SwiftUI
  `EnvironmentValues` (`\.persistenceController`, `\.managedObjectContext`).
- Tests construct isolated ephemeral instances via `PersistenceController.inMemory()`
  ([`ShowBook/Data/Persistence/Persistence+Configuration.swift`](../ShowBook/Data/Persistence/Persistence+Configuration.swift)).

### 2.2 Versioned Core Data Model (`ShowBookV1`–`ShowBookV7`) & UUID Ownership
- `ShowBook.xcdatamodeld` maintains lightweight-compatible model versions from `ShowBook` through
  `ShowBookV7.xcdatamodel` (`.xccurrentversion` = `ShowBookV7.xcdatamodel`).
- `BookEntity` and `UserPreference` carry `userUUID: UUID?` and `ownerID: String?` alongside legacy `email: String?`.
- [`PersistenceController.userScopePredicate()`](../ShowBook/Data/Persistence/Persistence+Migration.swift) scopes
  queries using:
  - Authenticated UUID active:
    `userUUID == currentUUID OR ownerID ==[c] uuidString OR (userUUID == nil AND ownerID == nil AND email ==[c] email)`.
  - Legacy local mode: `email ==[c] email` (or unowned rows when no email is active).

### 2.3 Transactional Identity Activation & Rollback
- [`PersistenceController.activateCloudIdentity(email:uuid:save:)`](../ShowBook/Data/Persistence/Persistence+Migration.swift)
  runs inside a background `NSManagedObjectContext` (`performAndWait`):
  1. Rejects cross-owner hijacking (`IdentityMigrationError.conflictingOwner`) if `BookEntity` rows matching `email`
     already belong to a different `userUUID`.
  2. Migrates matching unowned bookmarks (`migrateBookmarks`) and updates `UserPreference.userUUID` / `ownerID` in a
     single atomic transaction.
  3. Calls `context.rollback()` on any error so partial migrations never commit.
- [`UserViewModel.activateCloudAccount`](../ShowBook/Presentation/ViewModels/UserViewModel+CloudAccount.swift)
  invalidates the active bookmark session (`PersistenceController.invalidateBookmarkSession()`), commits Core Data
  migration before writing `LoggedInUserUUID` / `LoggedInUserEmail` to `UserDefaults`, and supports
  `abandonCloudActivation()` and `PersistenceController.rollbackBookmarkMigration(forUUID:in:)`.

### 2.4 Non-Destructive Store Load Failure Recovery
- [`PersistenceController`](../ShowBook/Data/Persistence/Persistence.swift) records store-load failures in
  `@Published var storeLoadError: Error?` without calling `fatalError` or deleting SQLite files.
- All Core Data read/write operations guard `storeLoadError == nil`, and
  [`ShowBookApp`](../ShowBook/App/ShowBookApp.swift) presents
  [`StoreLoadErrorRecoveryView`](../ShowBook/App/StoreLoadErrorRecoveryView.swift) with a `retryLoadingStore()` action.

---

## 3. Flow Diagram

```mermaid
flowchart TD
    Launch["ShowBookApp Launch"] --> LoadStore["Load Core Data Store (ShowBookV7)"]
    LoadStore -- "storeLoadError != nil" --> Recovery["Present StoreLoadErrorRecoveryView<br/>(Preserve SQLite + Retry)"]
    LoadStore -- "Success" --> AuthCheck{"AUTHKIT_ENABLED /<br/>Auth Active?"}
    AuthCheck -- "Local Mode" --> ScopeEmail["Scope Bookmarks by Email / Legacy"]
    AuthCheck -- "Cloud Auth" --> Activate["activateCloudIdentity(email, uuid)"]
    Activate -- "Conflict / Save Error" --> Rollback["context.rollback()<br/>Keep Existing Owner Intact"]
    Activate -- "Commit" --> Publish["Publish LoggedInUserUUID +<br/>Scope by userUUID / ownerID"]
```

---

## 4. Verification & Consequences
- **Verified By**:
  - [`ShowBookTests/BookmarkViewModelTests.swift`](../ShowBookTests/BookmarkViewModelTests.swift)
    (`PersistenceRelationshipTests`, `BookmarkUUIDMigrationTests`)
  - [`ShowBookTests/UserViewModelTests.swift`](../ShowBookTests/UserViewModelTests.swift)
    (`IdentityActivationRecoveryTests`)
  - [`ShowBookTests/IncidentRecoveryTests.swift`](../ShowBookTests/IncidentRecoveryTests.swift)
    (`testPersistenceStoreLoadFailureDegradesGracefullyAndRecovers`)
  - [`ShowBookTests/PerformanceTests.swift`](../ShowBookTests/PerformanceTests.swift)
    (`testBookmarkBatchPersistenceThroughput`)
- **Positive**: Deterministic unit tests via `inMemory()`, zero data loss on store-load or migration failures, and
  strict multi-user bookmark isolation.
- **Trade-offs**: Legacy email-only rows remain local until explicitly claimed by an authenticated cloud session with
  the matching email.
