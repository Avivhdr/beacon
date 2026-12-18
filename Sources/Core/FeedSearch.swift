import Foundation

/// Search over the saved feed, read items included. Every word has to appear somewhere in the item:
/// the comment, who wrote it, the pull request title, or its repo and number. `from:login` (or `@login`)
/// only matches the commenter. Case and accents don't matter.
public struct FeedSearch: Equatable {
    public var words: [String]
    public var authors: [String]

    public init(_ query: String) {
        var words: [String] = []
        var authors: [String] = []
        for token in query.split(whereSeparator: \.isWhitespace).map(String.init) {
            let lower = token.lowercased()
            if lower.hasPrefix("from:"), lower.count > 5 {
                authors.append(Self.fold(String(lower.dropFirst(5))))
            } else if lower.hasPrefix("@"), lower.count > 1 {
                authors.append(Self.fold(String(lower.dropFirst())))
            } else {
                words.append(Self.fold(lower))
            }
        }
        self.words = words
        self.authors = authors
    }

    public var isEmpty: Bool { words.isEmpty && authors.isEmpty }

    public func matches(_ item: FeedItem) -> Bool {
        guard !isEmpty else { return true }
        let actor = Self.fold(item.actor)
        guard authors.allSatisfy({ actor.contains($0) }) else { return false }
        let haystack = Self.fold([
            item.text ?? item.snippet, item.actor, item.prTitle,
            "\(item.pr.repo)#\(item.pr.number)", item.prAuthor ?? "",
        ].joined(separator: "\n"))
        return words.allSatisfy { haystack.contains($0) }
    }

    public func filter(_ items: [FeedItem]) -> [FeedItem] {
        isEmpty ? items : items.filter(matches)
    }

    /// The same search on github.com, for comments older than the saved feed. Limited to pull requests
    /// you're involved in. A word that is exactly someone's login in the feed becomes `commenter:`.
    public func gitHubURL(knownLogins: Set<String>) -> URL? {
        guard !isEmpty else { return nil }
        let known = Dictionary(knownLogins.map { (Self.fold($0), $0) }, uniquingKeysWith: { a, _ in a })
        var commenters = authors.map { known[$0] ?? $0 }
        var text: [String] = []
        for word in words {
            if let login = known[word] { commenters.append(login) } else { text.append(word) }
        }
        var terms = ["is:pr", "involves:@me"] + commenters.map { "commenter:\($0)" }
        if !text.isEmpty { terms += ["in:comments", text.joined(separator: " ")] }
        var components = URLComponents(string: "https://github.com/search")!
        components.queryItems = [
            URLQueryItem(name: "q", value: terms.joined(separator: " ")),
            URLQueryItem(name: "type", value: "pullrequests"),
        ]
        return components.url
    }

    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}
