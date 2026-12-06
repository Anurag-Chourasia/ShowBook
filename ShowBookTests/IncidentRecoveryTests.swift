import XCTest
import CoreData
import CommonNetworkingKit
import FoundationKit
@testable import ShowBook

private final class IncidentStubState: @unchecked Sendable {
    private let lock = NSLock()
    var statusCode = 200
    var error: Error?
    var body = "{}"
    func configure(statusCode: Int = 200, error: Error? = nil, body: String = "{}") {
        lock.lock()
        defer { lock.unlock() }
        self.statusCode = statusCode
        self.error = error
        self.body = body
    }
    func snapshot() -> (Int, Error?, String) {
        lock.lock()
        defer { lock.unlock() }
        return (statusCode, error, body)
    }
}

private final class IncidentURLProtocol: URLProtocol {
    static let state = IncidentStubState()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let (status, err, body) = Self.state.snapshot()
        if let err {
            client?.urlProtocol(self, didFailWithError: err)
            return
        }
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: status,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

private final class RedactedLogSink: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String] = []
    func append(_ entry: String) {
        lock.lock()
        defer { lock.unlock() }
        entries.append(entry)
    }
    var combined: String {
        lock.lock()
        defer { lock.unlock() }
        return entries.joined(separator: "\n")
    }
}

