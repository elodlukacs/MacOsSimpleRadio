import AppKit
import Carbon.HIToolbox

final class HotkeyManager: ObservableObject {
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private weak var radioPlayer: RadioPlayer?
    private weak var library: StationLibrary?

    init(radioPlayer: RadioPlayer, library: StationLibrary) {
        self.radioPlayer = radioPlayer
        self.library = library
    }

    /// Idempotent: `start()` is called every time the popover appears, and
    /// installing a second pair of monitors would leak the first pair and make
    /// every shortcut fire once per install.
    func start() {
        guard globalMonitor == nil, localMonitor == nil else { return }

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKey(event)
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if self?.handleKey(event) == true {
                return nil
            }
            return event
        }
    }

    func stop() {
        if let m = globalMonitor { NSEvent.removeMonitor(m) }
        if let m = localMonitor { NSEvent.removeMonitor(m) }
        globalMonitor = nil
        localMonitor = nil
    }

    deinit {
        stop()
    }

    @discardableResult
    private func handleKey(_ event: NSEvent) -> Bool {
        let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let cmdShift: NSEvent.ModifierFlags = [.command, .shift]

        guard mods == cmdShift else { return false }

        switch Int(event.keyCode) {
        case kVK_ANSI_P:
            togglePlayPause()
            return true
        case kVK_RightArrow:
            cycleStation(forward: true)
            return true
        case kVK_LeftArrow:
            cycleStation(forward: false)
            return true
        default:
            return false
        }
    }

    private func togglePlayPause() {
        guard let player = radioPlayer else { return }
        // NSEvent monitors fire on the main thread, so the library — which is
        // @MainActor — can be read directly.
        MainActor.assumeIsolated {
            if player.isPlaying {
                player.pause()
            } else if player.currentStation != nil {
                player.resume()
            } else {
                // No built-in fallback: an empty library means the user
                // removed everything, and resurrecting Rádió 1 here would
                // contradict the "No stations" empty state.
                let stations = self.library?.stations ?? []
                let lastId = UserDefaults.standard.string(forKey: "lastStationId")
                guard let station = stations.first(where: { $0.id == lastId }) ?? stations.first else { return }
                player.play(station: station)
            }
        }
    }

    private func cycleStation(forward: Bool) {
        guard let player = radioPlayer else { return }
        MainActor.assumeIsolated {
            let stations = self.library?.stations ?? []
            guard !stations.isEmpty else { return }
            let currentIndex = stations.firstIndex(where: { $0.id == player.currentStation?.id }) ?? -1
            let nextIndex: Int
            if forward {
                nextIndex = (currentIndex + 1) % stations.count
            } else {
                nextIndex = (currentIndex - 1 + stations.count) % stations.count
            }
            player.play(station: stations[nextIndex])
        }
    }
}
