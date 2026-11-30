import AppKit
import SwiftUI

/// GitHub avatars, kept in memory for the life of the app. The panel rebuilds each time it opens,
/// so without this every open would show the placeholder letters again.
@MainActor
final class AvatarLoader {
    static let shared = AvatarLoader()

    private var images: [URL: NSImage] = [:]
    private var pending: [URL: Task<NSImage?, Never>] = [:]

    func cached(_ url: URL) -> NSImage? { images[url] }

    /// Several pull requests by one person ask at once; they share one download.
    /// The request goes to GitHub's avatar host without the token.
    func image(for url: URL) async -> NSImage? {
        if let image = images[url] { return image }
        if let task = pending[url] { return await task.value }
        let task = Task<NSImage?, Never> {
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return NSImage(data: data)
        }
        pending[url] = task
        let image = await task.value
        pending[url] = nil
        // A failed load isn't remembered, so the next panel open tries again.
        if let image { images[url] = image }
        return image
    }
}

/// A round avatar with a hairline ring. Shows the login's first letter until the photo arrives.
/// Unlit, it goes grey like an unlit lamp.
struct Avatar: View {
    let login: String
    let url: URL?
    var size: CGFloat = 16
    var lit = true
    @State private var image: NSImage?

    init(login: String, url: URL?, size: CGFloat = 16, lit: Bool = true) {
        self.login = login
        self.url = url
        self.size = size
        self.lit = lit
        _image = State(initialValue: url.flatMap { AvatarLoader.shared.cached($0) })
    }

    var body: some View {
        ZStack {
            Circle().fill(Palette.raised)
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .transition(.opacity)
            } else {
                Text(verbatim: login.prefix(1).uppercased())
                    .font(.system(size: size * 0.52, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Palette.dim)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Palette.hairlineStrong, lineWidth: 1))
        .saturation(lit ? 1 : 0)
        .opacity(lit ? 1 : 0.55)
        .task(id: url) {
            guard let url, image == nil else { return }
            let loaded = await AvatarLoader.shared.image(for: url)
            withAnimation(.arrive(0.3)) { image = loaded }
        }
        .accessibilityHidden(true)
    }
}
