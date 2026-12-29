import Testing

@testable import CheeseWizCore

/// Every test that imports a photo, one at a time. The importer needs no such care, but the
/// fixtures write HEIC on the threads that Swift runs tasks on, and Apple's software encoder,
/// which a simulator or a virtual machine falls back on, never returns when all of those are
/// waiting in it.
@Suite(.serialized)
struct PhotoTests {
    let importer = PhotoImporter()
}
