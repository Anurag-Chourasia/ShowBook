//
//  UserViewModel.swift
//  ShowBook
//
//  Created by Anurag Chourasia on 17/08/24.
//

import Foundation
import Combine
#if canImport(AuthKit)
import AuthKit
#endif

class UserViewModel: ObservableObject {
    @Published var isLoggedIn: Bool = false
    @Published var currentUserUUID: UUID?
    @Published var activationError: Error?
    var pendingActivation: (
        email: String,
        uuid: UUID,
        signOut: () -> Void,
        deleteAccount: (() -> Void)?,
        deleteAccountAsync: (() async -> Bool)?
    )?
    var migrateIdentity: (PersistenceController, String, UUID) throws -> Void = { controller, email, uuid in
        try controller.activateCloudIdentity(email: email, uuid: uuid)
    }
    var cloudSignOut: (() -> Void)?
    var cloudDeleteAccount: (() -> Void)?
    var cloudDeleteAccountAsync: (() async -> Bool)?
    var cloudUpdateProfile: ((_ email: String?, _ first: String?, _ last: String?, _ phone: String?) -> Void)?
    var cloudUpdateProfileAsync: (
        (_ email: String?, _ first: String?, _ last: String?, _ phone: String?) async throws -> Void
    )?
    var cloudVerifyCurrentPassword: ((String) async throws -> Void)?
    var cloudSendOTP: (() async throws -> Void)?
    var cloudChangePassword: ((String, String, String) async throws -> Void)?
    var cloudUpdatePassword: ((String) async throws -> Void)?
    var persistenceController: PersistenceController

    var currentUserEmail: String? { UserDefaults.standard.string(forKey: "LoggedInUserEmail") }

    #if canImport(AuthKit)
    @Published var cloudUser: AuthUser?
    weak var cloudSession: SessionManager?
    var authUser: AuthUser? {
        guard isLoggedIn, let uuid = currentUserUUID else { return nil }
        return cloudUser ?? AuthUser(id: uuid, email: currentUserEmail)
    }
    #endif

    init(persistenceController: PersistenceController) {
        self.persistenceController = persistenceController
        checkLoginStatus()
    }

    #if DEBUG
    convenience init() { self.init(persistenceController: PersistenceController.inMemory()) }
    #endif

    func setUpPersistenceController(controller: PersistenceController) {
        persistenceController = controller
        checkLoginStatus()
    }

    func checkLoginStatus() {
        guard pendingActivation == nil else { isLoggedIn = false; return }
        if let uuidString = UserDefaults.standard.string(forKey: "LoggedInUserUUID"),
           let uuid = UUID(uuidString: uuidString) {
            currentUserUUID = uuid
            isLoggedIn = true
            #if canImport(AuthKit)
            if cloudUser == nil {
                cloudUser = AuthUser(
                    id: uuid, email: currentUserEmail,
                    firstName: UserDefaults.standard.string(forKey: "LoggedInUserFirstName"),
                    lastName: UserDefaults.standard.string(forKey: "LoggedInUserLastName"),
                    phone: UserDefaults.standard.string(forKey: "LoggedInUserPhone")
                )
            }
            #endif
        } else {
            currentUserUUID = nil
            isLoggedIn = false
        }
    }
}