final class IncidentRecoveryTests: XCTestCase {
    private var tempDirectory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
        IncidentURLProtocol.state.configure()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDirectory)
        tempDirectory = nil
        try super.tearDownWithError()
    }

    private func makeEphemeralSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [IncidentURLProtocol.self]
        return URLSession(configuration: config)
    }

    func testOfflineDiscoverFallsBackToStaleCacheAndRejectsUncachedCategory() async throws {
        let session = makeEphemeralSession()
        defer { session.invalidateAndCancel() }
        let service = DiscoverService(session: session, directory: tempDirectory)

        let payload = """
        {"docs":[{"key":"/works/OL500W","title":"Resilient Design","author_name":["Ada"],"cover_i":10}]}
        """
        IncidentURLProtocol.state.configure(statusCode: 200, error: nil, body: payload)
        let fresh = try await service.load(.fiction, refresh: false)
        XCTAssertFalse(fresh.cached)
        XCTAssertEqual(fresh.books.map(\.title), ["Resilient Design"])

        IncidentURLProtocol.state.configure(error: URLError(.notConnectedToInternet))
        let stale = try await service.load(.fiction, refresh: true)
        XCTAssertTrue(stale.cached)
        XCTAssertEqual(stale.books.map(\.title), ["Resilient Design"])

        do {
            _ = try await service.load(.science, refresh: true)
            XCTFail("Uncached category must throw when offline")
        } catch {
            XCTAssertTrue(error is URLError)
        }
    }

    func testCorruptedSearchCacheReturnsNilWithoutCrashing() throws {
        let cache = BookCatalogCache(directory: tempDirectory)
        let corruptURL = tempDirectory.appendingPathComponent("search_swift_0.json")
        try Data("not-valid-json".utf8).write(to: corruptURL, options: .atomic)
        XCTAssertNil(cache.load(for: "Swift", offset: 0))

        let validBook = Book(
            title: "Swift Resilience",
            ratingsAverage: 4.7,
            ratingsCount: 12,
            authorName: ["Author"],
            coverI: 1,
            image: nil,
            key: "/works/OL1W"
        )
        cache.save(books: [validBook], for: "Swift", offset: 0)
        XCTAssertEqual(cache.load(for: "Swift", offset: 0)?.map(\.title), ["Swift Resilience"])
    }

    func testPersistenceStoreLoadFailureDegradesGracefullyAndRecovers() {
        let persistence = PersistenceController.inMemory()
        let bookmarkVM = BookmarkViewModel(persistenceController: persistence)
        let book = Book(
            title: "Fallback Book",
            ratingsAverage: 4.0,
            ratingsCount: 5,
            authorName: ["Writer"],
            coverI: nil,
            image: nil,
            key: "/works/OL2W"
        )

        persistence.simulateStoreLoadFailure(error: NSError(domain: "SQLiteCorrupt", code: 11))
        XCTAssertFalse(persistence.isStoreLoaded)
        XCTAssertTrue(persistence.fetchBooks().isEmpty)
        persistence.saveBook(book, imageData: nil)
        XCTAssertTrue(persistence.fetchBooks().isEmpty)

        bookmarkVM.loadBookmarks()
        XCTAssertTrue(bookmarkVM.showAlert)
        XCTAssertEqual(bookmarkVM.errorMessage, String(\.errorStorageUnavailable))

        persistence.clearStoreLoadFailure()
        XCTAssertTrue(persistence.isStoreLoaded)
        persistence.saveBook(book, imageData: nil)
        XCTAssertEqual(persistence.fetchBooks().map(\.title), ["Fallback Book"])
    }

    func testBookDetailsHandlesRateLimitServerErrorAndDiskFallback() async throws {
        BookDetailsService.clearDiskCache()
        defer { BookDetailsService.clearDiskCache() }

        let session = makeEphemeralSession()
        defer { session.invalidateAndCancel() }
        let service = BookDetailsService(session: session)

        IncidentURLProtocol.state.configure(statusCode: 429, error: nil, body: "rate limited")
        do {
            _ = try await service.work(key: "/works/OL4290W")
            XCTFail("Expected rateLimited error")
        } catch let error as BookDetailsError {
            guard case .rateLimited = error else {
                return XCTFail("Unexpected error: \(error)")
            }
            let message = await BookDetailsViewModel.message(error)
            XCTAssertFalse(message.isEmpty)
        }

        IncidentURLProtocol.state.configure(statusCode: 503, error: nil, body: "unavailable")
        do {
            _ = try await service.work(key: "/works/OL5030W")
            XCTFail("Expected serverError")
        } catch let error as BookDetailsError {
            guard case .serverError(let statusCode) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(statusCode, 503)
            let message = await BookDetailsViewModel.message(error)
            XCTAssertFalse(message.isEmpty)
        }

        let workBody = #"{"key":"/works/OL777W","title":"Cached Work"}"#
        IncidentURLProtocol.state.configure(statusCode: 200, error: nil, body: workBody)
        let loaded = try await service.work(key: "/works/OL777W")
        XCTAssertEqual(loaded.title, "Cached Work")

        let coldService = BookDetailsService(session: session)
        IncidentURLProtocol.state.configure(statusCode: 503, error: nil, body: "down")
        let fallback = try await coldService.work(key: "/works/OL777W")
        XCTAssertEqual(fallback.title, "Cached Work")
    }

    func testAuthRevocationClearsIdentityAndIsolatesBookmarks() {
        let persistence = PersistenceController.inMemory()
        let userVM = UserViewModel(persistenceController: persistence)
        let accountID = UUID()

        userVM.activateCloudAccount(email: "incident@example.com", uuid: accountID) {}
        XCTAssertTrue(userVM.isLoggedIn)
        let savedBook = Book(
            title: "Private Bookmark",
            ratingsAverage: nil,
            ratingsCount: nil,
            authorName: nil,
            coverI: nil,
            image: nil,
            key: "/works/OL888W"
        )
        persistence.saveBook(savedBook, imageData: nil)
        XCTAssertEqual(persistence.fetchBooks().count, 1)

        userVM.clearCloudAccount()
        XCTAssertFalse(userVM.isLoggedIn)
        XCTAssertNil(userVM.currentUserUUID)
        XCTAssertNil(userVM.currentUserEmail)
        XCTAssertTrue(persistence.fetchBooks().isEmpty)
    }

    func testHTTPLoggerRedactsSensitiveHeadersQueryAndJSONBody() async throws {
        let session = makeEphemeralSession()
        defer { session.invalidateAndCancel() }
        let sink = RedactedLogSink()
        let logger = HTTPLogger { sink.append($0) }
        let client = HTTPClient(session: session, logger: logger)

        IncidentURLProtocol.state.configure(
            statusCode: 200,
            error: nil,
            body: #"{"token":"resp-secret","ok":true}"#
        )
        var request = URLRequest(url: URL(string: "https://example.invalid/search?token=query-secret&q=swift")!)
        request.httpMethod = "POST"
        request.setValue("Bearer header-secret-jwt", forHTTPHeaderField: "Authorization")
        request.setValue("session=cookie-secret", forHTTPHeaderField: "Cookie")
        request.setValue("api-key-secret", forHTTPHeaderField: "X-API-Key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(#"{"password":"pw-secret","title":"Swift"}"#.utf8)

        let response = try await client.send(request)
        XCTAssertEqual(response.statusCode, 200)

        let logOutput = sink.combined
        XCTAssertTrue(logOutput.contains("<REDACTED>"))
        XCTAssertFalse(logOutput.contains("header-secret-jwt"))
        XCTAssertFalse(logOutput.contains("cookie-secret"))
        XCTAssertFalse(logOutput.contains("api-key-secret"))
        XCTAssertFalse(logOutput.contains("query-secret"))
        XCTAssertFalse(logOutput.contains("pw-secret"))
        XCTAssertFalse(logOutput.contains("resp-secret"))

        let appLogger: any AppLogger = UnifiedLogger(subsystem: "com.showbook.app", category: "IncidentTest")
        appLogger.log("Diagnostic smoke event", level: .info)
    }
}
