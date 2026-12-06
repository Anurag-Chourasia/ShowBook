# ShowBook Performance Instrumentation & Baselines

Ticket: **IOS-28**

---

## 1. `OSSignposter` Instrumentation (`com.showbook.app` / `Performance`)

`ShowBook/App/PerformanceSignposts.swift` exposes lightweight `OSSignposter` interval helpers (`begin`, `end`, `measure`, `measureAsync`) on critical user journeys:

| Interval Name | Instrumented Path | File |
| :--- | :--- | :--- |
| `BookSearch` | Open Library search request + cache fallback | `ShowBook/Data/Repositories/BookSearchRepositoryImpl.swift` |
| `CatalogCacheWrite` | Atomic JSON serialization of search pages | `ShowBook/Data/Cache/BookCatalogCache.swift` |
| `CatalogCacheRead` | Disk cache lookup & decoding | `ShowBook/Data/Cache/BookCatalogCache.swift` |
| `CoreDataSaveBook` | Bookmark persistence write & context save | `ShowBook/Data/Persistence/Persistence.swift` |
| `CoreDataFetchBooks` | User-scoped bookmark query & entity mapping | `ShowBook/Data/Persistence/Persistence+Books.swift` |
| `BookDetailsFetch` | Work / editions / edition lookup with disk cache | `ShowBook/Data/Network/BookDetailsService.swift` |
| `DiscoverLoad` | Category catalog load with 24h TTL cache | `ShowBook/Data/Network/DiscoverService.swift` |
| `ImageLoad` | Cover artwork fetch via `CommonNetworkingKit` | `ShowBook/App/CommonNetworkingImageDataLoading.swift` |

### Capturing Traces with `xctrace`

```bash
xcrun xctrace record --template 'Time Profiler' \
  --device 'iPhone 11' \
  --launch -- /path/to/ShowBook.app
```

Filter Instruments Points of Interest by subsystem `com.showbook.app` and category `Performance` to inspect interval durations and concurrency overlap.

---

## 2. Automated Simulator Baselines (`Scripts/test-performance.sh`)

`ShowBookTests/PerformanceTests.swift` enforces repeatable XCTest `measure` benchmarks on `iPhone 11, OS=27.0` (`arm64`, Xcode 27.1):

| Benchmark | Workload | Observed Baseline (`iPhone 11, iOS 27.0`) |
| :--- | :--- | :--- |
| `testBookCatalogCacheThroughput` | Save & reload 100 `Book` records via `BookCatalogCache` | **0.002s avg** (0.338s total test) |
| `testBookmarkBatchPersistenceThroughput` | Delete, insert, save, and fetch 50 `BookEntity` rows in Core Data | **0.010s avg** (0.356s total test) |
| `testSearchResponseDecodingThroughput` | Decode 200-entry `BooksResponse` JSON payload | **0.001s avg** (0.265s total test) |
| `testBookDetailsAndEditionsDecodingThroughput` | Decode 50-entry `LibraryEditions` JSON payload | **< 0.001s avg** (~0.0001s steady state, 0.254s total test) |
| `testSignpostIntervalsCompleteWithoutRegression` | Verify sync/async `OSSignposter` intervals complete cleanly | **0.001s** |

Run locally:

```bash
export DEVELOPER_DIR="/Applications/Xcode 27.1.app/Contents/Developer"
bash Scripts/test-performance.sh
```

---

## 3. Hardware-Blocked Device Profiling

The following metrics **cannot** be measured accurately on iOS Simulator and remain **hardware-blocked** pending a provisioned physical iOS device:

- **Thermal state throttling** (`ProcessInfo.processInfo.thermalState` transitions under sustained search/image scrolling).
- **Battery & energy impact** (Xcode Energy Gauge / `MetricKit` `MXMetricPayload` power and cellular/Wi-Fi radio drain).
- **Real-device frame pacing & scroll hitches** (`CoreAnimation` / Metal display refresh timing and cold-start dyld launch latency).
