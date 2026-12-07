# AuthKit Integration & Identity Architecture

`AuthKit`, `AuthKitUI`, and `AuthKitSupabase` (`0.27.1`, pinned in
[`Scripts/dependencies.json`](../Scripts/dependencies.json)) are linked to the `ShowBook` app target. `AppAuthGate` owns
authentication observation at the app root ([`ShowBook/App/ShowBookApp.swift`](../ShowBook/App/ShowBookApp.swift)), with
`AuthKitSupabase` (`SupabaseBackendFactory.make`) confined strictly to
[`ShowBook/App/AppDI.swift`](../ShowBook/App/AppDI.swift).

---

## 1. Configuration & Secret Hygiene

- Build-time Supabase endpoint values (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`) are declared in
  [`ShowBook/Configuration/Config.xcconfig`](../ShowBook/Configuration/Config.xcconfig) and resolved into
  [`ShowBook/Info.plist`](../ShowBook/Info.plist) via `$(SUPABASE_URL)` and `$(SUPABASE_PUBLISHABLE_KEY)`.
- Local developer overrides belong in gitignored `ShowBook/Configuration/Secrets.xcconfig` (copied from
  [`ShowBook/Configuration/Secrets.xcconfig.template`](../ShowBook/Configuration/Secrets.xcconfig.template)).
- No `service_role` keys, JWTs, test credentials, or raw publishable keys are embedded in source code or documentation.
- Each bundle and environment isolates Keychain sessions (`com.anurag.demo.ShowBook.supabase.session` for production;
  `.supabase.staging.session` for staging) and enforces exact callback allowlisting (`showbook-auth://auth/callback`).

---

## 2. Sign-In Flows, Providers & Guideline 4.8 Compliance

- Email/password sign-in, sign-up, and password recovery are enabled; recovery routes before normal authenticated
  content.
- `AuthGate` rejects deep-link callbacks whose scheme, host, or path differs from `AUTH_CALLBACK_URL`.
- `ShowBookUserSettingsSheet` wraps `AuthKitUI.UserSettingsSheet` to provide local-only sign-out, password reset,
  profile updates, and Guideline 5.1.1(v) account deletion.
- `AUTH_PROVIDERS` is configured as `google,github`, while Sign in with Apple remains disabled on the backend pending
  Apple Developer Team/Services/Key enrollment. Accordingly, `AUTHKIT_ENABLED` remains `<false/>` in Release
  `Info.plist` until Sign in with Apple backend credentials are provisioned or `AUTH_PROVIDERS` is restricted to
  email/password (see
  [`Docs/ADR_002_Social_Login_Distribution_Readiness.md`](ADR_002_Social_Login_Distribution_Readiness.md) and
  [`Docs/ADR_003_Backend_Environments_and_Cross_User_Authorization.md`](ADR_003_Backend_Environments_and_Cross_User_Authorization.md)).

---

## 3. Developer-First Launch & Showcase Mode

- In `#if DEBUG` builds, [`AppLaunchView`](../ShowBook/Developer/AppLaunchView.swift) opens
  [`DeveloperSettingsView`](../ShowBook/Developer/DeveloperSettingsView.swift) unless launched with `-Showcase`
  (`ShowBook Showcase` scheme), in which case it boots directly into the credential-free offline Showcase flow with
  [`ShowcaseBadgeView`](../ShowBook/Developer/ShowcaseBadgeView.swift).
- `Authentication · AuthKit` defaults off (`developer.authentication`). Toggling it off preserves stored Keychain
  session tokens while
  [`UserViewModel.clearCloudAccount()`](../ShowBook/Presentation/ViewModels/UserViewModel+CloudAccount.swift) clears
  active view-model identity so local mode never accesses cloud bookmarks.
- Release builds ignore all `developer.*` preferences and read exclusively from `Info.plist` (`AUTHKIT_ENABLED`).

---

## 4. UUID Bookmark Migration & Safe Local Account Linking

ShowBook scopes Core Data bookmarks by stable user UUIDs (`ShowBookV5` through `ShowBookV7.xcdatamodel`, documented in
[`Docs/ADR_001_Core_Data_Persistence_and_Migration.md`](ADR_001_Core_Data_Persistence_and_Migration.md)):
- **Entity Attributes**: `userUUID: UUID?` and `ownerID: String?` on `BookEntity` and `UserPreference`, preserving
  existing records from `ShowBook` through `ShowBookV6` via lightweight migration.
- **Explicit Local-Account Linking**:
  [`PersistenceController.activateCloudIdentity(email:uuid:save:)`](../ShowBook/Data/Persistence/Persistence+Migration.swift)
  claims unowned matching-email bookmarks transactionally without overwriting legacy `passwordHash` credentials or
  reassigning rows owned by a different `userUUID`.
- **Transactional Rollback**: Migration errors trigger `context.rollback()` before propagating, leaving
  `LoggedInUserUUID` unpublished until commit succeeds. Explicit rollback is available via
  `PersistenceController.rollbackBookmarkMigration(forUUID:in:)`.
- **Recoverable Store Loading**: [`PersistenceController`](../ShowBook/Data/Persistence/Persistence.swift) surfaces
  persistent store open failures via `storeLoadError` to
  [`StoreLoadErrorRecoveryView`](../ShowBook/App/StoreLoadErrorRecoveryView.swift) without deleting SQLite files or
  calling `fatalError`.
