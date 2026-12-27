import Testing
@testable import Vault

struct LibrarySearchTests {
    private var library: LibraryCatalog {
        LibraryCatalog(samples: [13, 1, 14, 16, 17, 3], media: [
            13: MediaMetadata(name: "Café.jpg", typeIdentifier: "public.jpeg"),
            14: MediaMetadata(name: "Beach.jpg", typeIdentifier: "public.jpeg", motionID: 15),
            15: MediaMetadata(name: "Motion.mov", typeIdentifier: "com.apple.quicktime-movie"),
            16: MediaMetadata(name: "Library.jpg", typeIdentifier: "public.jpeg"),
            17: MediaMetadata(name: "Deleted.jpg", typeIdentifier: "public.jpeg")
        ], trash: [17])
    }

    @Test func matchesKindsOncePerTypeWithoutMixingLivePhotos() {
        let catalog = library
        #expect(catalog.searchResults(for: "") == [13, 1, 14, 16, 3])
        #expect(catalog.searchResults(for: "photo") == [13, 1, 14, 16])
        #expect(catalog.searchResults(for: "LIVE") == [14])
        #expect(catalog.searchResults(for: "Motion") == [])
        #expect(catalog.searchResults(for: "video") == [3])
        #expect(catalog.searchResults(for: "deleted") == [])
        #expect(catalog.searchResults(for: "library") == [16])
        #expect(catalog.searchResults(for: "CAFÉ") == [13])
    }

    @Test func hiddenNamesStayPrivateAndResultsFollowCatalogChanges() {
        var catalog = library
        catalog.hideFilenames = true
        #expect(catalog.searchResults(for: "Beach") == [])
        #expect(catalog.searchResults(for: "hour") == [])
        #expect(catalog.searchResults(for: "coast") == [1, 3])
        let format = catalog.media![13]!.kind.split(separator: " ").last!
        #expect(catalog.searchResults(for: String(format)) == [13, 14, 16])
        catalog.hideFilenames = false
        catalog.trash = [14]
        #expect(catalog.searchResults(for: "deleted") == [17])
        #expect(catalog.searchResults(for: "live") == [])
    }
}
