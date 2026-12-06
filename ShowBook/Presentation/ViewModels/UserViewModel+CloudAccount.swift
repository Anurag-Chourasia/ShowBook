//
//  UserViewModel+CloudAccount.swift
//  ShowBook
//

import Foundation
#if canImport(AuthKit)
import AuthKit
#endif

extension UserViewModel {
    #if canImport(AuthKit)
    func activateCloudAccount(
        user: AuthUser,
        session: SessionManager? = nil,
        signOut: @escaping () -> Void,
        deleteAccount: (() -> Void)? = nil
    ) {
        cloudUser = user
        cloudSession = session
        if let phone = user.phone { UserDefaults.standard.set(phone, forKey: "LoggedInUserPhone") }
        if let first = user.firstName { UserDefaults.standard.set(first, forKey: "LoggedInUserFirstName") }
        if let last = user.lastName { UserDefaults.standard.set(last, forKey: "LoggedInUserLastName") }
        if let session {
            cloudUpdateProfile = { [weak self, weak session] email, first, last, phone in
                Task {
                    await session?.updateProfile(email: email, firstName: first, lastName: last, phone: phone)
                    await MainActor.run {
                        if case .authenticated(let u) = session?.state {
                            self?.cloudUser = u
                        } else if let current = self?.cloudUser {
                            self?.cloudUser = AuthUser(
                                id: current.id, email: email ?? current.email,
                                firstName: first ?? current.firstName, lastName: last ?? current.lastName,
                                phone: phone ?? current.phone
                            )
                        }
                        if let phone { UserDefaults.standard.set(phone, forKey: "LoggedInUserPhone") }
                        if let first { UserDefaults.standard.set(first, forKey: "LoggedInUserFirstName") }
                        if let last { UserDefaults.standard.set(last, forKey: "LoggedInUserLastName") }
                    }
                }
            }
            cloudUpdatePassword = { [weak session] password in
                try await session?.updatePassword(password)
            }
            cloudSendOTP = { [weak session] in
                try await session?.sendPasswordResetOTP()
            }
            cloudChangePassword = { [weak session] current, new, otp in
                try await session?.changePassword(currentPassword: current, newPassword: new, otpCode: otp)
            }
        }
        activateCloudAccount(
            email: user.email ?? "", uuid: user.id, signOut: signOut, deleteAccount: deleteAccount
        )
    }
    #endif

    func activateCloudAccount(
        email: String,
        uuid: UUID,
        signOut: @escaping () -> Void,
        deleteAccount: (() -> Void)? = nil
    ) {
        PersistenceController.invalidateBookmarkSession()
        isLoggedIn = false
        activationError = nil
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        pendingActivation = (cleanEmail, uuid, signOut)
        do {
            try migrateIdentity(persistenceController, cleanEmail, uuid)
            // Publish a stable owner only after both migration steps commit.
            UserDefaults.standard.set(uuid.uuidString, forKey: "LoggedInUserUUID")
            if cleanEmail.isEmpty {
                UserDefaults.standard.removeObject(forKey: "LoggedInUserEmail")
            } else {
                UserDefaults.standard.set(cleanEmail, forKey: "LoggedInUserEmail")
            }
            currentUserUUID = uuid
            cloudSignOut = signOut
            cloudDeleteAccount = deleteAccount
            isLoggedIn = true
            pendingActivation = nil
        } catch {
            activationError = error
        }
    }

    func retryCloudActivation() {
        guard let pendingActivation else { return }
        activateCloudAccount(email: pendingActivation.email, uuid: pendingActivation.uuid,
                             signOut: pendingActivation.signOut)
    }

    func abandonCloudActivation() {
        let signOut = pendingActivation?.signOut
        pendingActivation = nil
        activationError = nil
        signOut?()
    }

    func clearCloudAccount() {
        pendingActivation = nil
        activationError = nil
        PersistenceController.invalidateBookmarkSession()
        cloudSignOut = nil
        cloudDeleteAccount = nil
        currentUserUUID = nil
        ["LoggedInUserUUID", "LoggedInUserEmail", "LoggedInUserPhone",
         "LoggedInUserFirstName", "LoggedInUserLastName"].forEach { UserDefaults.standard.removeObject(forKey: $0) }
        #if canImport(AuthKit)
        cloudUser = nil
        cloudSession = nil
        #endif
        isLoggedIn = false
    }

    func deleteAccount() {
        PersistenceController.invalidateBookmarkSession()
        cloudDeleteAccount?()
        clearCloudAccount()
    }

    func logout() {
        PersistenceController.invalidateBookmarkSession()
        let keys = ["LoggedInUserPhone", "LoggedInUserFirstName", "LoggedInUserLastName"]
        keys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
        #if canImport(AuthKit)
        cloudUser = nil
        cloudSession = nil
        #endif
        if let cloudSignOut { cloudSignOut(); return }
        currentUserUUID = nil
        ["LoggedInUserUUID", "LoggedInUserEmail"].forEach { UserDefaults.standard.removeObject(forKey: $0) }
        isLoggedIn = false
    }
}
