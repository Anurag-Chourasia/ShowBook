import XCTest
import SwiftUI
import UIKit
import CoreData
@testable import ShowBook
#if targetEnvironment(macCatalyst)
import AuthKit
#endif

@MainActor
final class CrossPlatformConsistencyTests: XCTestCase {
    private func render<V: View>(_ view: V, size: CGSize) -> UIImage {
        let controller = UIHostingController(rootView: view.frame(width: size.width, height: size.height))
        controller.view.bounds = CGRect(origin: .zero, size: size)
        controller.view.backgroundColor = .systemBackground
        controller.view.layoutIfNeeded()
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { _ in
            controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
        }
    }

    func testBookDetailsSnapshotsAcrossIOSIPadOSAndMacOS() {
        let persistence = PersistenceController(container: PersistenceController.createInMemoryPersistentContainer())
        let di = AppDI(persistenceController: persistence)
        let book = Book(
            title: "Clean Architecture",
            ratingsAverage: 4.8,
            ratingsCount: 1200,
            authorName: ["Robert C. Martin"],
            coverI: nil,
            image: nil,
            key: "/works/OL12345W"
        )
        persistence.saveBook(book, imageData: nil)
        persistence.updateReadingShelf(.reading, for: book)
        persistence.updateReadingNotes("SOLID chapters are gold.", for: book)

        let canvases: [(String, CGSize)] = [
            ("ios-book-details", CGSize(width: 390, height: 844)),
            ("ipados-book-details", CGSize(width: 1024, height: 768)),
            ("macos-book-details", CGSize(width: 1280, height: 800))
        ]

        for (name, size) in canvases {
            let view = NavigationStack { BookDetailsView(book: book) }
                .environment(\.appDI, di)
                .environment(\.persistenceController, persistence)
                .environment(\.managedObjectContext, persistence.container.viewContext)
            let image = render(view, size: size)
            XCTAssertEqual(image.size.width, size.width, accuracy: 1.0, name)
            XCTAssertEqual(image.size.height, size.height, accuracy: 1.0, name)
            XCTAssertNotNil(image.pngData(), "Snapshot PNG failed for \(name)")
        }
    }

    func testReadingShelfNotesAndDeepLinkConsistency() throws {
        let persistence = PersistenceController(container: PersistenceController.createInMemoryPersistentContainer())
        let book = Book(
            title: "Design Patterns",
            ratingsAverage: 4.7,
            ratingsCount: 900,
            authorName: ["Gang of Four"],
            coverI: nil,
            image: nil,
            key: "/works/OL99999W"
        )
        persistence.saveBook(book, imageData: nil)
        persistence.updateReadingShelf(.finished, for: book)
        persistence.updateReadingNotes("Re-read Strategy & Decorator.", for: book)

        let saved = try XCTUnwrap(persistence.bookExists(book))
        XCTAssertEqual(saved.readingShelf, ReadingShelf.finished.rawValue)
        XCTAssertEqual(saved.readingNotes, "Re-read Strategy & Decorator.")

        let shareURL = try XCTUnwrap(AppDeepLinkRouter.shareURL(forWorkKey: "/works/OL99999W"))
        XCTAssertEqual(shareURL.absoluteString, "showbook://work/OL99999W")
    }

    #if targetEnvironment(macCatalyst)
    func testMacCatalystOAuthAuthorizeURLConstruction() throws {
        let backend = MacCatalystOAuthAuthBackend(inner: DummyShowBookAuthBackend())
        let redirect = try XCTUnwrap(URL(string: "showbook-auth://callback"))
        let url = try XCTUnwrap(backend.authorizeURL(for: .google, redirectTo: redirect))
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        XCTAssertTrue(components.path.hasSuffix("/auth/v1/authorize"))
        XCTAssertEqual(components.queryItems?.first(where: { $0.name == "provider" })?.value, "google")
        XCTAssertEqual(
            components.queryItems?.first(where: { $0.name == "redirect_to" })?.value,
            redirect.absoluteString
        )
    }
    #endif
}

#if targetEnvironment(macCatalyst)
private final class DummyShowBookAuthBackend: AuthBackend, @unchecked Sendable {
    func signIn(email: String, password: String) async throws -> AuthUser { throw CancellationError() }
    func signUp(email: String, password: String) async throws -> Bool { false }
    func currentUser() async throws -> AuthUser? { nil }
    func refreshSession() async throws {}
    func events() async -> AsyncStream<AuthSessionEvent> { AsyncStream { $0.finish() } }
    func requestPasswordReset(email: String, redirectTo: URL) async throws {}
    func requestPasswordReset(email: String) async throws {}
    func updatePassword(_ password: String) async throws {}
    func signIn(provider: AuthProvider, redirectTo: URL) async throws -> AuthUser { throw CancellationError() }
    func handleCallback(_ url: URL) async throws -> AuthUser { throw CancellationError() }
    func signOut() async throws {}
    func deleteAccount() async throws {}
    func updateProfile(email: String?, firstName: String?, lastName: String?, phone: String?) async throws -> AuthUser {
        throw CancellationError()
    }
    func updateProfile(firstName: String?, lastName: String?, phone: String?) async throws -> AuthUser {
        throw CancellationError()
    }
    func sendPasswordResetOTP(email: String?, phone: String?) async throws {}
    func verifyPasswordResetOTP(email: String?, phone: String?, token: String) async throws {}
    func changePassword(currentPassword: String, newPassword: String, otpCode: String) async throws {}
    func changePassword(currentPassword: String, newPassword: String) async throws {}
    func verifyCurrentPassword(_ password: String) async throws {}
    func signOutGlobal() async throws {}
    func signOutOthers() async throws {}
    func signInWithSSOTicket(_ ticket: SSOHandoffTicket) async throws -> AuthUser { throw CancellationError() }
    func currentSessionSnapshot() async throws -> AuthSessionSnapshot? { nil }
    func validateSession() async throws -> AuthUser? { nil }
}
#endif
