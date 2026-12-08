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
    func syncCloudProfile(user: AuthUser) {
        cloudUser = user
        syncProfileDefaults(firstName: user.firstName, lastName: user.lastName, phone: user.phone)
    }

    func activateCloudAccount(
        user: AuthUser,
        session: SessionManager? = nil,
        signOut: @escaping () -> Void,
        deleteAccount: (() -> Void)? = nil,
        deleteAccountAsync: (() async -> Bool)? = nil
    ) {
        syncCloudProfile(user: user)
        cloudSession = session
        if let session {
            cloudUpdateProfileAsync = { [weak self, weak session] email, first, last, phone in
                guard let session else { return }
                let updated = try await session.saveProfile(
                    email: email, firstName: first, lastName: last, phone: phone
                )
                await MainActor.run {
                    self?.syncCloudProfile(user: updated)
                }
            }
            cloudUpdateProfile = { [weak self] email, first, last, phone in
                Task { try? await self?.cloudUpdateProfileAsync?(email, first, last, phone) }
            }
            cloudUpdatePassword = { [weak session] password in
                try await session?.updatePasswordThrowing(password)
            }
            cloudVerifyCurrentPassword = { [weak session] password in
                try await session?.verifyCurrentPassword(password)
            }
            cloudSendOTP = { [weak session] in
                if let url = AppAuthConfiguration.fromBundle()?.callbackURL {
                    try await session?.requestPasswordReset(redirectTo: url)
                } else {
                    try await session?.requestPasswordReset()
                }
            }
            cloudChangePassword = { [weak session] current, new, otp in
                try await session?.changePassword(currentPassword: current, newPassword: new, otpCode: otp)
            }
        }
        let resolvedDeleteAsync: (() async -> Bool)? = deleteAccountAsync ?? session.map { session in
            { [weak session] in
                guard let session else { return false }
                await session.deleteAccount()
                return await MainActor.run { session.state == .unauthenticated }
            }
        }
        activateCloudAccount(
            email: user.email ?? "", uuid: user.id, signOut: signOut,
            deleteAccount: deleteAccount, deleteAccountAsync: resolvedDeleteAsync
        )
    }

    private func syncProfileDefaults(firstName: String?, lastName: String?, phone: String?) {
        updateDefault(phone, forKey: "LoggedInUserPhone")
        updateDefault(firstName, forKey: "LoggedInUserFirstName")
        updateDefault(lastName, forKey: "LoggedInUserLastName")
    }

    private func updateDefault(_ value: String?, forKey key: String) {
        if let value, !value.isEmpty {
            UserDefaults.standard.set(value, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
    #endif

    func activateCloudAccount(
        email: String,
        uuid: UUID,
        signOut: @escaping () -> Void,
        deleteAccount: (() -> Void)? = nil,
        deleteAccountAsync: (() async -> Bool)? = nil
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
            cloudDeleteAccountAsync = deleteAccountAsync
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
        cloudDeleteAccountAsync = nil
        currentUserUUID = nil
        ["LoggedInUserUUID", "LoggedInUserEmail", "LoggedInUserPhone",
         "LoggedInUserFirstName", "LoggedInUserLastName"].forEach { UserDefaults.standard.removeObject(forKey: $0) }
        #if canImport(AuthKit)
        cloudUser = nil
        cloudSession = nil
        #endif
        isLoggedIn = false
    }

    @discardableResult
    @MainActor
    func deleteAccountAsync() async -> Bool {
        if let cloudDeleteAccountAsync {
            let succeeded = await cloudDeleteAccountAsync()
            if succeeded {
                clearCloudAccount()
            }
            return succeeded
        }
        PersistenceController.invalidateBookmarkSession()
        cloudDeleteAccount?()
        clearCloudAccount()
        return true
    }

    func deleteAccount() {
        if cloudDeleteAccountAsync != nil {
            Task { @MainActor [weak self] in
                _ = await self?.deleteAccountAsync()
            }
            return
        }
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
