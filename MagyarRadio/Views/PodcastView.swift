import SwiftUI

struct PodcastView: View {
    @ObservedObject var podcastPlayer: PodcastPlayer
    @StateObject private var service = PodcastService(show: .balazsek)
    @State private var searchText = ""
    @State private var selectedEpisode: PodcastEpisode?
    @State private var refreshTurns = 0.0
    
    private var player: PodcastPlayer { podcastPlayer }

    var body: some View {
        VStack(spacing: 0) {
            headerView
            
            Divider()
            
            ZStack {
                if service.isLoading && service.episodes.isEmpty {
                    loadingView
                        .transition(.opacity)
                } else if let error = service.error {
                    errorView(error)
                        .transition(.rise)
                } else if service.episodes.isEmpty {
                    emptyView
                        .transition(.rise)
                } else {
                    episodeList
                        .transition(.opacity)
                }
            }
            .frame(maxHeight: .infinity)
            .animation(Motion.fade, value: contentState)
            
            if let playbackError = player.error {
                VStack(spacing: 0) {
                    Divider()
                    playbackErrorBar(playbackError)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            if let episode = player.currentEpisode {
                VStack(spacing: 0) {
                    Divider()
                    nowPlayingBar(episode: episode)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.snappy, value: player.error)
        .animation(Motion.snappy, value: player.currentEpisode?.id)
        .task {
            await service.loadEpisodes()
        }
    }

    private var contentState: Int {
        if service.isLoading && service.episodes.isEmpty { return 0 }
        if service.error != nil { return 1 }
        return service.episodes.isEmpty ? 2 : 3
    }

    /// A dead enclosure URL used to leave the player stuck on a silent 0:00
    /// with no explanation; `PodcastPlayer` now reports it here.
    private func playbackErrorBar(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(.orange)

            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(2)

            Spacer(minLength: 4)

            Button {
                player.error = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.orange.opacity(0.08))
    }

    private var headerView: some View {
        HStack {
            Text("Balázsék")
                .font(.headline)
            
            Spacer()
            
            HStack(spacing: 12) {
                Button {
                    withAnimation(Motion.gentle) { refreshTurns += 1 }
                    Task {
                        // Refresh should refetch the feed, not just re-filter
                        // what's already in memory.
                        await service.loadEpisodes(searchQuery: searchText, refresh: true)
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12))
                        .rotationEffect(.degrees(refreshTurns * 360))
                }
                .buttonStyle(.pressable)
                
                TextField("Search...", text: $searchText)
                    .textFieldStyle(.plain)
                    .frame(width: 150)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.secondary.opacity(0.1))
                    .cornerRadius(4)
                    .onSubmit {
                        Task {
                            await service.search(query: searchText)
                        }
                    }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private var loadingView: some View {
        VStack {
            Spacer()
            ProgressView()
                .scaleEffect(0.8)
            Text("Loading...")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
    }

    private func errorView(_ error: String) -> some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("Something went wrong")
                .font(.headline)
            Text(error)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Retry") {
                Task {
                    await service.loadEpisodes()
                }
            }
            .buttonStyle(.bordered)
            Spacer()
        }
        .padding()
    }

    private var emptyView: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "waveform")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("No podcasts")
                .font(.headline)
            Text("No episodes available in the last 30 days")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
    }

    private var episodeList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(service.episodes) { episode in
                        EpisodeRowView(
                            episode: episode,
                            isPlaying: player.currentEpisode?.id == episode.id && player.isPlaying,
                            isSelected: player.currentEpisode?.id == episode.id
                        ) {
                            player.play(episode: episode)
                        }
                        .id(episode.id)
                        .transition(.opacity)
                    }
                    
                    if service.hasMoreEpisodes {
                        Button {
                            Task {
                                await service.loadMore()
                            }
                        } label: {
                            HStack {
                                if service.isLoading {
                                    ProgressView()
                                        .scaleEffect(0.6)
                                }
                                Text("Load more")
                                    .font(.caption)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        .disabled(service.isLoading)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .animation(Motion.fade, value: service.episodes)
            }
        }
    }

    private func nowPlayingBar(episode: PodcastEpisode) -> some View {
        VStack(spacing: 8) {
            if player.duration > 0 {
                SeekBar(
                    currentTime: player.currentTime,
                    total: player.duration,
                    onSeek: { player.seek(to: $0) }
                )
            }
            
            HStack(spacing: 10) {
                ZStack(alignment: .leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(episode.title)
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                        Text(episode.formattedDate)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .id(episode.id)
                    .transition(.rise)
                }

                Spacer()
                
                HStack(spacing: 16) {
                    Button {
                        let newTime = max(0, player.currentTime - 15)
                        player.seek(to: newTime)
                    } label: {
                        Image(systemName: "gobackward.15")
                            .font(.system(size: 14))
                    }
                    .buttonStyle(PressableButtonStyle(pressedScale: 0.85))
                    
                    Button {
                        if player.isPlaying {
                            player.pause()
                        } else {
                            player.resume()
                        }
                    } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 18))
                            .symbolReplaceTransition()
                            .animation(Motion.snappy, value: player.isPlaying)
                    }
                    .buttonStyle(PressableButtonStyle(pressedScale: 0.85))
                    
                    Button {
                        let newTime = min(player.duration, player.currentTime + 30)
                        player.seek(to: newTime)
                    } label: {
                        Image(systemName: "goforward.30")
                            .font(.system(size: 14))
                    }
                    .buttonStyle(PressableButtonStyle(pressedScale: 0.85))
                    
                    Button {
                        player.stop()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(PressableButtonStyle(pressedScale: 0.85))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .animation(Motion.gentle, value: episode.id)
        }
        .background(Color.secondary.opacity(0.05))
    }
}

struct SeekBar: View {
    let currentTime: TimeInterval
    let total: TimeInterval
    let onSeek: (TimeInterval) -> Void

