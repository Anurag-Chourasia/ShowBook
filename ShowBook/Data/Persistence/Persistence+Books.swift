import CoreData

extension PersistenceController {
    func fetchBooks() -> [Book] {
        guard storeLoadError == nil else { return [] }
        let signpost = PerformanceSignposts.begin("CoreDataFetchBooks")
        defer { PerformanceSignposts.end("CoreDataFetchBooks", signpost) }
        let context = container.viewContext
        let fetchRequest: NSFetchRequest<BookEntity> = BookEntity.fetchRequest()
        fetchRequest.predicate = userScopePredicate()
        do {
            let bookEntities = try context.fetch(fetchRequest)
            return bookEntities.compactMap {
                Book(title: $0.title ?? "", ratingsAverage: $0.ratingsAverage, ratingsCount: Int($0.ratingsCount),
                     authorName: $0.authorNames as? [String], coverI: Int($0.coverI), image: $0.image,
                     key: $0.workKey,
                     shelf: ReadingShelf(rawValue: $0.readingShelf ?? "") ?? .wantToRead,
                     readingNotes: $0.readingNotes)
            }
        } catch {
            persistenceLogger.log("Failed to fetch books: \(error.localizedDescription)", level: .error)
            return []
        }
    }

    func bookExists(_ book: Book) -> BookEntity? {
        guard storeLoadError == nil else { return nil }
        let context = container.viewContext
        let fetchRequest: NSFetchRequest<BookEntity> = BookEntity.fetchRequest()
        let identityPredicate: NSPredicate
        if let key = book.key, !key.isEmpty { identityPredicate = NSPredicate(format: "workKey == %@", key) }
        else { identityPredicate = NSPredicate(format: "title ==[c] %@", book.title) }
        fetchRequest.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [identityPredicate, userScopePredicate()])
        do { return try context.fetch(fetchRequest).first }
        catch {
            persistenceLogger.log("Failed to fetch book: \(error.localizedDescription)", level: .error)
            return nil
        }
    }

    func deleteBook(_ book: Book) {
        guard storeLoadError == nil else { return }
        let context = container.viewContext
        if let bookEntity = bookExists(book) {
            context.delete(bookEntity)
            do {
                try context.save()
                updateBooks(fetchBooks())
            } catch { persistenceLogger.log("Failed to delete book: \(error.localizedDescription)", level: .error) }
        } else {
            persistenceLogger.log("Book does not exist in the database.", level: .info)
        }
    }

    func deleteAllBooks() {
        guard storeLoadError == nil else { return }
        let context = container.viewContext
        let fetchRequest: NSFetchRequest<BookEntity> = BookEntity.fetchRequest()
        fetchRequest.predicate = userScopePredicate()
        do {
            let bookEntities = try context.fetch(fetchRequest)
            for bookEntity in bookEntities { context.delete(bookEntity) }
            try context.save()
            updateBooks(fetchBooks())
        } catch { persistenceLogger.log("Failed to delete all books: \(error.localizedDescription)", level: .error) }
    }

    func fetchBooks(on shelf: ReadingShelf) -> [Book] {
        fetchBooks().filter { $0.shelf == shelf }
    }

    @discardableResult
    func updateReadingShelf(_ shelf: ReadingShelf, for book: Book) -> Bool {
        guard storeLoadError == nil, let entity = bookExists(book) else { return false }
        let previous = entity.readingShelf
        entity.readingShelf = shelf.rawValue
        do {
            try container.viewContext.save()
            updateBooks(fetchBooks())
            return true
        } catch {
            entity.readingShelf = previous
            container.viewContext.rollback()
            persistenceLogger.log("Failed to update reading shelf: \(error.localizedDescription)", level: .error)
            return false
        }
    }

    @discardableResult
    func updateReadingNotes(_ notes: String?, for book: Book) -> Bool {
        guard storeLoadError == nil, let entity = bookExists(book) else { return false }
        let previous = entity.readingNotes
        let trimmed = notes?.trimmingCharacters(in: .whitespacesAndNewlines)
        entity.readingNotes = (trimmed?.isEmpty == true) ? nil : trimmed
        do {
            try container.viewContext.save()
            updateBooks(fetchBooks())
            return true
        } catch {
            entity.readingNotes = previous
            container.viewContext.rollback()
            persistenceLogger.log("Failed to update reading notes: \(error.localizedDescription)", level: .error)
            return false
        }
    }
}
