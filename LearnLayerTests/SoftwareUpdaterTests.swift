import Testing
@testable import LearnLayer

/// The updater turns on only with an https feed and a public EdDSA key, so a build without them
/// never offers an update it can't verify.
struct SoftwareUpdaterTests {
    @Test func needsHTTPSFeedAndKey() {
        let feed = "https://downloads.getlearnlayer.com/appcast.xml"
        #expect(SoftwareUpdater.isConfigured(["SUFeedURL": feed, "SUPublicEDKey": "pBfV2q0B3yA="]))
        #expect(!SoftwareUpdater.isConfigured(["SUFeedURL": feed, "SUPublicEDKey": ""]))
        #expect(!SoftwareUpdater.isConfigured(["SUFeedURL": feed, "SUPublicEDKey": "  "]))
        #expect(!SoftwareUpdater.isConfigured(["SUFeedURL": feed]))
        #expect(!SoftwareUpdater.isConfigured(["SUFeedURL": "http://downloads.getlearnlayer.com/appcast.xml", "SUPublicEDKey": "k"]))
        #expect(!SoftwareUpdater.isConfigured(["SUFeedURL": "not a url", "SUPublicEDKey": "k"]))
        #expect(!SoftwareUpdater.isConfigured([:]))
    }
}
