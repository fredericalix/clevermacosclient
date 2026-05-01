import Foundation
import Testing
@testable import Clever_macOS__Client

@Suite("CCKeychainManager — sandboxed roundtrip", .serialized)
struct CCKeychainManagerTests {

    @Test("Save then load returns identical credentials")
    func saveAndLoad() throws {
        let manager = CCKeychainManager()
        manager.deleteCredentials()

        let creds = OAuthCredentials(
            token: "tok-\(UUID().uuidString)",
            secret: "sec-\(UUID().uuidString)"
        )
        try manager.saveCredentials(creds)

        let loaded = try manager.loadCredentials()
        #expect(loaded == creds)

        manager.deleteCredentials()
        #expect(try manager.loadCredentials() == nil)
    }

    @Test("hasStoredCredentials reflects state")
    func hasFlagToggles() throws {
        let manager = CCKeychainManager()
        manager.deleteCredentials()
        #expect(!manager.hasStoredCredentials)

        try manager.saveCredentials(OAuthCredentials(token: "a", secret: "b"))
        #expect(manager.hasStoredCredentials)

        manager.deleteCredentials()
        #expect(!manager.hasStoredCredentials)
    }

    @Test("Save overwrites previous credentials")
    func overwrite() throws {
        let manager = CCKeychainManager()
        manager.deleteCredentials()

        try manager.saveCredentials(OAuthCredentials(token: "first", secret: "1"))
        try manager.saveCredentials(OAuthCredentials(token: "second", secret: "2"))

        let loaded = try manager.loadCredentials()
        #expect(loaded?.token == "second")
        #expect(loaded?.secret == "2")

        manager.deleteCredentials()
    }
}
