import Foundation
import Combine

@MainActor
class AppState: ObservableObject {
    static let shared = AppState()
    
    @Published var isAnyPlaying = false
    
    private var cancellables = Set<AnyCancellable>()
    
    private init() {}
    
    func updateFromRadioPlayer(_ radioPlayer: RadioPlayer) {
        radioPlayer.$isPlaying
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isPlaying in
                self?.updatePlayingState(radioPlaying: isPlaying)
            }
            .store(in: &cancellables)
    }
    
    func updateFromPodcastPlayer(_ podcastPlayer: PodcastPlayer) {
        podcastPlayer.$isPlaying
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isPlaying in
                self?.updatePlayingState(podcastPlaying: isPlaying)
            }
            .store(in: &cancellables)
    }
    
    private func updatePlayingState(radioPlaying: Bool? = nil, podcastPlaying: Bool? = nil) {
        // This will be called when either player changes
        // We need to check both - but since we don't have direct access here,
        // we'll handle this differently in the view
    }
}
