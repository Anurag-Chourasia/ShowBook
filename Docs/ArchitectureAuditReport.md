# Architecture Governance Audit Report — ShowBook

**Project:** `ShowBook`<br>
**Audit Basis:** [`AGENTS.md`](../AGENTS.md) /
[`.agents/rules/architecture-governance.md`](../.agents/rules/architecture-governance.md)<br>
**Target Audited:** `ShowBook` Host Application (`ShowBook/**`, `.swiftlint.yml`, `Scripts/**`,
`.github/workflows/ci.yml`)<br>
**Overall Compliance Status:** **100% Compliant (Verified across M3 `iOS-108` & M5 `iOS-111`)**

---

## 1. Executive Summary Matrix

| Governance Rule / Section | Status | Summary of Resolution |
| :--- | :---: | :--- |
| **§1 & §4.1 Clean Architecture Layer Isolation** | Pass | Strict four-tier folder hierarchy (`App/`, `Domain/`, `Data/`, `Presentation/`); pure business entities, repository protocols, and UseCases isolated in `Domain/`. |
| **§1 & §4.1 Composition Root & DI** | Pass | Clean `AppDI` & `AppDI+Factories` composition root assembling concrete Data repositories and wiring them to Domain UseCases and ViewModels. |
| **§2, §3.1, §3.2 KeyPath-Driven Ergonomics** | Pass | 100% of Views interact with `DesignTokensKit` (`1.27.0`) and `LocalizationKit` (`0.12.0`) via Swift KeyPaths (`\.property`). |
| **§3.1 & §4.2 Zero Raw Strings Rule** | Pass | Zero user-facing string literals in Views or ViewModels; all strings registered in `LocalizationKit`. |
| **§3.2 & §4.2 Zero Magic Numbers / Radii / Colors** | Pass | Zero magic layout constants; all padding, spacing, geometry, radii, and colors use `DesignTokensKit` KeyPaths. |
| **§3.3 & §4.2 AuthKit Boundary & Zero Leakage** | Pass | `AuthKit` (`0.27.1`) protocol boundary with `AuthKitSupabase` confined to `AppDI.swift`; Supabase configuration resolved via `Config.xcconfig`; Guideline 5.1.1(v) account deletion supported. |
| **§3.4 & §4.2 Zero In-House Duplicate UI** | Pass | Uses `UIComponentsKit` (`1.13.0`) atomic elements and `AuthKitUI.UserSettingsSheet` wrapped by `ShowBookUserSettingsSheet`. |
| **§3.5 & §4.2 Zero Ad-Hoc Network Calls** | Pass | All HTTP networking routed through `CommonNetworkingKit` (`2.1.0`) via Data layer repositories and `AppNetworking`. |
| **§3.6 `FoundationKit` Infrastructure Mandate** | Pass | Structured logging (`UnifiedLogger`), byte count formatting, and `AppClock` / `SystemClock` routed through `FoundationKit` (`0.3.0`). |
| **§3.8 `DeveloperProfileKit` Release Isolation** | Pass | `DeveloperSettingsView`, `ShowcaseBadgeView`, and diagnostic tools guarded under `#if DEBUG` and verified absent from Release binaries. |
| **§4.3 Component Sizing Budgets** | Pass | `EditionDetailsView` (`56` lines) + `EditionDetailsViewModel` (`38` lines) extracted; `UserViewModel` split (`76` + `138` lines). `check_architecture_metrics.py --strict` reports 0 violations. |
| **§5.1–5.3 SwiftLint & CI Quality Gates** | Pass | `bash Scripts/lint.sh` passes with 0 violations; all simulator lanes (`141` fast, `31` smoke, `8` snapshots, `5` perf, `22` integration) pass. |

---

## 2. Layer Architecture Breakdown

### 2.1. Domain Layer (`ShowBook/Domain/`)
- **Entities**: Pure Swift `Sendable` immutable models (`BookDetailsEntities.swift`, `BookDetailsError.swift`,
  `CountryModel.swift`, `DiscoverEntities.swift`, `LibraryEdition.swift`, `Models.swift`).
