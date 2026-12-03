import SwiftUI

@main
struct MagyarRadioApp: App {
    @StateObject private var player: RadioPlayer
    @StateObject private var sleepTimer: SleepTimer
    @StateObject private var podcastPlayer: PodcastPlayer
    @StateObject private var hotkeyManager: HotkeyManager
    @StateObject private var library: StationLibrary
    @StateObject private var coordinator: PlaybackCoordinator

    init() {
        let radioPlayer = RadioPlayer()
        let podcast = PodcastPlayer()
        let playbackCoordinator = PlaybackCoordinator()
        playbackCoordinator.connect(radioPlayer: radioPlayer, podcastPlayer: podcast)

        let stationLibrary = StationLibrary()
        stationLibrary.radioPlayer = radioPlayer

        // The app remembers the last station but used to come back with
        // "No station selected"; restore the selection without auto-playing.
        if let lastId = UserDefaults.standard.string(forKey: "lastStationId"),
           let last = stationLibrary.stations.first(where: { $0.id == lastId }) {
            radioPlayer.currentStation = last
        }

        _player = StateObject(wrappedValue: radioPlayer)
        _podcastPlayer = StateObject(wrappedValue: podcast)
        _coordinator = StateObject(wrappedValue: playbackCoordinator)
        _library = StateObject(wrappedValue: stationLibrary)
        _sleepTimer = StateObject(wrappedValue: SleepTimer(coordinator: playbackCoordinator))
        _hotkeyManager = StateObject(wrappedValue: HotkeyManager(radioPlayer: radioPlayer, library: stationLibrary))
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView(
                player: player,
                sleepTimer: sleepTimer,
                podcastPlayer: podcastPlayer,
                library: library,
                coordinator: coordinator
            )
            .onAppear {
                hotkeyManager.start()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: (player.isPlaying || podcastPlayer.isPlaying)
                      ? "antenna.radiowaves.left.and.right"
                      : "antenna.radiowaves.left.and.right.slash")
                    .symbolRenderingMode(.hierarchical)
            }
        }
        .menuBarExtraStyle(.window)
    }
}
