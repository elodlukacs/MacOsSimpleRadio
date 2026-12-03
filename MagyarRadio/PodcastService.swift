import Foundation

@MainActor
class PodcastService: ObservableObject {
    @Published var episodes: [PodcastEpisode] = []
    @Published var isLoading = true
    @Published var error: String?
    @Published var hasMoreEpisodes = true
    @Published var allEpisodes: [PodcastEpisode] = []
    @Published var filteredAllEpisodes: [PodcastEpisode] = []

    private let show: PodcastShow
    private var currentPage = 0
    private let pageSize = 10
    private let calendar = Calendar.current
    private let parser = RSSParser()
    private var isFetching = false

    init(show: PodcastShow) {
        self.show = show
    }

    func loadEpisodes(searchQuery: String? = nil, refresh: Bool = false) async {
        if refresh || allEpisodes.isEmpty {
            await fetchFeed(searchQuery: searchQuery)
        } else {
            await appendNextPage()
        }
    }

    func loadMore() async {
        await appendNextPage()
    }

    func search(query: String) async {
        if allEpisodes.isEmpty {
            await loadEpisodes(searchQuery: query, refresh: true)
        } else {
            applyFilter(query: query)
        }
    }

    // MARK: - Private

    private func fetchFeed(searchQuery: String?) async {
        if isFetching { return }
        isFetching = true
        isLoading = true
        error = nil

        let result: Result<[PodcastEpisode], Error> = await withCheckedContinuation { continuation in
            parser.parse(url: show.feedURL) { result in
                continuation.resume(returning: result)
            }
        }

        isFetching = false
        isLoading = false

        switch result {
        case .success(let fetched):
            allEpisodes = fetched
            applyFilter(query: searchQuery)
        case .failure(let failure):
            // Previously every failure was swallowed and surfaced as an empty
            // "no episodes" state with no retry affordance.
            error = failure.localizedDescription
            hasMoreEpisodes = false
        }
    }

    /// Single implementation of paging — `loadEpisodes` and `loadMore` both
    /// used to carry their own near-identical copy.
    private func appendNextPage() async {
        guard !isLoading else { return }

        let startIndex = currentPage * pageSize
        guard startIndex < filteredAllEpisodes.count else {
            hasMoreEpisodes = false
            return
        }

        let endIndex = min(startIndex + pageSize, filteredAllEpisodes.count)
        episodes.append(contentsOf: filteredAllEpisodes[startIndex..<endIndex])
        currentPage += 1
        hasMoreEpisodes = endIndex < filteredAllEpisodes.count
    }

    private func applyFilter(query: String?) {
        let normalized = (query?.isEmpty ?? true) ? nil : query
        filteredAllEpisodes = filterEpisodesUnpaged(searchQuery: normalized)
        episodes = Array(filteredAllEpisodes.prefix(pageSize))
        hasMoreEpisodes = filteredAllEpisodes.count > pageSize
        currentPage = 1
    }

    private func filterEpisodesUnpaged(searchQuery: String?) -> [PodcastEpisode] {
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        var filtered = allEpisodes.filter { $0.publishedDate >= thirtyDaysAgo }

        if let query = searchQuery, !query.isEmpty {
            filtered = filtered.filter {
                $0.title.localizedCaseInsensitiveContains(query) ||
                $0.description.localizedCaseInsensitiveContains(query)
            }
        }

        return filtered.sorted { $0.publishedDate > $1.publishedDate }
    }
}
