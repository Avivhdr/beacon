import Foundation

public struct ClassifierContext {
    public var me: String
    /// Teams whose @-mentions count, as `org/slug`.
    public var teams: [String]
    /// Lowercased logins whose activity is ignored.
    public var ignoredUsers: Set<String>
    public var ignoreBots: Bool
    public var approvalsWithComments: Bool

    public init(me: String, teams: [String] = [], ignoredUsers: Set<String> = [], ignoreBots: Bool = true, approvalsWithComments: Bool = true) {
        self.me = me
        self.teams = teams
        self.ignoredUsers = ignoredUsers
        self.ignoreBots = ignoreBots
        self.approvalsWithComments = approvalsWithComments
    }
}

/// Turns a PR's comments and reviews into feed items. Rules:
/// - mentions of me or one of my teams always count
/// - a new comment in an inline thread I wrote in is a reply
/// - on my PR: comments, change requests and reviews with a body count; bare approvals don't
/// - on someone else's PR: nothing else counts, except a comment that quotes something I wrote
public enum Classifier {
    private enum Source {
        case comment
        case review(state: String)
        case thread(iCommentedEarlier: Bool)
    }

    public static func classify(_ pr: PRDetail, since: Date, context ctx: ClassifierContext) -> [FeedItem] {
        let me = ctx.me.lowercased()
        func isMe(_ author: Author?) -> Bool { author?.login.lowercased() == me }

        let isMyPR = isMe(pr.author)
        // Everything I wrote, without the parts I quoted, to recognize quote replies.
        let mine: [(text: String, date: Date)] = (
            pr.comments.filter { isMe($0.author) }.map { ($0.body, $0.createdAt) }
            + pr.reviews.filter { isMe($0.author) }.compactMap { r in r.submittedAt.map { (r.body, $0) } }
            + pr.threads.joined().filter { isMe($0.author) }.map { ($0.body, $0.createdAt) }
        ).map { (collapse(stripQuotes($0.0)).lowercased(), $0.1) }.filter { !$0.text.isEmpty }

        // The conversation tab has no threads, so people reply by quoting. A short quote must match a whole
        // comment of mine, so quoting someone else's "ok" doesn't count because I once wrote "looks ok".
        func quotesMe(_ body: String, before date: Date) -> Bool {
            let quote = quotedText(body).lowercased()
            guard !quote.isEmpty else { return false }
            return mine.contains { $0.date < date && ($0.text == quote || (quote.count >= 12 && $0.text.contains(quote))) }
        }

        var items: [FeedItem] = []

        func consider(id: String, author: Author?, body: String, date: Date, url: String, source: Source) {
            guard date > since, let author, !isMe(author) else { return }
            if ctx.ignoreBots && author.isBot { return }
            if ctx.ignoredUsers.contains(author.login.lowercased()) { return }

            let quoted = !isMyPR && quotesMe(body, before: date)
            guard let (kind, team) = kind(body: body, source: source, isMyPR: isMyPR, quotesMe: quoted, ctx: ctx) else { return }

            var snippet = snippetText(body)
            if snippet.isEmpty && kind == .changesRequested { snippet = "Requested changes" }
            items.append(FeedItem(
                id: id, kind: kind, team: team, actor: author.login, pr: pr.ref,
                prTitle: pr.title, prState: pr.state, onMyPR: isMyPR,
                prAuthor: pr.author?.login, prAuthorAvatar: pr.author?.avatarURL,
                snippet: snippet, text: searchText(body), url: url, createdAt: date
            ))
        }

        for c in pr.comments {
            consider(id: c.id, author: c.author, body: c.body, date: c.createdAt, url: c.url, source: .comment)
        }
        for r in pr.reviews {
            guard let date = r.submittedAt else { continue }
            consider(id: r.id, author: r.author, body: r.body, date: date, url: r.url, source: .review(state: r.state))
        }
        for thread in pr.threads {
            for c in thread {
                let mineEarlier = thread.contains { isMe($0.author) && $0.createdAt < c.createdAt }
                consider(id: c.id, author: c.author, body: c.body, date: c.createdAt, url: c.url, source: .thread(iCommentedEarlier: mineEarlier))
            }
        }
        return items.sorted { $0.createdAt > $1.createdAt }
    }

