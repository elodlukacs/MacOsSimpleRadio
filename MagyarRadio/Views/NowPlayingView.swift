import SwiftUI

struct NowPlayingView: View {
    @ObservedObject var player: RadioPlayer
    @StateObject private var artworkService = ArtworkService()
    /// Drives the single ring that ripples off the status dot when playback
    /// starts. Resting at `true` keeps the ring invisible.
    @State private var didPing = true

    var body: some View {
        VStack(spacing: 8) {
            if let station = player.currentStation {
                HStack(spacing: 6) {
                    statusDot

                    ZStack(alignment: .leading) {
                        Text(statusLabel)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)
                            .tracking(0.5)
                            .id(statusLabel)
                            .transition(.rise)
                    }

                    Spacer()
                }

                HStack(spacing: 10) {
                    // Album artwork
                    if player.nowPlayingTitle != nil {
                        artworkView
                            .transition(.pop)
                    }

                    // Keyed on the track so each new song slides in over the
                    // last one instead of the text just changing underneath.
                    ZStack(alignment: .leading) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(player.nowPlayingTitle ?? station.name)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)

                            if player.nowPlayingTitle != nil {
                                Text(station.name)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .id(trackKey)
                        .transition(.rise)
                    }

                    Spacer(minLength: 8)

                    connectionIndicator
                        .transition(.pop)
                }
            } else {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("No station selected")
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                        Text("Choose a station above")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.primary.opacity(0.04))
        )
        .padding(.horizontal, 8)
        .animation(Motion.gentle, value: trackKey)
        .animation(Motion.snappy, value: statusLabel)
        .animation(Motion.snappy, value: player.isPlaying)
        .onChange(of: player.isPlaying) { isPlaying in
            guard isPlaying else { return }
            ping()
        }
        .onChange(of: player.nowPlayingTitle) { newTitle in
            artworkService.fetchArtwork(for: newTitle)
        }
        .onAppear {
            artworkService.fetchArtwork(for: player.nowPlayingTitle)
        }
    }

    private var trackKey: String {
        "\(player.currentStation?.id ?? "")|\(player.nowPlayingTitle ?? "")"
    }

    private var statusDot: some View {
        ZStack {
            Circle()
                .stroke(Color.green, lineWidth: 1)
                .frame(width: 6, height: 6)
                .scaleEffect(didPing ? 2.8 : 1)
                .opacity(didPing ? 0 : 0.7)

            Circle()
                .fill(player.isPlaying ? Color.green : Color.orange)
                .frame(width: 6, height: 6)
        }
    }

    private func ping() {
        guard !Motion.reduceMotion else { return }
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { didPing = false }
        // Next runloop, or the reset and the ripple collapse into one frame.
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.9)) { didPing = true }
        }
    }

    private var artworkView: some View {
        Group {
            if let url = artworkService.artworkURL {
                AsyncImage(url: url, transaction: Motion.imageLoad) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .transition(.opacity)
                    case .failure:
                        artworkPlaceholder
                    default:
                        if artworkService.isLoading {
                            ProgressView()
                                .controlSize(.small)
                                .frame(width: 48, height: 48)
                        } else {
                            artworkPlaceholder
                        }
                    }
                }
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                artworkPlaceholder
            }
        }
    }

    private var artworkPlaceholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.secondary.opacity(0.1))
            Image(systemName: "music.note")
                .font(.system(size: 18))
                .foregroundStyle(.secondary.opacity(0.5))
        }
        .frame(width: 48, height: 48)
    }

    private var statusLabel: String {
        switch player.connectionState {
        case .connecting: return "Connecting"
        case .connected: return player.isPlaying ? "Now Playing" : "Paused"
        case .error: return "Error"
        case .idle: return "Idle"
        }
    }

    @ViewBuilder
    private var connectionIndicator: some View {
        switch player.connectionState {
        case .connecting:
            ProgressView()
                .controlSize(.small)
        case .error:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 16))
                .foregroundStyle(.orange)
        default:
            EmptyView()
        }
    }
}
