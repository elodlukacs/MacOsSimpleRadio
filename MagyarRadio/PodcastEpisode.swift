import Foundation

struct PodcastEpisode: Identifiable, Hashable {
    let id: String
    let title: String
    let description: String
    let audioURL: URL
    let publishedDate: Date
    let duration: TimeInterval?
    let imageURL: URL?

    // Hoisted out of `formattedDate`: it was allocating a DateFormatter per row
    // render inside a LazyVStack.
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        return formatter
    }()

    var formattedDate: String {
        Self.dateFormatter.string(from: publishedDate)
    }

    var formattedDuration: String? {
        guard let duration = duration else { return nil }
        let hours = Int(duration) / 3600
        let minutes = Int(duration) / 60 % 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes) min"
    }
}

struct PodcastShow: Identifiable {
    let id: String
    let name: String
    let feedURL: URL
    let imageURL: URL?

    static let balazsek = PodcastShow(
        id: "balazsek",
        name: "Balázsék",
        feedURL: URL(string: "https://feeds.soundcloud.com/users/soundcloud:users:319635779/sounds.rss")!,
        imageURL: nil
    )
}