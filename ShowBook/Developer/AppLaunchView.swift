//
//  AppLaunchView.swift
//  ShowBook
//

import SwiftUI
import AuthKit
import DesignTokensKit
import LocalizationKit
import UIComponentsKit

struct AppLaunchView<Content: View>: View {
    let isAuthGateAvailable: Bool
    let content: (Bool, Binding<URL?>, Binding<URL?>) -> Content
    @Environment(\.openURL) private var openURL
    @State private var authenticationEnabled = AppRuntime.authenticationEnabled
    @State private var pendingCallbackURL: URL?
    @State private var pendingSSORequestURL: URL?
    @State private var pendingWorkID: String?
    #if DEBUG
    @State private var showingLaunchSettings = !AppRuntime.isShowcaseLaunch
    @State private var showingSettingsSheet = false
    @State private var configurationID = UUID()
    #endif

    init(isAuthGateAvailable: Bool = true,
         @ViewBuilder content: @escaping (Bool, Binding<URL?>, Binding<URL?>) -> Content) {
        self.isAuthGateAvailable = isAuthGateAvailable; self.content = content
    }
    init(isAuthGateAvailable: Bool = true, @ViewBuilder content: @escaping (Bool, Binding<URL?>) -> Content) {
        self.isAuthGateAvailable = isAuthGateAvailable; self.content = { enabled, url, _ in content(enabled, url) }
    }
    init(isAuthGateAvailable: Bool = true, @ViewBuilder content: @escaping (Bool) -> Content) {
        self.isAuthGateAvailable = isAuthGateAvailable; self.content = { enabled, _, _ in content(enabled) }
    }

    var body: some View {
        #if DEBUG
        Group {
            if showingLaunchSettings {
                NavigationStack {
                    DeveloperSettingsView(buttonTitle: String(\CommonStrings.developerOpenApp)) {
                        authenticationEnabled = AppRuntime.authenticationEnabled
                        showingLaunchSettings = false
                    }
                }
            } else {
                VStack(spacing: \.zero) {
                    if AppRuntime.isShowcaseMode {
                        ShowcaseBadgeView { showingSettingsSheet = true }
                    }
                    content(authenticationEnabled, $pendingCallbackURL, $pendingSSORequestURL).id(configurationID)
                }
                .sheet(isPresented: $showingSettingsSheet) {
                    NavigationStack {
                        DeveloperSettingsView(buttonTitle: String(\CommonStrings.close)) {
                            showingSettingsSheet = false
                            authenticationEnabled = AppRuntime.authenticationEnabled
                            configurationID = UUID()
                        }
                    }
                }
            }
        }
        .onOpenURL { handleOpenURL($0) }
        .sheet(isPresented: Binding(get: { pendingWorkID != nil }, set: { if !$0 { pendingWorkID = nil } })) {
            if let id = pendingWorkID {
                let target = Book(
                    title: id, ratingsAverage: nil, ratingsCount: nil,
                    authorName: nil, coverI: nil, image: nil, key: "/works/\(id)"
                )
                NavigationStack { BookDetailsView(book: target) }
            }
        }
        .background(DebugSettingsPresenter(isLaunchSettingsVisible: showingLaunchSettings) {
            authenticationEnabled = AppRuntime.authenticationEnabled
            configurationID = UUID()
        })
        #else
        content(authenticationEnabled, $pendingCallbackURL, $pendingSSORequestURL)
            .onOpenURL { handleOpenURL($0) }
        #endif
    }

    private func handleOpenURL(_ url: URL) {
        #if DEBUG
        AppDeepLinkRouter.handle(
            url, authenticationEnabled: &authenticationEnabled,
            showingLaunchSettings: &showingLaunchSettings,
            showingSettingsSheet: &showingSettingsSheet,
            pendingCallbackURL: &pendingCallbackURL, pendingSSORequestURL: &pendingSSORequestURL,
            isAuthGateAvailable: isAuthGateAvailable,
            onWorkDetail: { pendingWorkID = $0 },
            openURL: { openURL($0) }
        )
        #else
        AppDeepLinkRouter.handle(
            url, authenticationEnabled: authenticationEnabled,
            pendingCallbackURL: &pendingCallbackURL, pendingSSORequestURL: &pendingSSORequestURL,
            isAuthGateAvailable: isAuthGateAvailable,
            onWorkDetail: { pendingWorkID = $0 },
            openURL: { openURL($0) }
        )
        #endif
    }
}