    private static func kind(body: String, source: Source, isMyPR: Bool, quotesMe: Bool, ctx: ClassifierContext) -> (FeedKind, String?)? {
        let unquoted = stripQuotes(body)
        if mentions(unquoted, ctx.me) { return (.mention, nil) }
        if let team = ctx.teams.first(where: { mentions(unquoted, $0) }) { return (.teamMention, team) }
        if case .thread(true) = source { return (.reply, nil) }
        // On someone else's PR, the rest is between the author and their reviewers, even after I reviewed.
        guard isMyPR else { return quotesMe ? (.reply, nil) : nil }

        let hasBody = hasText(body)
        switch source {
        case .review(let state):
            switch state {
            case "CHANGES_REQUESTED": return (.changesRequested, nil)
            case "APPROVED": return hasBody && ctx.approvalsWithComments ? (.approvedWithComment, nil) : nil
            // An empty COMMENTED review is the wrapper around inline comments, which show up as threads.
            // DISMISSED is the current state; the review may have been an approval or comment with text.
            case "COMMENTED", "DISMISSED": return hasBody ? (.reviewed, nil) : nil
            default: return nil
            }
        case .comment, .thread:
            return (.comment, nil)
        }
    }

    static func mentions(_ text: String, _ handle: String) -> Bool {
        let pattern = "(?<![A-Za-z0-9_/@-])@" + NSRegularExpression.escapedPattern(for: handle) + "(?![A-Za-z0-9_/-])"
        return text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func hasText(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The text a comment quotes, one level deep, so quoting a comment that itself quoted me isn't a reply to me.
    static func quotedText(_ text: String) -> String {
        let lines = text.components(separatedBy: .newlines).compactMap { line -> String? in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix(">") else { return nil }
            let inner = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
            return inner.hasPrefix(">") ? nil : inner
        }
        return collapse(lines.joined(separator: " "))
    }

    private static func collapse(_ s: String) -> String {
        s.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Drops markdown quote lines, so quoting a comment that mentions me isn't a new mention.
    static func stripQuotes(_ text: String) -> String {
        // components(separatedBy: .newlines) splits "\r\n", which Swift treats as one Character.
        text.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix(">") }
            .joined(separator: "\n")
    }

    static func snippetText(_ text: String) -> String {
        let plain = plainText(text)
        return plain.count > 240 ? String(plain.prefix(240)) + "…" : plain
    }

    /// The comment for search, only when the snippet cut it short. Capped so one huge comment
    /// doesn't bloat the saved state.
    static func searchText(_ text: String) -> String? {
        let plain = plainText(text)
        guard plain.count > 240 else { return nil }
        return String(plain.prefix(4000))
    }

    static func plainText(_ text: String) -> String {
        let withoutHTMLComments = text
            .replacingOccurrences(of: "<!--[\\s\\S]*?-->", with: "", options: .regularExpression)
            .replacingOccurrences(of: "<img[^>]*>|!\\[[^\\]]*\\]\\([^)]*\\)", with: "[image]", options: .regularExpression)
            .replacingOccurrences(of: "</?[a-zA-Z][^>]*>", with: "", options: .regularExpression)
        let collapsed = collapse(stripQuotes(withoutHTMLComments))
        // A comment that is only a quote still says something, so show the quote.
        if collapsed.isEmpty {
            return collapse(withoutHTMLComments.replacingOccurrences(of: "(?m)^\\s*>\\s?", with: "", options: .regularExpression))
        }
        return collapsed
    }
}
