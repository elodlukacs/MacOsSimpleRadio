import Foundation

@MainActor
class ArtworkService: ObservableObject {
    @Published var artworkURL: URL?
    @Published var isLoading = false

    private var cache: [String: URL?] = [:]
    private var currentTask: Task<Void, Never>?

    func fetchArtwork(for nowPlayingTitle: String?) {
        currentTask?.cancel()

        guard let title = nowPlayingTitle, !title.isEmpty else {
            artworkURL = nil
            isLoading = false
            return
        }

        let cacheKey = title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)

        if let cached = cache[cacheKey] {
            artworkURL = cached
            return
        }

        isLoading = true

        currentTask = Task {
            // `defer` so every exit path clears the flag — otherwise the
            // ProgressView in NowPlayingView spins forever.
            defer { isLoading = false }

            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }

            let searchTerm = buildSearchTerm(from: title)
            guard let encoded = searchTerm.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let url = URL(string: "https://itunes.apple.com/search?term=\(encoded)&entity=song&limit=1") else {
                return
            }

            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                guard !Task.isCancelled else { return }

                let response = try JSONDecoder().decode(ITunesSearchResponse.self, from: data)
                if let artwork = response.results.first?.artworkUrl100 {
                    let highRes = artwork.replacingOccurrences(of: "100x100", with: "300x300")
                    let artURL = URL(string: highRes)
                    cache[cacheKey] = artURL
                    artworkURL = artURL
                } else {
                    // `cache[key] = nil` would *remove* the key; updateValue
                    // stores an actual nil so misses are cached too.
                    cache.updateValue(nil, forKey: cacheKey)
                    artworkURL = nil
                }
            } catch {
                if !Task.isCancelled {
                    cache.updateValue(nil, forKey: cacheKey)
                    artworkURL = nil
                }
            }
        }
    }

    private func buildSearchTerm(from title: String) -> String {
        // Common radio formats: "Artist - Title", "Artist - Title (feat. X)"
        let parts = title.components(separatedBy: " - ")
        if parts.count >= 2 {
            let artist = parts[0].trimmingCharacters(in: .whitespaces)
            let track = parts[1].trimmingCharacters(in: .whitespaces)
            return "\(artist) \(track)"
        }
        return title
    }
}

private struct ITunesSearchResponse: Decodable {
    let resultCount: Int
    let results: [ITunesTrack]
}

private struct ITunesTrack: Decodable {
    let artworkUrl100: String?
}
