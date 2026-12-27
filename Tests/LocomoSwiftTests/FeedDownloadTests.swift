//
//  FeedDownloadTests.swift
//  LocomoSwiftTests
//

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import LocomoSwiftGTFS

@Suite("Feed Download")
struct FeedDownloadTests {

    @Test("An API key follows a redirection only on the same server", arguments: [
        ("https://example.com/latest.zip", true),
        ("https://storage.example.com/feed.zip", false),
        ("https://example.com:8443/feed.zip", false),
        ("http://example.com/feed.zip", false),
    ])
    func keyStaysOnItsServer(address: String, keepsKey: Bool) {
        let source = DataSource(
            identifier: "x", displayName: "X", authentication: .header(name: "X-API-Key", value: "secret"),
            staticFeedURL: URL(string: "https://example.com/gtfs.zip")
        )
        let request = source.authenticatedRequest(for: source.staticFeedURL!)

        // URLSession copies the headers of the request to the next one, except
        // some of them on Apple platforms.
        var next = request
        next.url = URL(string: address)
        if keepsKey { next.setValue(nil, forHTTPHeaderField: "X-API-Key") }
        next.setValue("gzip", forHTTPHeaderField: "Accept-Encoding")
        let redirected = FeedDownload(request, to: FileManager.default.temporaryDirectory).request(redirectedTo: next)

        #expect(redirected.url == next.url)
        #expect(redirected.value(forHTTPHeaderField: "X-API-Key") == (keepsKey ? "secret" : nil))
        #expect(redirected.value(forHTTPHeaderField: "Accept-Encoding") == "gzip")
    }
}