    @State private var isDragging = false
    @State private var isHovering = false
    @State private var scrubTime: TimeInterval = 0

    /// The track swells a little under the pointer so it reads as grabbable.
    private var trackHeight: CGFloat { isHovering || isDragging ? 6 : 4 }

    /// While dragging, follow the finger; otherwise follow the player. Seeking
    /// on every drag tick queued dozens of AVPlayer seeks and made the thumb
    /// fight the lagging `currentTime`.
    private var displayedTime: TimeInterval {
        isDragging ? scrubTime : currentTime
    }

    private var progress: Double {
        guard total > 0, displayedTime.isFinite else { return 0 }
        return min(max(displayedTime / total, 0), 1)
    }

    private func formatTime(_ time: TimeInterval) -> String {
        guard time.isFinite, time >= 0 else { return "0:00" }
        let total = Int(time)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60

        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    private func time(at x: CGFloat, width: CGFloat) -> TimeInterval {
        guard width > 0 else { return 0 }
        return min(max(Double(x / width), 0), 1) * total
    }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    // Track background
                    Capsule()
                        .fill(Color.secondary.opacity(0.2))
                        .frame(height: trackHeight)
                    
                    // Progress fill
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: geometry.size.width * progress, height: trackHeight)
                    
                    // Thumb
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 12, height: 12)
                        .shadow(color: .black.opacity(0.2), radius: 1.5, y: 0.5)
                        .scaleEffect(isDragging ? 1 : (isHovering ? 0.75 : 0.3))
                        .opacity(isDragging || isHovering ? 1 : 0)
                        .offset(x: (geometry.size.width - 12) * progress)
                }
                .contentShape(Rectangle())
                .onHover { isHovering = $0 }
                .animation(Motion.snappy, value: isHovering)
                .animation(Motion.snappy, value: isDragging)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            isDragging = true
                            scrubTime = time(at: gesture.location.x, width: geometry.size.width)
                        }
                        .onEnded { gesture in
                            let target = time(at: gesture.location.x, width: geometry.size.width)
                            scrubTime = target
                            isDragging = false
                            onSeek(target)
                        }
                )
            }
            .frame(height: 12)
            
            HStack {
                Text(formatTime(displayedTime))
                    .font(.system(size: 9))
                    .monospacedDigit()
                    .foregroundStyle(isDragging ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
                Spacer()
                Text(formatTime(total))
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
    }
}

struct EpisodeRowView: View {
    let episode: PodcastEpisode
    let isPlaying: Bool
    let isSelected: Bool
    let onTap: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                ZStack {
                    // Static halo — see the note in StationPickerView about
                    // repeatForever animations pinning the render loop.
                    if isPlaying {
                        Circle()
                            .fill(Color.green.opacity(0.25))
                            .frame(width: 16, height: 16)
                            .transition(.pop)
                    }

                    Circle()
                        .fill(isPlaying ? Color.green : Color.secondary.opacity(0.3))
                        .frame(width: 8, height: 8)
                }
                .frame(width: 16, height: 16)

                VStack(alignment: .leading, spacing: 2) {
                    Text(episode.title)
                        .font(.system(size: 12, weight: isPlaying ? .semibold : .regular))
                        .foregroundStyle(isPlaying ? .primary : .secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    
                    HStack(spacing: 8) {
                        Text(episode.formattedDate)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        
                        if let duration = episode.formattedDuration {
                            Text("•")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                            Text(duration)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Spacer()

                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(isPlaying ? .green : .secondary)
                    .symbolReplaceTransition()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? Color.green.opacity(0.1) : (isHovering ? Color.secondary.opacity(0.1) : Color.clear))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(isSelected ? Color.green.opacity(0.3) : Color.clear, lineWidth: 1)
                    )
            )
            .animation(Motion.hover, value: isHovering)
            .animation(Motion.snappy, value: isSelected)
            .animation(Motion.snappy, value: isPlaying)
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.98))
        .pointingHandCursor { isHovering = $0 }
    }
}
