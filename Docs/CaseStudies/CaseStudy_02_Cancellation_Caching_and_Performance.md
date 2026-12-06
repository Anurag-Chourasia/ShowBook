# Case Study 02: Caller-Owned Request Cancellation, Multi-Tier Caching, and Simulator Performance Baselines

**Scope**: `ShowBook` (`ShowBook/Data/Network/`, `ShowBook/Data/Cache/`, `ShowBook/App/PerformanceSignposts.swift`,
`ShowBook/Presentation/ViewModels/DashBoardViewModel.swift`)<br>
**Tickets**: `iOS-108`, `iOS-111` (`IOS-28`)

---

## 1. Engineering Problem
Interactive book search and work/edition browsing against the Open Library API expose three client reliability hazards:
1. **Out-of-Order Search Responses**: Rapid typing or filter changes can dispatch overlapping network requests; if an
   older slow response arrives after a newer request, stale results overwrite the visible catalog.
2. **API Rate Limiting (`429`) & Offline Transitions**: Bursting `/works/...` and `/search.json` calls triggers Open
   Library `429` throttling, while subway/offline transitions break uncached browsing.
3. **Unmeasured Regression Drift**: Without deterministic throughput benchmarks and `OSSignposter` intervals, JSON
   decoding or Core Data batch writes can regress silently.

---

## 2. Technical Implementation

### 2.1 Caller-Owned Cancellation & Request Identity
- [`NetworkClass`](../../ShowBook/Data/Network/NetworkClass.swift) wraps `CommonNetworkingKit.HTTPClient` calls inside
  `Task.detached` handles (`@discardableResult func fetchBooks(...) -> Task<Void, Never>?`), checking
  `Task.checkCancellation()` before and after transport execution and mapping `CancellationError` to
  `URLError(.cancelled)`.
- [`DashboardViewModel`](../../ShowBook/Presentation/ViewModels/DashBoardViewModel.swift) tracks an active `requestTask`
  and `requestID = UUID()`; calling `cancelRequests()` or starting a new search cancels superseded tasks and ignores
  stale callbacks.
- Query encoding explicitly replaces literal `+` with `%2B` in `components.percentEncodedQuery` so form-style query
  decoders preserve `+` characters accurately.

### 2.2 Actor-Isolated Services & Multi-Tier Disk Caching
- [`BookDetailsService`](../../ShowBook/Data/Network/BookDetailsService.swift) (`actor`):
  - Enforces a **400 ms minimum spacing** between remote Open Library requests
    (`nextRequest = slot.addingTimeInterval(0.4)`).
  - Layers an in-memory TTL cache (1 hour) over atomic disk snapshots in `Caches/BookDetailsCache/`.
  - Falls back to cached disk responses when remote calls fail with `429` or `5xx`.
- [`DiscoverService`](../../ShowBook/Data/Network/DiscoverService.swift) (`actor`):
  - Maintains 24-hour TTL disk snapshots in `Caches/Discover-v2/`, namespaced per runtime environment (`live` vs
    `stub-<scenario>`) so fixture data never bleeds into live caches.
- [`BookCatalogCache`](../../ShowBook/Data/Cache/BookCatalogCache.swift):
  - Persists search responses atomically under `Caches/BookCatalogCache-v1/` and returns `nil` cleanly if a cache file is
    corrupted (`IncidentRecoveryTests.testCorruptedSearchCacheReturnsNilWithoutCrashing`).

### 2.3 `OSSignposter` Instrumentation & Simulator Benchmarks
[`ShowBook/App/PerformanceSignposts.swift`](../../ShowBook/App/PerformanceSignposts.swift) instruments 8 critical paths
(`BookSearch`, `CatalogCacheWrite`, `CatalogCacheRead`, `CoreDataSaveBook`, `CoreDataFetchBooks`, `BookDetailsFetch`,
`DiscoverLoad`, `ImageLoad`) under subsystem `com.showbook.app` / category `Performance`.

---

## 3. Verified Simulator Baselines (`iPhone 11, iOS 27.0`, Xcode 27.1)
Executed via `bash Scripts/test-performance.sh`
([`ShowBookTests/PerformanceTests.swift`](../../ShowBookTests/PerformanceTests.swift)):

| Benchmark | Workload | Observed Baseline |
| :--- | :--- | :--- |
| `testBookCatalogCacheThroughput` | Save & reload 100 `Book` records via `BookCatalogCache` | **0.002s avg** (`0.338s` total) |
| `testBookmarkBatchPersistenceThroughput` | Delete, insert, save, and fetch 50 `BookEntity` rows | **0.010s avg** (`0.356s` total) |
| `testSearchResponseDecodingThroughput` | Decode 200-entry `BooksResponse` JSON payload | **0.001s avg** (`0.265s` total) |
| `testBookDetailsAndEditionsDecodingThroughput` | Decode 50-entry `LibraryEditions` JSON payload | **< 0.001s avg** (`0.254s` total) |
| `testSignpostIntervalsCompleteWithoutRegression` | Sync & async `OSSignposter` interval completion | **0.001s** (`5/5` passed) |

### Hardware-Blocked Scope
Thermal throttling (`ProcessInfo.thermalState`), Energy Gauge / `MetricKit` battery drain, and physical display
scroll-hitch timing cannot be measured on iOS Simulator and remain explicitly flagged as hardware-blocked in
[`Docs/PerformanceBaselines.md`](../PerformanceBaselines.md).
