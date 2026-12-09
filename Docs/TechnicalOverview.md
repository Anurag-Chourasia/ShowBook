# ShowBook: Product and Architecture Guide

## Product scope

ShowBook is a book discovery and reading-list app. Readers can discover
catalogue entries, inspect works and editions, bookmark books and manage an
account. The Showcase scheme uses offline fixtures.

## User journeys

### Discover and bookmark a book

```mermaid
flowchart TD
    Launch[ShowBookApp] --> DI[AppDI and persistence]
    DI --> Gate[AppLaunchView]
    Gate -->|Showcase or local mode| Local[LocalBookRoot]
    Gate -->|Auth enabled| Auth[AuthKitUI AppAuthGate]
    Auth --> Migration[Activate and migrate bookmark identity]
    Local --> Root[BookRootViews]
    Migration --> Root
    Root --> Content[ContentView]
    Content -->|Signed in| Dashboard[DashboardView]
    Content -->|Signed out| Landing[LandingView]
    Dashboard --> Search[Debounced search, filters, sort and layout]
    Search --> Discover[Discover categories]
    Dashboard --> Details[BookDetailsView]
    Discover --> Details
    Details --> Editions[Paginated editions]
    Editions --> Edition[EditionDetailsView]
    Details --> Bookmark[Bookmark action]
    Bookmark --> CoreData[Core Data store scoped to account]
```

Discover supports debounced search, category selection, sorting and grid/list
layout. A work opens its details and paginated editions; an edition view exposes
edition metadata and cover previews. Bookmarks remain isolated per account
through the Core Data persistence layer.

### Account and SSO routing

```mermaid
sequenceDiagram
    participant A as Calling host app
    participant R as ShowBook AppDeepLinkRouter
    participant K as AuthKit
    participant B as Supabase adapter
    A->>R: Open authorize URL
    R->>R: Validate caller, callback, nonce and state
    R->>K: Accept only a matching pending request
    K->>B: Authenticate through injected backend
    B-->>K: Auth result and session event
    K-->>R: Result for the pending request
    R->>A: Open validated callback URL
    R-->>A: unavailable response when auth is disabled
```

The router rejects malformed or unsolicited requests before they can alter
session state. AuthKit owns shared request/session contracts; the Supabase SDK
remains private to `AuthKitSupabase`.

### Other user-facing functionality

- Search and browse book works, filter by category, sort results and change
  catalogue layout.
- Inspect title/author details, edition lists, publication metadata and covers.
- Add/remove bookmarks; persist them locally and scope them to the active
  account identity.
- Manage profile/password, reset password, sign out and request account
  deletion through the account settings flow.
- Recover from network failures with cached catalogue state and explicit empty,
  offline and retry states.
- Open About/developer information and Debug-only showcase/diagnostic controls.

## Architecture and dependency direction

```mermaid
flowchart LR
    Entry[ShowBookApp] --> DI[AppDI composition root]
    DI --> Launch[AppLaunchView / BookRootViews]
    Launch --> Screen[SwiftUI screens]
    Screen --> VM[Screen ViewModel]
    VM --> UC[Domain use case]
    UC --> Port[Domain repository protocol]
    Port -. implemented by .-> Repo[Data repository]
    Repo --> Transport[CommonNetworkingKit]
    Repo --> Cache[Catalog cache / Core Data]
    Repo --> Mapper[DTO and persistence mapping]
    Mapper --> VM
    VM --> Screen
    DI --> Auth[AuthKit products]
    Screen --> SharedUI[Tokens / Localization / UIComponentsKit]
```

Domain contains entities, rules, use cases and repository contracts. Data owns
Open Library service adapters, caches, Core Data and repository
implementations. Presentation owns SwiftUI and ViewModels. The composition
root is the only layer that assembles concrete dependencies.

## File ownership

| Scope | Responsibility | Representative files |
| --- | --- | --- |
| App lifecycle | Entry point, launch routing and composition | `ShowBook/App/ShowBookApp.swift`, `AppDI.swift`, `AppDI+Factories.swift` |
| App routing | Local/cloud roots, deep links and auth callbacks | `ShowBook/App/BookRootViews.swift`, `AppDeepLinkRouter.swift` |
| Domain | Book, edition and user entities; contracts and use cases | `ShowBook/Domain/Entities/`, `Repositories/`, `UseCases/` |
| Catalog data | Search/discover services, HTTP clients and mapping | `ShowBook/Data/Network/`, `Repositories/BookSearchRepositoryImpl.swift` |
| Persistence | Core Data model, stores and account migration | `ShowBook/Data/Persistence/Persistence.swift`, `Persistence+Migration.swift` |
| Presentation | Dashboard, discover, details, account screens and ViewModels | `ShowBook/Presentation/` |
| Feature ViewModels | Search, discover, work and edition state/actions | `DashboardViewModel.swift`, `DiscoverViewModel.swift`, `BookDetailsViewModel.swift`, `EditionDetailsViewModel.swift` |
| Developer | Debug-only fixture/runtime controls and diagnostics | `ShowBook/Developer/` |
| Quality gates | Lint, architecture, pin, boundary and test automation | `Scripts/`, `ShowBookTests/`, `ShowBookSnapshotTests/`, `TestSupport/` |

Each file has a bounded job: a View renders and forwards intent; a ViewModel
coordinates screen state; a use case represents one application action; a
repository owns data-source coordination. Persistence schema and migrations
remain inside Data. Test fixtures and snapshots stay out of Release binaries.

## Shared package contracts

Versions are read from `Scripts/dependencies.json` and `Package.resolved`.

| Package | Responsibility in ShowBook |
| --- | --- |
| AuthKit | Auth/session contracts, events and SSO request models |
| AuthKitUI | Auth gate and account settings presentation |
| AuthKitSupabase | Supabase implementation hidden behind AuthKit |
| CommonNetworkingKit | HTTP requests, retry/status mapping and redacted logging |
| FoundationKit | Logging, clock and formatting utilities |
| DesignTokensKit | Semantic colors, spacing, type and layout tokens |
| LocalizationKit | KeyPath-localized strings and RTL-aware presentation |
| UIComponentsKit | Shared, accessible UI primitives and state views |
| DeveloperProfileKit | In-app developer support and profile links |
| SnapshotTestKit | Snapshot tests only |
| AppStubData | Debug/test catalogue fixtures only |

These packages provide reusable contracts and infrastructure. ShowBook-specific
book rules stay in the host app; no SPM owns the product's domain model.

## Verification and evidence

- Current SSO branch: focused routing tests passed 7/7; workflow
  [48075743426](https://github.com/Anurag-Chourasia/ShowBook/actions/runs/48075743426)
  passed SwiftLint and build-and-test on the reviewed head.
- Physical device: signed Debug build installed on iPhone 16
  (`00008140-001C218401DA801C`), bundle `com.anurag.demo.ShowBook`.
- Showcase media was captured on the iPhone 11 simulator on iOS 27.0. The
  screenshot shows the Welcome experience with deterministic fixture settings.

![ShowBook Showcase welcome screen](Media/showbook-showcase-iphone11-ios27.png)

[View the short Showcase recording](Media/showbook-showcase-iphone11-ios27.mp4)