- **Repository Protocols**: `BookDetailsRepositoryProtocol.swift`, `BookmarkRepositoryProtocol.swift`,
  `BookSearchRepositoryProtocol.swift`, `DiscoverRepositoryProtocol.swift`, `UserPreferenceRepositoryProtocol.swift`.
- **UseCases**: Single-responsibility callable business actions:
  - `FetchBookDetailsUseCase.swift`
  - `FetchBookEditionsUseCase.swift`
  - `FetchBookEditionUseCase.swift`
  - `FetchBookmarksUseCase.swift`
  - `FetchDiscoverCategoryUseCase.swift`
  - `SearchBooksUseCase.swift`
  - `ToggleBookmarkUseCase.swift`
- **Zero UI Imports**: Pure `Foundation` only.

### 2.2. Data Layer (`ShowBook/Data/`)
- Concrete repository implementations coordinating cache, networking, and Core Data persistence
  (`ShowBookV1`–`ShowBookV7.xcdatamodel`):
  - `BookSearchRepositoryImpl.swift`, `BookmarkRepositoryImpl.swift`, `UserPreferenceRepositoryImpl.swift`
  - `BookCatalogCache.swift`, `BookDetailsService.swift`, `DiscoverService.swift`, `NetworkClass.swift`,
    `NetworkMonitor.swift`
  - `Persistence.swift`, `Persistence+BookQueries.swift`, `Persistence+Books.swift`, `Persistence+Configuration.swift`,
    `Persistence+Country.swift`, `Persistence+Migration.swift`, `Persistence+Protocols.swift`

### 2.3. Presentation Layer (`ShowBook/Presentation/`)
- **Screens**: `DashboardView.swift`, `DiscoverView.swift`, `BookmarkView.swift`, `BookDetailsView.swift`,
  `EditionDetailsView.swift`, `LandingView.swift`, `ShowBookUserSettingsSheet.swift`.
- **ViewModels**: `DashBoardViewModel.swift`, `DiscoverViewModel.swift`, `BookmarkViewModel.swift`,
  `BookDetailsViewModel.swift`, `EditionDetailsViewModel.swift`, `UserViewModel.swift`,
  `UserViewModel+CloudAccount.swift`.
- **Atomic Components**: Reusable cards, sort bars, rating indicators, and buttons in `Presentation/Components/`
  adhering to `<= 70` lines.

### 2.4. App Layer (`ShowBook/App/`)
- Composition root & lifecycle: `AppDI.swift`, `AppDI+Factories.swift`, `BookRootViews.swift`,
  `CommonNetworkingImageDataLoading.swift`, `PerformanceSignposts.swift`, `ShowBookApp.swift`,
  `StoreLoadErrorRecoveryView.swift`.

---

## 3. Automated Quality Gate Evidence

1. **Static Analysis & Linting**:
   - `bash Scripts/lint.sh`: **0 violations**.
   - `python3 Scripts/check_architecture_metrics.py --strict`: **0 formatting violations, 0 files exceeding budget**.
   - `python3 Scripts/check_design_tokens.py`: **0 violations**.
   - `python3 Scripts/verify_pins.py`: **Pass** (`Scripts/dependencies.json` matches `Package.resolved`).
2. **Simulator Test Lanes (`iPhone 11, iOS 27.0`, Xcode 27.1)**:
   - **Fast Lane (`Scripts/test-fast.sh`)**: **141/141 passed**.
   - **UI Smoke Lane (`Scripts/test-smoke.sh`)**: **31/31 passed**.
   - **Snapshot Lane (`Scripts/test-snapshots.sh`)**: **8/8 passed**.
   - **Performance Lane (`Scripts/test-performance.sh`)**: **5/5 passed**.
   - **Integration Lane (`Scripts/test-integration.sh`)**: **22/22 passed**.
3. **Coverage Enforcement (`Scripts/check_coverage.py --governance`)**:
   - Domain & Data Coverage: **91.77%** (Required Gate: `>= 85.0%`).
   - ViewModels Coverage: **80.59%** (Required Gate: `>= 80.0%`).
4. **Release Candidate & Boundary Guards (`Scripts/release-candidate.sh`)**:
   - Unsigned `Release` build succeeds; `verify-snapshot-boundary.py` and `check_release_developer_ui.py` confirm zero
     test/stub/developer UI leaks.
