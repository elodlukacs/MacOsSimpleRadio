import Foundation

enum StationCategory: String, CaseIterable, Identifiable {
    case popular = "Popular"
    case hungarian = "Hungarian"
    case rock = "Rock"
    case jazz = "Jazz"
    case chillout = "Chillout"
    case classical = "Classical"

    var id: String { rawValue }
}

@MainActor
class RadioBrowserService: ObservableObject {
    @Published var stations: [RadioStation] = []
    @Published var isLoading = false
    @Published var error: String?
    @Published var selectedCategory: StationCategory = .popular
    @Published var hasMore = true

    private let baseURL = "https://de1.api.radio-browser.info"
    private let pageSize = 25
    private var currentOffset = 0
    private var currentBaseURL: String = ""
    private var currentSearchQuery: String?
    /// Incremented whenever a new category/search starts, so a slow in-flight
    /// response for the previous one can't append its stations to the new list.
    private var requestGeneration = 0

    func loadCategory(_ category: StationCategory) async {
        requestGeneration += 1
        selectedCategory = category
        currentSearchQuery = nil
        currentOffset = 0
        stations = []
        hasMore = true
        isLoading = true
        error = nil

        currentBaseURL = buildCategoryURL(category)
        await fetchPage()
    }

    func search(query: String) async {
        guard !query.isEmpty else {
            await loadCategory(selectedCategory)
            return
        }

        requestGeneration += 1
        currentSearchQuery = query
        currentOffset = 0
        stations = []
        hasMore = true
        isLoading = true
        error = nil

        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            error = "Invalid search"
            isLoading = false
            return
        }

        currentBaseURL = "\(baseURL)/json/stations/search?name=\(encoded)&hidebroken=true&order=votes&reverse=true"
        await fetchPage()
    }

    func loadMore() async {
        guard !isLoading, hasMore else { return }
        isLoading = true
        await fetchPage()
    }

    private func buildCategoryURL(_ category: StationCategory) -> String {
        switch category {
        case .popular:
            return "\(baseURL)/json/stations/topvote?hidebroken=true"
        case .hungarian:
            return "\(baseURL)/json/stations/search?countrycode=HU&hidebroken=true&order=votes&reverse=true"
        case .rock:
            return "\(baseURL)/json/stations/search?tag=rock&hidebroken=true&order=votes&reverse=true"
        case .jazz:
            return "\(baseURL)/json/stations/search?tag=jazz&hidebroken=true&order=votes&reverse=true"
        case .chillout:
            return "\(baseURL)/json/stations/search?tag=chillout&hidebroken=true&order=votes&reverse=true"
        case .classical:
            return "\(baseURL)/json/stations/search?tag=classical&hidebroken=true&order=votes&reverse=true"
        }
    }

    private func fetchPage() async {
        let generation = requestGeneration
        let separator = currentBaseURL.contains("?") ? "&" : "?"
        let urlString = "\(currentBaseURL)\(separator)limit=\(pageSize)&offset=\(currentOffset)"

        guard let url = URL(string: urlString) else {
            error = "Invalid URL"
            isLoading = false
            return
        }

        var request = URLRequest(url: url)
        request.setValue("MagyarRadio/1.0", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)

            // A category switch happened while this was in flight — drop it,
            // otherwise its stations land in the wrong list and the offset
            // advances twice.
            guard generation == requestGeneration else { return }

            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                error = "Failed to load: server returned HTTP \(http.statusCode)"
                isLoading = false
                return
            }

            let apiStations = try JSONDecoder().decode([RadioBrowserStation].self, from: data)
            stations.append(contentsOf: apiStations.compactMap { $0.toRadioStation() })
            currentOffset += pageSize
            // Count what the API returned, not what survived filtering: one
            // malformed entry would otherwise hide "Load more" permanently.
            hasMore = apiStations.count >= pageSize
        } catch {
            guard generation == requestGeneration else { return }
            self.error = "Failed to load: \(error.localizedDescription)"
        }

        isLoading = false
    }
}

private struct RadioBrowserStation: Decodable {
    let stationuuid: String
    let name: String
    let url: String
    let url_resolved: String?
    let favicon: String?
    let country: String?
    let countrycode: String?
    let tags: String?
    let bitrate: Int?
    let codec: String?
    let votes: Int?
    let lastcheckok: Int?

    func toRadioStation() -> RadioStation? {
        let streamURLString = url_resolved ?? url
        guard let streamURL = URL(string: streamURLString), !name.isEmpty else { return nil }
        let faviconURL = favicon.flatMap { $0.isEmpty ? nil : URL(string: $0) }

        return RadioStation(
            id: stationuuid,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            streamURL: streamURL,
            country: country,
            countryCode: countrycode,
            tags: tags,
            bitrate: bitrate,
            codec: codec,
            votes: votes,
            faviconURL: faviconURL
        )
    }
}
