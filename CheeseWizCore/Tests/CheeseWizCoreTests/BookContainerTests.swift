import Foundation
import SwiftData
import Testing

@testable import CheeseWizCore

struct BookContainerTests {
    @Test func twoBooksInMemoryShareNothing() throws {
        let first = try TestBook()
        let second = try TestBook()
        _ = first.addCheese()
        try first.context.save()

        #expect(try first.saved(Cheese.self).count == 1)
        #expect(try second.saved(Cheese.self).isEmpty)
    }

    @Test func aBookOnDiskIsThereWhenItIsOpenedAgain() throws {
        // Large enough that SwiftData keeps it in a file beside the store.
        let image = Data((0..<1_000_000).map { UInt8(truncatingIfNeeded: $0) })
        try withTemporaryFolder { folder in
            let address = folder.appending(path: "Book.store")
            do {
                let container = try BookContainer.make(at: .onDisk(address), sync: .off)
                let context = ModelContext(container)
                let cheese = Cheese(name: "Comté")
                context.insert(cheese)
                let photo = Photo()
                context.insert(photo)
                photo.assign(to: .cheese(cheese))
                let original = PhotoOriginal(imageData: image)
                context.insert(original)
                try photo.attach(original)
                try context.save()
            }

            let reopened = try BookContainer.make(at: .onDisk(address), sync: .off)
            let cheeses = try ModelContext(reopened).fetch(FetchDescriptor<Cheese>())
            #expect(cheeses.map(\.name) == ["Comté"])
            #expect(cheeses.first?.photos?.first?.original?.imageData == image)
        }
    }
}
