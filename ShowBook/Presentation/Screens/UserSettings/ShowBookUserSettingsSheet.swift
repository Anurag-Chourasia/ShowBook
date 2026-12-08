import SwiftUI
import AuthKit
import AuthKitUI
import DesignTokensKit
import LocalizationKit

struct ShowBookUserSettingsSheet: View {
    @ObservedObject var userViewModel: UserViewModel
    let onDismiss: () -> Void

    var body: some View {
        UserSettingsSheet(
            session: userViewModel.cloudSession,
            user: userViewModel.authUser,
            isLoading: userViewModel.cloudSession?.isLoading ?? false,
            aboutConfiguration: UserSettingsAboutConfiguration(
                appName: String(\ShowBookStrings.appName),
                version: AppRuntime.version,
                build: AppRuntime.build,
                disclaimerTitle: String(\CommonStrings.profileDisclaimer),
                disclaimerText: String(\ShowBookStrings.profileDisclaimer),
                githubReadmeURL: URL(string: "https://github.com/Anurag-Chourasia/ShowBook#readme")
            ),
            currentAppScheme: "showbook",
            onSaveProfile: userViewModel.cloudUpdateProfile,
            onSaveProfileAsync: userViewModel.cloudUpdateProfileAsync,
            onSendOTP: userViewModel.cloudSendOTP,
            onVerifyCurrentPassword: userViewModel.cloudVerifyCurrentPassword,
            onChangePassword: userViewModel.cloudChangePassword,
            onUpdatePassword: userViewModel.cloudUpdatePassword,
            onSignOut: {
                userViewModel.logout()
                onDismiss()
            },
            onDeleteAccount: {
                Task { @MainActor in
                    if await userViewModel.deleteAccountAsync() {
                        onDismiss()
                    }
                }
            },
            onDismiss: onDismiss,
            developerContent: {
                #if DEBUG
                ShowBookDeveloperSheetView()
                #else
                EmptyView()
                #endif
            }
        )
        .tint(\.action)
    }
}

#if DEBUG
private struct ShowBookDeveloperSheetView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ShowBookDeveloperView()
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { dismiss() } label: { Image(\.close) }
                            .accessibilityLabel(\.developerCloseProfile)
                    }
                }
        }
    }
}
#endif
