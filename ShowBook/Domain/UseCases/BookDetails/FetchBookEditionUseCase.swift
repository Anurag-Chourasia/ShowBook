//
//  FetchBookEditionUseCase.swift
//  ShowBook
//

import Foundation

protocol FetchBookEditionUseCaseProtocol: Sendable {
    func execute(key: String) async throws -> LibraryEdition
}

final class FetchBookEditionUseCase: FetchBookEditionUseCaseProtocol {
    private let repository: any BookDetailsRepositoryProtocol

    init(repository: any BookDetailsRepositoryProtocol) {
        self.repository = repository
    }

    func execute(key: String) async throws -> LibraryEdition {
        try await repository.edition(key: key)
    }
}
