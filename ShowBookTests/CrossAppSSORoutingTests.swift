import XCTest
import AuthKit
@testable import ShowBook

private final class StubSSOAuthBackend: AuthBackend, @unchecked Sendable {
    private let lock = NSLock()
    var activeUser: AuthUser?
    var deleteAccountError: Error?
    private(set) var deleteAccountCallCount = 0

    init(user: AuthUser?) {
        self.activeUser = user
    }

    func signIn(email: String, password: String) async throws -> AuthUser {
        guard let activeUser else { throw AuthBackendError.sessionRevoked }
        return activeUser
    }

    func signUp(email: String, password: String) async throws -> Bool { false }
    func currentUser() async throws -> AuthUser? { lock.withLock { activeUser } }
    func refreshSession() async throws {}
    func events() async -> AsyncStream<AuthSessionEvent> { AsyncStream { $0.finish() } }
    func requestPasswordReset(email: String, redirectTo: URL) async throws {}
    func updatePassword(_ password: String) async throws {}
    func signIn(provider: AuthProvider, redirectTo: URL) async throws -> AuthUser {
        guard let activeUser else { throw AuthBackendError.sessionRevoked }
        return activeUser
    }
    func handleCallback(_ url: URL) async throws -> AuthUser {
        guard let activeUser else { throw AuthBackendError.sessionRevoked }
        return activeUser
    }
    func signOut() async throws {
        lock.withLock { activeUser = nil }
    }
    func deleteAccount() async throws {
        let errorToThrow: Error? = lock.withLock {
            deleteAccountCallCount += 1
            return deleteAccountError
        }
        if let errorToThrow { throw errorToThrow }
        lock.withLock { activeUser = nil }
    }
}

@MainActor
final class CrossAppSSORoutingTests: XCTestCase {
    private let sampleConfig = AppAuthConfiguration(
        projectURL: URL(string: "https://example.supabase.co")!,
        publishableKey: "sb_publishable_test_key",
        callbackURL: URL(string: "showbook-auth://auth/callback")!,
        storageKey: "com.anurag.demo.ShowBook.test.session",
        appID: .showBook,
        ssoAccessGroup: "M4HZKMDG75.com.anurag.ecosystem.sso"
    )

    override func tearDown() {
        [
            "LoggedInUserUUID", "LoggedInUserEmail", "LoggedInUserPhone",
            "LoggedInUserFirstName", "LoggedInUserLastName"
        ].forEach { UserDefaults.standard.removeObject(forKey: $0) }
        super.tearDown()
    }

    func testAuthAndSSOCallbacksRouteToPendingCallbackURLAndDismissLaunchSettings() {
        let authCallback = URL(string: "showbook-auth://auth/callback#access_token=abc")!
        let ssoCallback = URL(string: "showbook-auth://sso/callback?nonce=n1&state=s1&source=mytv")!

        XCTAssertEqual(
            AppDeepLinkRouter.resolve(authCallback, authenticationEnabled: true, authConfiguration: sampleConfig),
            .authCallback(authCallback)
        )
        XCTAssertEqual(
            AppDeepLinkRouter.resolve(ssoCallback, authenticationEnabled: true, authConfiguration: sampleConfig),
            .authCallback(ssoCallback)
        )

        var enabled = false
        var showingLaunchSettings = true
        var pendingCallback: URL?
        var pendingSSO: URL?
        var openedURLs: [URL] = []

        AppDeepLinkRouter.handle(
            ssoCallback,
            authenticationEnabled: &enabled,
            showingLaunchSettings: &showingLaunchSettings,
            pendingCallbackURL: &pendingCallback,
            pendingSSORequestURL: &pendingSSO,
            runtimeAuthenticationEnabled: true,
            authConfiguration: sampleConfig,
            openURL: { openedURLs.append($0) }
        )

        XCTAssertEqual(pendingCallback, ssoCallback)
        XCTAssertNil(pendingSSO)
        XCTAssertTrue(enabled)
        XCTAssertFalse(showingLaunchSettings)
        XCTAssertTrue(openedURLs.isEmpty)
    }

    func testSSOAuthorizeRoutesWhenEnabledAndBouncesUnavailableWhenDisabled() {
        let requestURL = URL(
            string: "showbook://sso/authorize?caller=mytv&callback=mytv-auth://sso/callback&nonce=n1&state=s1"
        )!

        XCTAssertEqual(
            AppDeepLinkRouter.resolve(requestURL, authenticationEnabled: true, authConfiguration: sampleConfig),
            .ssoRequest(requestURL)
        )

        let expectedBounce = URL(
            string: "mytv-auth://sso/callback?error=unavailable&state=s1&source=showbook"
        )!
        XCTAssertEqual(
            AppDeepLinkRouter.resolve(requestURL, authenticationEnabled: false, authConfiguration: sampleConfig),
            .bounceUnavailable(expectedBounce)
        )

        var enabled = false
        var showingLaunchSettings = true
        var pendingCallback: URL?
        var pendingSSO: URL?
        var openedURLs: [URL] = []

        AppDeepLinkRouter.handle(
            requestURL,
            authenticationEnabled: &enabled,
            showingLaunchSettings: &showingLaunchSettings,
            pendingCallbackURL: &pendingCallback,
            pendingSSORequestURL: &pendingSSO,
            runtimeAuthenticationEnabled: false,
            authConfiguration: sampleConfig,
            openURL: { openedURLs.append($0) }
        )

        XCTAssertEqual(openedURLs, [expectedBounce])
        XCTAssertNil(pendingSSO)
        XCTAssertNil(pendingCallback)
        XCTAssertTrue(showingLaunchSettings)

        openedURLs.removeAll()
        AppDeepLinkRouter.handle(
            requestURL,
            authenticationEnabled: &enabled,
            showingLaunchSettings: &showingLaunchSettings,
            pendingCallbackURL: &pendingCallback,
            pendingSSORequestURL: &pendingSSO,
            runtimeAuthenticationEnabled: true,
            authConfiguration: sampleConfig,
            openURL: { openedURLs.append($0) }
        )

        XCTAssertEqual(pendingSSO, requestURL)
        XCTAssertTrue(enabled)
        XCTAssertFalse(showingLaunchSettings)
        XCTAssertTrue(openedURLs.isEmpty)
    }

