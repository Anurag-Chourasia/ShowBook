# ADR 002: Social Login Distribution Readiness & Guideline 4.8 Compliance

## Status
Accepted

## Scope
`AuthKit` (`0.27.1`), `ShowBook` (`com.anurag.demo.ShowBook`)
**App Store Review Guideline Reference**: Guideline 4.8 ("Sign in with Apple") & Guideline 5.1.1(v)

---

## 1. Context & Problem Statement
ShowBook integrates `AuthKit` (`AuthKit`, `AuthKitUI`, `AuthKitSupabase` pinned at `0.27.1` in
[`Scripts/dependencies.json`](../Scripts/dependencies.json)) for optional cloud authentication and account management.
The authentication layer supports:
- Email and password sign-in, sign-up, and password recovery.
- OAuth social logins via Supabase Auth (Google, GitHub, and Apple).

Under **Apple App Store Review Guideline 4.8**:
> Apps that use a third-party or social login service to set up or authenticate the user's primary account must also
> offer Sign in with Apple as an equivalent option. Sign in with Apple is not required if the app exclusively uses
> first-party email/password authentication.

ShowBook must define a ship policy that prevents Guideline 4.8 rejections while maintaining full `AuthKit` boundary
isolation (`AuthKitSupabase` confined to [`ShowBook/App/AppDI.swift`](../ShowBook/App/AppDI.swift)).

---

## 2. Decision

### 2.1 Provider Ship Strategy
1. **Email / Password (Primary Universal Option)**:
   - Enabled across all environments (`email: true` on backend).
   - Exempt from Guideline 4.8 when shipped without third-party OAuth providers.
2. **Social Providers (Google & GitHub)**:
   - Configured in `ShowBook/Info.plist` under `AUTH_PROVIDERS` (`google,github`) for non-production validation and staging
     testing.
   - All OAuth credentials and client secrets remain exclusively server-side in Supabase Auth; no client secret is bundled
     in the repository.
3. **Sign in with Apple (`AuthProvider.apple`)**:
   - Fully implemented at the `AuthKit` / `AuthKitUI` UI and protocol layer.
   - Remains disabled on the backend pending Apple Developer Team ID, Services ID, Key ID, and `.p8` key provisioning.
   - `SessionManager` catches unsupported-provider HTTP 400 responses gracefully into user-facing error state without
     crashing or corrupting session state.
4. **Production Release Gating Policy**:
   - `AUTHKIT_ENABLED` in [`ShowBook/Info.plist`](../ShowBook/Info.plist) defaults to `<false/>` in Release builds
     (`AppRuntime.authenticationEnabled` reads only the Info.plist flag when `#if !DEBUG`).
   - Before enabling `AUTHKIT_ENABLED` in an App Store submission:
     - Either provision Sign in with Apple on the backend and include `apple` in `AUTH_PROVIDERS`, **or**
     - Restrict `AUTH_PROVIDERS` to empty (email/password only), maintaining full Guideline 4.8 compliance.
5. **Account Deletion (Guideline 5.1.1(v))**:
   - Integrated through `AuthKitUI.UserSettingsSheet` wrapped by
     [`ShowBookUserSettingsSheet`](../ShowBook/Presentation/Screens/UserSettings/ShowBookUserSettingsSheet.swift) and
     [`UserViewModel+CloudAccount.swift`](../ShowBook/Presentation/ViewModels/UserViewModel+CloudAccount.swift).

---

## 3. Callback URL Allowlist & Spoofing Guardrails
[`ShowBook/Info.plist`](../ShowBook/Info.plist) registers:
- **Bundle Identifier**: `com.anurag.demo.ShowBook`
- **URL Scheme**: `showbook-auth` (plus deep-link scheme `showbook`)
- **`AUTH_CALLBACK_URL`**: `showbook-auth://auth/callback`

`AppAuthConfiguration.accepts(_ url: URL)` inside `AuthKit` verifies exact scheme, host, and path parity against
`AUTH_CALLBACK_URL`, rejecting mismatched schemes, spoofed hosts, or unexpected callback paths.

---

## 4. Build-Time Configuration Without Secret Leakage
- `ShowBook/Info.plist` resolves `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` via Xcode build settings
  `$(SUPABASE_URL)` and `$(SUPABASE_PUBLISHABLE_KEY)` defined in
  [`ShowBook/Configuration/Config.xcconfig`](../ShowBook/Configuration/Config.xcconfig).
- Local overrides use gitignored `ShowBook/Configuration/Secrets.xcconfig` copied from
  [`ShowBook/Configuration/Secrets.xcconfig.template`](../ShowBook/Configuration/Secrets.xcconfig.template).
- No `service_role` keys, JWTs, or OAuth client secrets exist anywhere in the repository or compiled app bundle.

---

## 5. Verification & Consequences
- **Verified By**:
  - [`ShowBookTests/UserViewModelTests.swift`](../ShowBookTests/UserViewModelTests.swift)
    (`testAuthenticationIsOptInAndDeveloperPreferenceIsDebugOnly`,
    `testSupabaseConfigurationIsResolvedFromBuildConfiguration`)
  - [`ShowBookTests/UserSettingsViewTests.swift`](../ShowBookTests/UserSettingsViewTests.swift)
  - [`Scripts/check_release_developer_ui.py`](../Scripts/check_release_developer_ui.py)
- **Positive**: Zero risk of accidental App Store Guideline 4.8 rejection in Release builds; zero `Supabase` SDK leakage
  outside `AppDI`.
- **Negative / Trade-offs**: Enabling third-party OAuth for App Store distribution requires provisioning Sign in with
  Apple backend credentials first.
