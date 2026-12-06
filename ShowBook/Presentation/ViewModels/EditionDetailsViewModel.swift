//
//  EditionDetailsViewModel.swift
//  ShowBook
//

import Foundation
import Combine

@MainActor
final class EditionDetailsViewModel: ObservableObject {
    @Published var edition: LibraryEdition?
    @Published var error: String?
    @Published var loading: Bool = true

    private let key: String
    private let fetchEditionUseCase: any FetchBookEditionUseCaseProtocol

    init(key: String, fetchEditionUseCase: any FetchBookEditionUseCaseProtocol) {
        self.key = key
        self.fetchEditionUseCase = fetchEditionUseCase
    }

    func load() async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            let result = try await fetchEditionUseCase.execute(key: key)
            try Task.checkCancellation()
            edition = result
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled {
                self.error = BookDetailsViewModel.message(error)
            }
        }
    }
}
