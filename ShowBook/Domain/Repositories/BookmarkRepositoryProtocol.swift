//
//  BookmarkRepositoryProtocol.swift
//  ShowBook
//
//  Created by Anurag Chourasia on 10/11/26.
//

import Foundation
import Combine

protocol BookmarkRepositoryProtocol: AnyObject {
    var updatedBooksPublisher: AnyPublisher<[Book]?, Never> { get }
    func fetchBooks() -> [Book]
    func saveBook(_ book: Book, imageData: Data?)
    func deleteBook(_ book: Book)
    func deleteAllBooks()
    func isBookmarked(_ book: Book) -> Bool
    func doesBookExist(title: String, authors: [String]?) -> Bool
    func doesBookHaveImageData(title: String, authors: [String]?) -> Bool
    @discardableResult
    func rekeyBookmarks(fromEmail: String, toUUID: UUID) throws -> Int
    func fetchBooks(on shelf: ReadingShelf) -> [Book]
    @discardableResult
    func updateReadingShelf(_ shelf: ReadingShelf, for book: Book) -> Bool
    @discardableResult
    func updateReadingNotes(_ notes: String?, for book: Book) -> Bool
}

extension BookmarkRepositoryProtocol {
    func fetchBooks(on shelf: ReadingShelf) -> [Book] {
        fetchBooks().filter { $0.shelf == shelf }
    }

    @discardableResult
    func updateReadingShelf(_ shelf: ReadingShelf, for book: Book) -> Bool { false }

    @discardableResult
    func updateReadingNotes(_ notes: String?, for book: Book) -> Bool { false }
}
