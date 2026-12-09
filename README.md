# ShowBook

A SwiftUI iOS book discovery application built with **Clean Architecture + MVVM**, Swift 6 strict concurrency, Core Data
schema versioning (`ShowBookV1`–`ShowBookV7`), caller-owned request cancellation, and explicit root dependency injection
(`AppDI`).

![Platform](https://img.shields.io/badge/Platform-iOS%2017.0%2B-blue)
![Swift](https://img.shields.io/badge/Swift-6-orange)
![Toolchain](https://img.shields.io/badge/Xcode-27.1-purple)
![CI](https://img.shields.io/badge/CI-Passing-brightgreen)
![Release](https://img.shields.io/badge/Release-v1.0-blueviolet)
![License](https://img.shields.io/badge/License-MIT-lightgrey)

ShowBook integrates with the Open Library API to deliver debounced catalog search, curated Discover categories,
paginated work and edition inspection, local and opt-in cloud-linked per-user bookmarks, RTL and Dynamic Type support
(`en`, `fr`, `ar`), and offline stale-cache fallback.

**Full technical guide:** [product flows, Clean Architecture + MVVM, file ownership, SPM responsibilities, SSO, and
Showcase evidence](Docs/TechnicalOverview.md).

---

## 1. Quick Demo / Showcase Launch

ShowBook ships a dedicated **`ShowBook Showcase`** Xcode scheme
(`ShowBook.xcodeproj/xcshareddata/xcschemes/ShowBook Showcase.xcscheme`) that launches directly into a credential-free
offline fixture catalog without requiring network access, Supabase credentials, or manual setup.

### Launch from Xcode
1. Open `ShowBook.xcodeproj` in **Xcode 27.1**.
2. Select the **`ShowBook Showcase`** scheme and an **iPhone 11 (iOS 27.0)** simulator.
3. Run (`Cmd+R`). The scheme passes `-Showcase`, which triggers `AppRuntime.isShowcaseLaunch` in
   [`ShowBook/Developer/AppRuntime.swift`](ShowBook/Developer/AppRuntime.swift), bypasses the debug launch gate in
   [`ShowBook/Developer/AppLaunchView.swift`](ShowBook/Developer/AppLaunchView.swift), and mounts
   [`ShowcaseBadgeView`](ShowBook/Developer/ShowcaseBadgeView.swift).

### Launch from Terminal (`iPhone 11`, `iOS 27.0`)
```bash
export DEVELOPER_DIR="/Applications/Xcode 27.1.app/Contents/Developer"

# 1. Stage offline developer fixtures from Submodules/AppStubData
bash Scripts/copy-developer-fixtures.sh

# 2. Boot the pinned simulator and build the Showcase scheme
xcrun simctl boot "iPhone 11" || true
xcrun xcodebuild build \
  -project ShowBook.xcodeproj \
  -scheme "ShowBook Showcase" \
  -destination "platform=iOS Simulator,name=iPhone 11,OS=27.0" \
  -derivedDataPath /tmp/ShowBookShowcaseDerived \
  -onlyUsePackageVersionsFromResolvedFile \
  -disableAutomaticPackageResolution \
  -scmProvider system CODE_SIGNING_ALLOWED=NO

# 3. Install and launch directly into Showcase mode
xcrun simctl install "iPhone 11" \
  /tmp/ShowBookShowcaseDerived/Build/Products/Debug-iphonesimulator/ShowBook.app
xcrun simctl launch "iPhone 11" com.anurag.demo.ShowBook -Showcase
```

### What the Showcase Tour Covers
- **Curated Search & Discover**: Instant offline book search and Discover categories backed by `ShowcaseStubProtocol`
  fixtures.
- **Work & Edition Inspection**: Navigate into `BookDetailsView` and `EditionDetailsView` with paginated editions and
  cover previews.
- **Per-Account Bookmarks**: Toggle and persist bookmarks inside Core Data (`ShowBookV7`) scoped per active user
  profile.
- **Runtime Diagnostics (Debug-Only)**: Tap the Showcase banner (`ShowcaseBadgeView`) or shake the simulator to open
  `DeveloperSettingsView` and toggle scenarios (`success`, `showcase`, `empty`, `offline`), appearance, or auth mode.

> **Release Binary Stripping Guarantee**: All Showcase hooks, `DeveloperSettingsView`, `DeveloperFixtures`, and
> `developer.*` keys are compiled under `#if DEBUG` and verified absent from Release builds by
> [`Scripts/check_release_developer_ui.py`](Scripts/check_release_developer_ui.py) and
> [`Scripts/verify-snapshot-boundary.py`](Scripts/verify-snapshot-boundary.py).

---

## 2. Architecture & Folder Structure

ShowBook enforces **Clean Architecture + MVVM** with unidirectional dependencies and a single composition root
(`AppDI`):

```mermaid
flowchart TD
    App["ShowBookApp / AppLaunchView<br/>(App Composition Root)"] --> DI["AppDI & AppDI+Factories<br/>(Explicit Dependency Wiring)"]
    DI --> Pres["Presentation Layer<br/>(Screens, Components, ViewModels)"]

    subgraph PresentationLayer ["Presentation Layer (ShowBook/Presentation/)"]
        Screens["Screens: Dashboard, Discover, BookDetails,<br/>EditionDetails, Bookmarks, UserSettings"]
        ViewModels["ViewModels: Dashboard, Discover, BookDetails,<br/>EditionDetails, Bookmark, User"]
        Components["Components: BookItem, BookmarkButton,<br/>TextFieldWithDebounce, WheelPickerView"]
    end

    subgraph DomainLayer ["Domain Layer (ShowBook/Domain/)"]
        Entities["Entities: Book, LibraryWork, LibraryEdition,<br/>DiscoverEntities, CountryModel, BookDetailsError"]
        UseCases["UseCases: SearchBooks, FetchDiscoverCategory,<br/>FetchBookDetails/Editions/Edition, Bookmarks"]
        Protocols["Repository Protocols: BookSearch, Discover,<br/>BookDetails, Bookmark, UserPreference"]
    end

    subgraph DataLayer ["Data Layer (ShowBook/Data/)"]
        Repos["Repositories: BookSearchRepositoryImpl,<br/>BookmarkRepositoryImpl, UserPreferenceRepositoryImpl"]
        Net["Network: NetworkClass, BookDetailsService,<br/>DiscoverService, NetworkMonitor"]
        Cache["Cache: BookCatalogCache (BookCatalogCache-v1)"]
        CoreData["Persistence: PersistenceController (ShowBookV7.xcdatamodel)"]
    end

    Pres --> PresentationLayer
    PresentationLayer --> DomainLayer
    Repos --> Protocols
    Net --> Protocols
    DataLayer --> DomainLayer
```

### Live Source Layout
- **`ShowBook/App/`**: Composition root and lifecycle (`ShowBookApp.swift`, `AppDI.swift`, `AppDI+Factories.swift`,
  `BookRootViews.swift`, `CommonNetworkingImageDataLoading.swift`, `PerformanceSignposts.swift`,
  `StoreLoadErrorRecoveryView.swift`).
- **`ShowBook/Domain/`**: Pure Foundation business contracts (`Entities/`, `Repositories/`, `UseCases/BookDetails/`,
  `UseCases/Bookmark/`, `UseCases/Dashboard/`, `UseCases/Discover/`). Zero UI framework imports.
- **`ShowBook/Data/`**: Concrete implementations (`Repositories/`, `Network/`, `Cache/`, `Persistence/` with
  `ShowBook.xcdatamodeld` versions `ShowBook` through `ShowBookV7`).
- **`ShowBook/Presentation/`**: SwiftUI screens, atomic components, and `@MainActor` ViewModels (`Screens/`,
  `Components/`, `ViewModels/`). Uses Swift KeyPath syntax for `DesignTokensKit` and `LocalizationKit`.
- **`ShowBook/Developer/`**: `#if DEBUG`-isolated runtime overrides, `ShowcaseBadgeView`, `DeveloperSettingsView`, and
  `AppLaunchView`.
- **`ShowBook/Configuration/`**: Build-time Supabase configuration (`Config.xcconfig`, `Secrets.xcconfig.template`,
  gitignored `Secrets.xcconfig`) resolved into `ShowBook/Info.plist` via `$(SUPABASE_URL)` and
  `$(SUPABASE_PUBLISHABLE_KEY)`.

---

## 3. Shared SPM Package Integration

ShowBook pins **9 shared Swift Packages** in [`Scripts/dependencies.json`](Scripts/dependencies.json) (plus the
`Submodules/AppStubData` test/debug fixture submodule):

| Package | Pinned Version | Integration Role | Host Ingestion Seam |
| :--- | :---: | :--- | :--- |
| **`DesignTokensKit`** | `1.27.0` | Brand palette (`.showBook`), KeyPath spacing, typography, SF Symbols | `ShowBook/App/ShowBookApp.swift`, `ShowBook/Presentation/` |
| **`UIComponentsKit`** | `1.13.0` | Composable `CatalogTile`, `SurfaceCard`, `StateMessage`, layout menus | `ShowBook/Presentation/Screens/` |
| **`AuthKit`** (`AuthKit`, `AuthKitUI`, `AuthKitSupabase`) | `0.29.1` | Session management, `AppAuthGate`, `UserSettingsSheet`, Supabase adapter | `ShowBook/App/ShowBookApp.swift`, `AppDI.swift` |
| **`FoundationKit`** | `0.3.0` | `UnifiedLogger`, `AppClock` / `SystemClock`, `ByteCountFormatterFactory` | `ShowBook/Data/`, `ShowBook/App/` |
| **`LocalizationKit`** | `0.13.0` | KeyPath-driven `ShowBookStrings` & `CommonStrings` (`en`, `fr`, `ar`) | `ShowBook/Presentation/` |
| **`CommonNetworkingKit`** (`commonnetworking`) | `2.1.0` | `HTTPClient` transport, retry/backoff, redacting `HTTPLogger` | `ShowBook/Developer/AppRuntime.swift`, `ShowBook/Data/Network/` |
| **`DeveloperProfileKit`** | `1.6.1` | Developer bio, attribution, and outbound portfolio links | `ShowBook/Developer/DeveloperSupportSectionView.swift` |
| **`SnapshotTestKit`** | `1.1.0` | Tri-mode visual regression testing (`light`, `dark`, `accessibility`) | `ShowBookTests/PortfolioSnapshot.swift` *(test target only)* |
| **`AppStubData`** | Submodule | Offline JSON fixtures (`Submodules/AppStubData`) | `Scripts/copy-developer-fixtures.sh` *(Debug/Test only)* |

---

## 4. Verified Quality Gates, Test Lanes & Baselines

All lanes are verified on `platform=iOS Simulator,name=iPhone 11,OS=27.0` using **Xcode 27.1**:

| Lane / Gate | Command | Observed Result | Threshold / Budget |
| :--- | :--- | :--- | :--- |
| **SwiftLint (Strict)** | `bash Scripts/lint.sh` | **0 violations** | 0 errors, 0 warnings |
| **Architecture Sizing** | `python3 Scripts/check_architecture_metrics.py --strict` | **0 violations** | Views `<= 100`, Components `<= 70`, VMs `<= 200`, UseCases `<= 50` |
| **Design Tokens** | `python3 Scripts/check_design_tokens.py` | **0 violations** | 100% KeyPath token compliance |
| **Dependency Pins & Submodules** | `python3 Scripts/verify_pins.py && python3 Scripts/verify-submodules.py` | **Pass** | Exact SHA match with `Scripts/dependencies.json` |
| **Fast Lane** | `bash Scripts/test-fast.sh` | **141/141 passed** | Domain/Data **`91.77%`** (`>= 85%`), ViewModels **`80.59%`** (`>= 80%`) |
| **UI Smoke Lane** | `bash Scripts/test-smoke.sh` | **31/31 passed** | Critical search, navigation, accessibility, RTL flows |
| **Snapshot Lane** | `bash Scripts/test-snapshots.sh` | **8/8 passed** | Pixel diffs against `ShowBookTests/__Snapshots__/` |
| **Performance Lane** | `bash Scripts/test-performance.sh` | **5/5 passed** | `PerformanceTests` + `OSSignposter` intervals |
| **Integration Lane** | `bash Scripts/test-integration.sh` | **22/22 passed** | Core Data migrations (`V1`–`V7`), isolation, `DiscoverService` |
| **Release Candidate** | `bash Scripts/release-candidate.sh` | **Pass** | Unsigned Simulator RC + boundary & developer-UI checks |

### Continuous Integration (`.github/workflows/ci.yml`)
```mermaid
flowchart LR
    Lint["1. SwiftLint Strict<br/>(0.65.1)"] --> Pins["2. Pins, Submodules<br/>& Design Tokens"]
    Pins --> Fast["3. Fast & Smoke Lanes<br/>(141 Fast / 31 Smoke)"]
    Fast --> Snap["4. Snapshot Lane<br/>(8 Visual Baselines)"]
    Snap --> Deep["5. Integration & Perf<br/>(Main / Scheduled)"]
    Deep --> Release["6. Release Sanitization<br/>(Boundary & Dev UI Guards)"]
```

---

## 5. Performance, Release Candidate, Rollback & Incident Readiness

- **Performance Instrumentation & Baselines**: [`Docs/PerformanceBaselines.md`](Docs/PerformanceBaselines.md) documents
  `OSSignposter` intervals (`com.showbook.app` / `Performance`) in
  [`ShowBook/App/PerformanceSignposts.swift`](ShowBook/App/PerformanceSignposts.swift) and the 5 simulator benchmarks in
  [`ShowBookTests/PerformanceTests.swift`](ShowBookTests/PerformanceTests.swift).
- **Release Candidate Pipeline**: [`Docs/ReleaseCandidate.md`](Docs/ReleaseCandidate.md) &
  [`Scripts/release-candidate.sh`](Scripts/release-candidate.sh) build an unsigned `Release` simulator binary, enforce
  [`Scripts/verify-snapshot-boundary.py`](Scripts/verify-snapshot-boundary.py) and
  [`Scripts/check_release_developer_ui.py`](Scripts/check_release_developer_ui.py), and emit `rc-manifest.json`.
- **Non-Destructive Rollback Rehearsal**: [`Scripts/rehearse-rollback.sh`](Scripts/rehearse-rollback.sh) validates prior
  commits/tags inside a detached temporary worktree without touching the active checkout.
- **Incident Response Runbook**: [`Docs/Runbooks/IncidentRunbook.md`](Docs/Runbooks/IncidentRunbook.md) documents
  privacy-safe `UnifiedLogger` / `HTTPLogger` diagnostics and recovery procedures verified by
  [`ShowBookTests/IncidentRecoveryTests.swift`](ShowBookTests/IncidentRecoveryTests.swift).

> **Hardware & Credential Boundaries**: Physical-device profiling (thermal throttling, battery/energy impact,
> real-device frame pacing) and App Store Connect distribution (Apple Distribution signing, provisioning, TestFlight
> upload) are **hardware/credential-blocked** in simulator environments and documented explicitly in
> [`Docs/PerformanceBaselines.md`](Docs/PerformanceBaselines.md) and
> [`Docs/ReleaseCandidate.md`](Docs/ReleaseCandidate.md).

---

## 6. Local Setup

### Prerequisites
- macOS with **Xcode 27.1** (`/Applications/Xcode 27.1.app/Contents/Developer`).
- Python 3.10+ on `PATH`.
- **iPhone 11** (`iOS 27.0`) Simulator runtime installed.

### Setup & Verification Commands
```bash
git clone https://github.com/Anurag-Chourasia/ShowBook.git
cd ShowBook

# Optional: copy template if supplying custom local Supabase overrides
cp ShowBook/Configuration/Secrets.xcconfig.template ShowBook/Configuration/Secrets.xcconfig

export DEVELOPER_DIR="/Applications/Xcode 27.1.app/Contents/Developer"
bash Scripts/bootstrap.sh
bash Scripts/lint.sh
python3 Scripts/check_architecture_metrics.py --strict
bash Scripts/test-all-lanes.sh
```

---

## 7. Engineering Documentation Index

- **Complete Product & Architecture Guide**: [`Docs/TechnicalOverview.md`](Docs/TechnicalOverview.md) — feature
  flows, Clean Architecture + MVVM, file scope, SPM boundaries, SSO, and Showcase evidence.
- **Architecture & Audit**: [`Docs/ArchitectureAuditReport.md`](Docs/ArchitectureAuditReport.md) |
  [`Docs/ComponentDesign.md`](Docs/ComponentDesign.md) | [`Docs/SwiftLint.md`](Docs/SwiftLint.md) |
  [`Docs/TestLanes.md`](Docs/TestLanes.md)
- **Architecture Decision Records (ADRs)**:
  - [`Docs/ADR_001_Core_Data_Persistence_and_Migration.md`](Docs/ADR_001_Core_Data_Persistence_and_Migration.md)
  - [`Docs/ADR_002_Social_Login_Distribution_Readiness.md`](Docs/ADR_002_Social_Login_Distribution_Readiness.md)
  - [`Docs/ADR_003_Backend_Environments_and_Cross_User_Authorization.md`](Docs/ADR_003_Backend_Environments_and_Cross_User_Authorization.md)
- **Engineering Case Studies**:
  - [`Docs/CaseStudies/CaseStudy_01_CleanArchitecture_and_EditionDetails.md`](Docs/CaseStudies/CaseStudy_01_CleanArchitecture_and_EditionDetails.md)
  - [`Docs/CaseStudies/CaseStudy_02_Cancellation_Caching_and_Performance.md`](Docs/CaseStudies/CaseStudy_02_Cancellation_Caching_and_Performance.md)
  - [`Docs/CaseStudies/CaseStudy_03_Release_RC_Rollback_and_Incident_Readiness.md`](Docs/CaseStudies/CaseStudy_03_Release_RC_Rollback_and_Incident_Readiness.md)
- **Identity, Privacy & Operations**: [`Docs/AuthIntegration.md`](Docs/AuthIntegration.md) |
  [`Docs/AuthBranding.md`](Docs/AuthBranding.md) | [`Docs/PrivacyInventory.md`](Docs/PrivacyInventory.md) |
  [`Docs/PerformanceBaselines.md`](Docs/PerformanceBaselines.md) |
  [`Docs/ReleaseCandidate.md`](Docs/ReleaseCandidate.md) |
  [`Docs/Runbooks/IncidentRunbook.md`](Docs/Runbooks/IncidentRunbook.md)

---

## 8. Future Roadmap

### Engineering & Release Readiness
- **App Store Distribution & Sign in with Apple (`ADR_002`, `IOS-29`, `IOS-30`)**: Provision Apple Distribution certificates, configure Sign in with Apple Services ID / `.p8` key in Supabase, and enable `AUTHKIT_ENABLED` for Release builds.
- **Core Data `V8` Migration Verification (`ADR_001`)**: Extend `PersistenceRelationshipTests` with `ShowBookV7` to `ShowBookV8` lightweight/custom migration assertions when reading-list attributes are introduced.
- **Expanded Showcase Media**: Add multi-flow recordings covering Discover, Edition Details, Bookmarks, and Cross-App SSO under `Docs/Media/`.

### Product & Feature Roadmap
- **Reading Lists & Progress Shelves**: Add *Want to Read*, *Reading*, and *Finished* shelves in Core Data with cloud sync.
- **Account-Scoped Reading Notes**: Persist personal book highlights and reading notes keyed by `currentUserUUID`.
- **Deep-Link Work Sharing**: Support `showbook://work/<id>` links to open specific editions directly from external share targets.
