import CheeseWizCore
import Foundation

@testable import CheeseWiz

/// Reads as the app's importer does, once it is told to go on.
actor HeldImporter: PhotoReading {
    private let importer = PhotoImporter()
    private var mayGoOn = false
    private(set) var askedCount = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func read(_ data: Data, timeZone: TimeZone) async throws -> ImportedPhoto {
        askedCount += 1
        resumeWaiting()
        while !mayGoOn { await wait() }
        return try await importer.read(data, timeZone: timeZone)
    }

    func waitUntilAsked() async {
        while askedCount == 0 { await wait() }
    }

    func goOn() {
        mayGoOn = true
        resumeWaiting()
    }

    private func wait() async {
        await withCheckedContinuation { waiting.append($0) }
    }

    private func resumeWaiting() {
        let resumed = waiting
        waiting = []
        for continuation in resumed { continuation.resume() }
    }
}

extension ChosenPhoto {
    /// One whose file never comes, as when iCloud Drive cannot be reached.
    /// Giving up on it does not end the wait, which must cost nothing: a loop that goes on
    /// after that leaves a machine with few cores no time for the other tests.
    static func neverComing(name: String = "Far.jpg", isOnlyCopy: Bool = false) -> ChosenPhoto {
        ChosenPhoto(name: name, isOnlyCopy: isOnlyCopy) {
            await withUnsafeContinuation { (_: UnsafeContinuation<File, Never>) in }
        }
    }
}
