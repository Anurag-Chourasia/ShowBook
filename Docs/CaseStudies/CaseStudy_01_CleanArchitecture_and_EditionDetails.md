# Case Study 01: Clean Architecture Refactor, `EditionDetails` Extraction, and `UserViewModel` Decomposition

**Scope**: `ShowBook` (`ShowBook/App/`, `ShowBook/Domain/`, `ShowBook/Data/`, `ShowBook/Presentation/`)<br>
**Tickets**: `iOS-108`

---

## 1. Engineering Problem
Before `iOS-108`, ShowBook carried two structural hotspots typical of organically grown SwiftUI apps:
1. **Coupled Edition Inspection**: Edition detail loading and formatting lived directly inside
   [`ShowBook/Presentation/Screens/BookDetails/BookDetailsView.swift`](../../ShowBook/Presentation/Screens/BookDetails/BookDetailsView.swift)
   without a dedicated ViewModel or Domain UseCase seam.
2. **Oversized Identity & Settings Types**: Account state, legacy local login checks, and `AuthKit` cloud-account
   bridging were consolidated into a single `UserViewModel` alongside bespoke user settings views, pushing file lengths
   and SwiftUI type-checker complexity beyond maintainable sizing budgets.

---

## 2. Architectural Solution

### 2.1 Vertical Slice for Edition Details
The edition detail flow was separated into clean, testable layers:
- **Domain UseCase**:
  [`FetchBookEditionUseCase`](../../ShowBook/Domain/UseCases/BookDetails/FetchBookEditionUseCase.swift) implements
  `FetchBookEditionUseCaseProtocol`, delegating to
  [`BookDetailsRepositoryProtocol`](../../ShowBook/Domain/Repositories/BookDetailsRepositoryProtocol.swift).
- **Presentation ViewModel (38 lines)**:
  [`EditionDetailsViewModel`](../../ShowBook/Presentation/ViewModels/EditionDetailsViewModel.swift)
  (`@MainActor final class`) isolates `@Published var edition`, `loading`, and `error` states, checks
  `Task.checkCancellation()`, and avoids surfacing cancellation as an error.
- **Presentation View (56 lines)**:
  [`EditionDetailsView`](../../ShowBook/Presentation/Screens/BookDetails/EditionDetailsView.swift) uses SwiftUI
  `.task(id: reload)`, KeyPath spacing (`\.sixteen`, `\.twenty`, `\.four`), KeyPath typography (`\.title`, `\.headline`,
  `\.body`), and `LocalizationKit` KeyPaths (`\.loadingEdition`, `\.editionDetailsTitle`, `\.detailsNotAvailable`).
- **Root Wiring**: [`AppDI.makeEditionDetailsViewModel(key:)`](../../ShowBook/App/AppDI+Factories.swift) constructs and
  injects the ViewModel cleanly from
  [`BookDetailsView`](../../ShowBook/Presentation/Screens/BookDetails/BookDetailsView.swift).

### 2.2 `UserViewModel` Split & `AuthKitUI` Settings Adoption
- **Core State (76 lines)**: [`UserViewModel.swift`](../../ShowBook/Presentation/ViewModels/UserViewModel.swift) retains
  observable login state (`isLoggedIn`, `currentUserUUID`, `activationError`, `cloudUser`) and `checkLoginStatus()`.
- **Cloud Account Lifecycle (138 lines)**:
  [`UserViewModel+CloudAccount.swift`](../../ShowBook/Presentation/ViewModels/UserViewModel+CloudAccount.swift) isolates
  `activateCloudAccount`, `abandonCloudActivation`, `clearCloudAccount`, profile updates, OTP reset, and password change
  closures.
- **Unified Settings Sheet (66 lines)**:
  [`ShowBookUserSettingsSheet.swift`](../../ShowBook/Presentation/Screens/UserSettings/ShowBookUserSettingsSheet.swift)
  delegates account UI to `AuthKitUI.UserSettingsSheet` while embedding `#if DEBUG` developer diagnostics cleanly.

### 2.3 Automated Enforcement
Every file across `App/`, `Domain/`, `Data/`, and `Presentation/` is continuously validated by:
- [`Scripts/check_architecture_metrics.py`](../../Scripts/check_architecture_metrics.py) (`--strict`): enforces Views
  `<= 100` lines, Components `<= 70` lines, ViewModels `<= 200` lines, UseCases `<= 50` lines, and code content `<= 120`
  chars (excluding leading indentation).
- [`Scripts/check_design_tokens.py`](../../Scripts/check_design_tokens.py): enforces 100% KeyPath design-token usage
  with zero hardcoded colors or magic layout literals.
- [`Scripts/lint.sh`](../../Scripts/lint.sh): enforces `swiftlint --strict` (pinned `0.65.1`).

---

## 3. Verified Outcomes
- **Sizing & Lint**: `python3 Scripts/check_architecture_metrics.py --strict` reported **0 violations**;
  `bash Scripts/lint.sh` reported **0 violations**.
- **Test & Coverage Impact (`iPhone 11, iOS 27.0`)**:
  - Fast Lane (`Scripts/test-fast.sh`): **141/141 passed**, Domain/Data coverage **91.77%** (gate `>= 85%`), ViewModels
    coverage **80.59%** (gate `>= 80%`).
  - UI Smoke Lane (`Scripts/test-smoke.sh`): **31/31 passed**.
  - Snapshot Lane (`Scripts/test-snapshots.sh`): **8/8 passed**.