    func testSSOAuthorizeRejectsInvalidCallerOrUntrustedCallback() {
        let invalidURLs = [
            "showbook://sso/authorize?caller=unknown&callback=mytv-auth://sso/callback&nonce=n1&state=s1",
            "showbook://sso/authorize?caller=showbook&callback=showbook-auth://sso/callback&nonce=n1&state=s1",
            "showbook://sso/authorize?caller=mytv&callback=https://evil.example/sso/callback&nonce=n1&state=s1",
            "showbook://sso/authorize?caller=mytv&callback=motivationdaily-auth://sso/callback&nonce=n1&state=s1",
            "showbook://sso/authorize?caller=mytv&callback=mytv-auth://sso/callback?extra=1&nonce=n1&state=s1",
            "showbook://sso/authorize?caller=mytv&callback=mytv-auth://sso/callback&nonce=&state=s1",
            "showbook://sso/authorize?caller=mytv&callback=mytv-auth://sso/callback&nonce=n1"
        ]

        for raw in invalidURLs {
            let url = URL(string: raw)!
            XCTAssertEqual(
                AppDeepLinkRouter.resolve(url, authenticationEnabled: true, authConfiguration: sampleConfig),
                .ignored,
                "Expected invalid URL to be ignored: \(raw)"
            )
        }
    }

    func testAppAuthConfigurationInfersShowBookAppIDAndBundleSSOConfiguration() {
        XCTAssertEqual(sampleConfig.appID, .showBook)
        XCTAssertEqual(sampleConfig.ssoAccessGroup, "M4HZKMDG75.com.anurag.ecosystem.sso")

        let ssoAccessGroup = Bundle.main.object(forInfoDictionaryKey: "AUTH_SSO_ACCESS_GROUP") as? String
        XCTAssertNotNil(ssoAccessGroup)
        XCTAssertTrue(ssoAccessGroup?.hasSuffix(".com.anurag.ecosystem.sso") == true)

        let queries = Bundle.main.object(forInfoDictionaryKey: "LSApplicationQueriesSchemes") as? [String]
        XCTAssertEqual(Set(queries ?? []), Set(["motivationdaily", "mytv"]))

        let urlTypes = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
        let schemes = urlTypes?.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] } ?? []
        XCTAssertTrue(schemes.contains("showbook-auth"))
        XCTAssertTrue(schemes.contains("showbook"))
    }

    func testUserViewModelDeleteAccountPreservesStateOnFailureAndClearsOnSuccess() async {
        let user = AuthUser(id: UUID(), email: "reader@showbook.example")
        let backend = StubSSOAuthBackend(user: user)
        backend.deleteAccountError = URLError(.notConnectedToInternet)

        let session = SessionManager(
            authService: AuthService(backend: backend),
            storageKey: "test.showbook.delete.\(UUID().uuidString)",
            appID: .showBook,
            ssoBroker: InMemoryCrossAppSSOStore()
        )
        await session.restoreSession()
        XCTAssertEqual(session.state, .authenticated(user))

        let viewModel = UserViewModel(persistenceController: .inMemory())
        viewModel.activateCloudAccount(user: user, session: session) {
            Task { await session.signOut() }
        }
        XCTAssertTrue(viewModel.isLoggedIn)
        XCTAssertEqual(viewModel.currentUserUUID, user.id)

        let failedResult = await viewModel.deleteAccountAsync()
        XCTAssertFalse(failedResult)
        XCTAssertEqual(backend.deleteAccountCallCount, 1)
        XCTAssertEqual(session.state, .authenticated(user))
        XCTAssertTrue(viewModel.isLoggedIn)
        XCTAssertEqual(viewModel.currentUserUUID, user.id)
        XCTAssertEqual(viewModel.currentUserEmail, "reader@showbook.example")

        backend.deleteAccountError = nil
        let succeededResult = await viewModel.deleteAccountAsync()
        XCTAssertTrue(succeededResult)
        XCTAssertEqual(backend.deleteAccountCallCount, 2)
        XCTAssertEqual(session.state, .unauthenticated)
        XCTAssertFalse(viewModel.isLoggedIn)
        XCTAssertNil(viewModel.currentUserUUID)
        XCTAssertNil(viewModel.currentUserEmail)
        XCTAssertNil(viewModel.cloudSession)
    }
}
