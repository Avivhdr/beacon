import Foundation
import Testing
@testable import Core

private func item(actor: String = "drachelski", snippet: String = "", text: String? = nil, title: String = "Announce chart values", number: Int = 28309) -> FeedItem {
    FeedItem(
        id: UUID().uuidString,
        kind: .comment,
        actor: actor,
        pr: PRRef(owner: "collibra", name: "frontend", number: number),
        prTitle: title,
        prState: "OPEN",
        onMyPR: true,
        snippet: snippet,
        text: text,
        url: "u",
        createdAt: Date()
    )
}

@Test func everyWordHasToMatchSomewhere() {
    let it = item(snippet: "role=\"status\" implies polite")
    #expect(FeedSearch("drach polite").matches(it))
    #expect(FeedSearch("POLITE chart").matches(it))
    #expect(!FeedSearch("polite rude").matches(it))
}

@Test func matchesTextPastTheSnippet() {
    let long = String(repeating: "a ", count: 200) + "aria-live assertive"
    let it = item(snippet: String(long.prefix(240)) + "…", text: long)
    #expect(FeedSearch("assertive").matches(it))
}

@Test func fromOnlyMatchesTheCommenter() {
    let it = item(actor: "melwyn-furtado", snippet: "ask drachelski about this")
    #expect(FeedSearch("drachelski").matches(it))
    #expect(!FeedSearch("from:drachelski").matches(it))
    #expect(!FeedSearch("@drachelski").matches(it))
    #expect(FeedSearch("@melwyn about").matches(it))
}

@Test func matchesRepoAndNumber() {
    #expect(FeedSearch("frontend#28309").matches(item()))
    #expect(FeedSearch("28309").matches(item()))
}

@Test func ignoresAccentsAndCase() {
    #expect(FeedSearch("cafe").matches(item(snippet: "Café au lait")))
}

@Test func emptyQueryKeepsEverything() {
    let items = [item(), item()]
    #expect(FeedSearch("   ").isEmpty)
    #expect(FeedSearch("").filter(items).count == 2)
}

@Test func gitHubLinkTurnsKnownLoginsIntoCommenters() throws {
    let url = try #require(FeedSearch("Drachelski aria-live").gitHubURL(knownLogins: ["drachelski"]))
    let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value
    #expect(q == "is:pr involves:@me commenter:drachelski in:comments aria-live")
}

@Test func gitHubLinkWithOnlyAPerson() throws {
    let url = try #require(FeedSearch("from:mona").gitHubURL(knownLogins: []))
    let q = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "q" }?.value
    #expect(q == "is:pr involves:@me commenter:mona")
}
