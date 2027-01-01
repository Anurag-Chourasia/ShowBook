//
//  AppDeepLinkRouter.swift
//  ShowBook
//

import Foundation
import AuthKit

enum AppDeepLinkRoute: Equatable {
    case authCallback(URL)
    case ssoRequest(URL)
    case bounceUnavailable(URL)
    case workDetail(String)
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
            guard authenticationEnabled, authConfiguration != nil else {
                return .ignored
            }
            return .authCallback(url)
        }
        if let workID = parseWorkShareURL(url) {
            return .workDetail(workID)
        }
        guard let request = parseIncomingSSORequest(url) else {
            return .ignored
        }
        guard authenticationEnabled, authConfiguration != nil else {
            return unavailableBounceRoute(for: request)
        }
        return .ssoRequest(url)
    }

    @MainActor
    static func handle(
        _ url: URL,
        authenticationEnabled: inout Bool,
        showingLaunchSettings: inout Bool,
        showingSettingsSheet: inout Bool,
        pendingCallbackURL: inout URL?,
        pendingSSORequestURL: inout URL?,
        isAuthGateAvailable: Bool = true,
        runtimeAuthenticationEnabled: Bool = AppRuntime.authenticationEnabled,
        authConfiguration: AppAuthConfiguration? = .fromBundle(),
        onWorkDetail: ((String) -> Void)? = nil,
        openURL: (URL) -> Void
    ) {
        let wasAuthGateMounted = authenticationEnabled && !showingLaunchSettings && isAuthGateAvailable
        let effectiveEnabled = showingLaunchSettings ? runtimeAuthenticationEnabled : authenticationEnabled
        switch resolve(
            url,
            authenticationEnabled: effectiveEnabled,
            showingLaunchSettings: showingLaunchSettings,
            authConfiguration: authConfiguration
        ) {
        case .authCallback(let callbackURL):
            showingSettingsSheet = false
            if showingLaunchSettings && runtimeAuthenticationEnabled {
                authenticationEnabled = true
                showingLaunchSettings = false
            }
            if !wasAuthGateMounted {
                pendingCallbackURL = callbackURL
            }
        case .ssoRequest(let requestURL):
            guard isAuthGateAvailable else {
                if case .bounceUnavailable(let bounceURL) = resolve(
                    requestURL,
                    authenticationEnabled: false,
                    showingLaunchSettings: showingLaunchSettings,
                    authConfiguration: authConfiguration
                ) {
                    openURL(bounceURL)
                }
                return
            }
            showingSettingsSheet = false
            if showingLaunchSettings && runtimeAuthenticationEnabled {
                authenticationEnabled = true
                showingLaunchSettings = false
            }
            if !wasAuthGateMounted {
                pendingSSORequestURL = requestURL
            }
        case .bounceUnavailable(let bounceURL):
            openURL(bounceURL)
        case .workDetail(let workID):
            showingSettingsSheet = false
            onWorkDetail?(workID)
        case .ignored:
            break
        }
    }

    @MainActor
    static func handle(
        _ url: URL,
        authenticationEnabled: inout Bool,
        showingLaunchSettings: inout Bool,
        pendingCallbackURL: inout URL?,
        pendingSSORequestURL: inout URL?,
        isAuthGateAvailable: Bool = true,
        runtimeAuthenticationEnabled: Bool = AppRuntime.authenticationEnabled,
        authConfiguration: AppAuthConfiguration? = .fromBundle(),
        onWorkDetail: ((String) -> Void)? = nil,
        openURL: (URL) -> Void
    ) {
        var settingsSheet = false
        handle(
            url,
            authenticationEnabled: &authenticationEnabled,
            showingLaunchSettings: &showingLaunchSettings,
            showingSettingsSheet: &settingsSheet,
            pendingCallbackURL: &pendingCallbackURL,
            pendingSSORequestURL: &pendingSSORequestURL,
            isAuthGateAvailable: isAuthGateAvailable,
            runtimeAuthenticationEnabled: runtimeAuthenticationEnabled,
            authConfiguration: authConfiguration,
            openURL: openURL
        )
    }

    @MainActor
    static func handle(
        _ url: URL,
        authenticationEnabled: Bool,
        pendingCallbackURL: inout URL?,
        pendingSSORequestURL: inout URL?,
        isAuthGateAvailable: Bool = true,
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
            isAuthGateAvailable: isAuthGateAvailable,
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
              callbackURL.user == nil,
              callbackURL.password == nil,
              callbackURL.port == nil,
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

    static func parseWorkShareURL(_ url: URL) -> String? {
        guard url.scheme?.lowercased() == EcosystemAppID.showBook.scheme.lowercased(),
              url.host?.lowercased() == "work" else {
            return nil
        }
        let segments = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        guard segments.count == 1, let rawID = segments.first else { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        guard rawID.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return rawID
    }

    static func shareURL(forWorkKey key: String) -> URL? {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let workID = trimmed.hasPrefix("/works/") ? String(trimmed.dropFirst("/works/".count)) : trimmed
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        guard !workID.isEmpty, workID.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return nil
        }
        return URL(string: "\(EcosystemAppID.showBook.scheme)://work/\(workID)")
    }
}
