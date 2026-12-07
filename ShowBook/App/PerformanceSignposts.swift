import OSLog

/// Lightweight signpost helpers for Instruments and `xctrace` performance analysis.
enum PerformanceSignposts {
    static let signposter = OSSignposter(subsystem: "com.showbook.app", category: "Performance")

    static func begin(_ name: StaticString) -> OSSignpostIntervalState {
        let id = signposter.makeSignpostID()
        return signposter.beginInterval(name, id: id)
    }

    static func end(_ name: StaticString, _ state: OSSignpostIntervalState) {
        signposter.endInterval(name, state)
    }

    static func measure<T>(_ name: StaticString, _ operation: () throws -> T) rethrows -> T {
        let state = begin(name)
        defer { end(name, state) }
        return try operation()
    }

    static func measureAsync<T>(_ name: StaticString, _ operation: () async throws -> T) async rethrows -> T {
        let state = begin(name)
        defer { end(name, state) }
        return try await operation()
    }
}
