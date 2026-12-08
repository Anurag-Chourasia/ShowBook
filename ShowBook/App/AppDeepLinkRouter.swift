//
//  AppDeepLinkRouter.swift
//  ShowBook
//

import Foundation
import SwiftUI
import AuthKit

enum AppDeepLinkRoute: Equatable {
    case authCallback(URL)
    case ssoRequest(URL)
    case bounceUnavailable(URL)
    case ignored
}

enum AppDeepLinkRouter {
    static func resolve(
        _ url: URL,
        authenticationEnabled: Bool,
        showingLaunchSettings: Bool = false,
        authConfiguration: AppAuthConfiguration? = .fromBundle()
    ) -> AppDeepLinkRoute {
        if authConfiguration?.accepts(url) == true || isSSOCallback(url, authConfiguration: authConfiguration) {
            return .authCallback(url)
        }
        guard let request = parseIncomingSSORequest(url) else {
            return .ignored
        }
        if !authenticationEnabled || (showingLaunchSettings && !authenticationEnabled) {
            return unavailableBounceRoute(for: request)
        }
        return .ssoRequest(url)
    }

    @MainActor
    static func handle(
        _ url: URL,
        authenticationEnabled: inout Bool,
        showingLaunchSettings: inout Bool,
        pendingCallbackURL: inout URL?,
        pendingSSORequestURL: inout URL?,
        runtimeAuthenticationEnabled: Bool = AppRuntime.authenticationEnabled,
        authConfiguration: AppAuthConfiguration? = .fromBundle(),
        openURL: (URL) -> Void
    ) {
        let effectiveEnabled = showingLaunchSettings ? runtimeAuthenticationEnabled : authenticationEnabled
        switch resolve(
            url,
            authenticationEnabled: effectiveEnabled,
            showingLaunchSettings: showingLaunchSettings,
            authConfiguration: authConfiguration
        ) {
        case .authCallback(let callbackURL):
            pendingCallbackURL = callbackURL
            if showingLaunchSettings && runtimeAuthenticationEnabled {
                authenticationEnabled = true
                showingLaunchSettings = false
            }
        case .ssoRequest(let requestURL):
            pendingSSORequestURL = requestURL
            if showingLaunchSettings && runtimeAuthenticationEnabled {
                authenticationEnabled = true
                showingLaunchSettings = false
            }
        case .bounceUnavailable(let bounceURL):
            openURL(bounceURL)
        case .ignored:
            break
        }
    }

    @MainActor
    static func handle(
        _ url: URL,
        authenticationEnabled: Bool,
        pendingCallbackURL: inout URL?,
        pendingSSORequestURL: inout URL?,
        authConfiguration: AppAuthConfiguration? = .fromBundle(),
        openURL: (URL) -> Void
    ) {
        var enabled = authenticationEnabled
        var launchSettings = false
        handle(
            url,
            authenticationEnabled: &enabled,
            showingLaunchSettings: &launchSettings,
            pendingCallbackURL: &pendingCallbackURL,
            pendingSSORequestURL: &pendingSSORequestURL,
            runtimeAuthenticationEnabled: authenticationEnabled,
            authConfiguration: authConfiguration,
            openURL: openURL
        )
    }

    static func isSSOCallback(_ url: URL, authConfiguration: AppAuthConfiguration? = nil) -> Bool {
        let expectedScheme = authConfiguration?.callbackURL.scheme?.lowercased()
            ?? EcosystemAppID.showBook.callbackScheme.lowercased()
        return url.scheme?.lowercased() == expectedScheme
            && url.host?.lowercased() == "sso"
            && url.path == "/callback"
    }

    static func parseIncomingSSORequest(_ url: URL) -> SSOAuthorizationRequest? {
        guard url.scheme?.lowercased() == EcosystemAppID.showBook.scheme.lowercased(),
              url.host?.lowercased() == "sso",
              url.path == "/authorize",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems else {
            return nil
        }
        let query = Dictionary(items.compactMap { item in
            item.value.map { (item.name, $0) }
        }, uniquingKeysWith: { _, latest in latest })

        guard let callerRaw = query["caller"],
              let caller = EcosystemAppID(rawValue: callerRaw),
              caller != .showBook,
              let callbackRaw = query["callback"],
              let callbackURL = URL(string: callbackRaw),
              callbackURL.scheme?.lowercased() == caller.callbackScheme.lowercased(),
              callbackURL.host?.lowercased() == "sso",
              callbackURL.path == "/callback",
              callbackURL.query == nil,
              callbackURL.fragment == nil,
              let nonce = query["nonce"], !nonce.isEmpty,
              let requestState = query["state"], !requestState.isEmpty else {
            return nil
        }
        return SSOAuthorizationRequest(
            caller: caller,
            callbackURL: callbackURL,
            nonce: nonce,
            state: requestState
        )
    }

    static func unavailableBounceRoute(for request: SSOAuthorizationRequest) -> AppDeepLinkRoute {
        var components = URLComponents(url: request.callbackURL, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "error", value: "unavailable"),
            URLQueryItem(name: "state", value: request.state),
            URLQueryItem(name: "source", value: EcosystemAppID.showBook.rawValue)
        ]
        guard let bounceURL = components?.url else { return .ignored }
        return .bounceUnavailable(bounceURL)
    }
}

private struct PendingAuthCallbackURLKey: EnvironmentKey {
    static let defaultValue: Binding<URL?> = .constant(nil)
}

private struct PendingSSORequestURLKey: EnvironmentKey {
    static let defaultValue: Binding<URL?> = .constant(nil)
}

extension EnvironmentValues {
    var pendingAuthCallbackURL: Binding<URL?> {
        get { self[PendingAuthCallbackURLKey.self] }
        set { self[PendingAuthCallbackURLKey.self] = newValue }
    }

    var pendingSSORequestURL: Binding<URL?> {
        get { self[PendingSSORequestURLKey.self] }
        set { self[PendingSSORequestURLKey.self] = newValue }
    }
}
