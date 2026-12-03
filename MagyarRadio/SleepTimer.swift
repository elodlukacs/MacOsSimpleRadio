import Combine
import Foundation

final class SleepTimer: ObservableObject {
    @Published var isActive = false
    @Published var remainingSeconds: Int = 0

    static let presets: [Int] = [15, 30, 60, 90] // minutes

    private var timer: AnyCancellable?
    private weak var coordinator: PlaybackCoordinator?

    init(coordinator: PlaybackCoordinator) {
        self.coordinator = coordinator
    }

    var formattedRemaining: String {
        let minutes = remainingSeconds / 60
        let seconds = remainingSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    func start(minutes: Int) {
        cancel()
        remainingSeconds = minutes * 60
        isActive = true

        timer = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in
                guard let self = self else { return }
                // Fire on the tick that reaches zero rather than sitting at
                // 0:00 for a full extra second.
                if self.remainingSeconds > 1 {
                    self.remainingSeconds -= 1
                } else {
                    // Whatever is actually playing — previously a timer set
                    // during a podcast expired with the audio still running.
                    self.coordinator?.pauseActive()
                    self.cancel()
                }
            }
    }

    func cancel() {
        timer?.cancel()
        timer = nil
        isActive = false
        remainingSeconds = 0
    }
}
