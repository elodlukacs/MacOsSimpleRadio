import SwiftUI

enum ContentTab: String, CaseIterable {
    case radio = "Radio"
    case podcast = "Podcast"
    case discover = "Discover"

    var index: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

struct MenuBarView: View {
    @ObservedObject var player: RadioPlayer
    @ObservedObject var sleepTimer: SleepTimer
    @ObservedObject var podcastPlayer: PodcastPlayer
    @ObservedObject var library: StationLibrary
    @ObservedObject var coordinator: PlaybackCoordinator
    @State private var selectedTab: ContentTab = .radio
    /// +1 when moving right through the tabs, -1 when moving left, so the
    /// incoming content slides in from the side it lives on.
    @State private var tabDirection: CGFloat = 1
    @Namespace private var tabNamespace

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(alignment: .center) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tint)
                    .bounce(on: player.isPlaying)

                Text("MagyarRádió")
                    .font(.system(size: 13, weight: .bold))

                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 10)

            // Tab selector
            HStack(spacing: 4) {
                ForEach(ContentTab.allCases, id: \.self) { tab in
                    TabButton(
                        title: tab.rawValue,
                        isSelected: selectedTab == tab,
                        namespace: tabNamespace,
                        action: { select(tab) }
                    )
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 8)

            // Content based on selected tab. The ZStack lets the outgoing and
            // incoming tabs overlap while they crossfade.
            ZStack {
                tabContent
                    .id(selectedTab)
                    .transition(tabTransition)
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .clipped()
        }
        .frame(width: 320, height: 640)
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case .radio:
            radioContent
        case .podcast:
            PodcastView(podcastPlayer: podcastPlayer)
        case .discover:
            DiscoverView(player: player, library: library)
        }
    }

    private var tabTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(x: 14 * tabDirection)),
            removal: .opacity.combined(with: .offset(x: -8 * tabDirection))
        )
    }

    private func select(_ tab: ContentTab) {
        guard tab != selectedTab else { return }
        tabDirection = tab.index > selectedTab.index ? 1 : -1
        withAnimation(Motion.gentle) {
            selectedTab = tab
        }
    }

    private var radioContent: some View {
        VStack(spacing: 0) {
            // Station selector
            StationPickerView(player: player, library: library)
                .padding(.horizontal, 8)

            Spacer().frame(height: 10)

            // Now Playing
            NowPlayingView(player: player)

            Spacer().frame(height: 10)

            // Sleep Timer
            SleepTimerView(sleepTimer: sleepTimer)

            Divider()
                .padding(.horizontal, 12)
                .padding(.vertical, 6)

            // Volume
            VolumeSlider(coordinator: coordinator)
                .padding(.horizontal, 14)
                .padding(.bottom, 10)

            // Play / Stop button
            PlayStopButton(player: player, library: library)
                .padding(.horizontal, 14)

            Spacer().frame(height: 12)

            // Soaks up the taller popover so Quit stays pinned to the bottom.
            Spacer(minLength: 0)

            Divider()
                .padding(.horizontal, 12)

            // Quit
            Button {
                player.stop()
                NSApplication.shared.terminate(nil)
            } label: {
                HStack {
                    Text("Quit MagyarRadio")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("⌘Q")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut("q", modifiers: .command)
            .pointingHandCursor()
            .padding(.bottom, 4)
        }
    }
}

struct PlayStopButton: View {
    @ObservedObject var player: RadioPlayer
    @ObservedObject var library: StationLibrary
    @State private var isHovering = false

    var body: some View {
        Button {
            if player.isPlaying {
                player.stop()
            } else if let station = player.currentStation {
                player.play(station: station)
            } else if let first = library.stations.first {
                player.play(station: first)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: player.isPlaying ? "stop.fill" : "play.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .symbolReplaceTransition()

                Text(player.isPlaying ? "Stop" : "Play")
                    .font(.system(size: 13, weight: .semibold))
                    .contentTransition(.opacity)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(player.isPlaying
                          ? Color.red.opacity(isHovering ? 0.25 : 0.15)
                          : Color.accentColor.opacity(isHovering ? 0.25 : 0.15))
            )
            .foregroundStyle(player.isPlaying ? .red : .accentColor)
            .contentShape(Rectangle())
            .animation(Motion.hover, value: isHovering)
            .animation(Motion.snappy, value: player.isPlaying)
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.98))
        .disabled(!canPlay)
        .opacity(canPlay ? 1 : 0.4)
        .animation(Motion.fade, value: canPlay)
        .pointingHandCursor { isHovering = $0 }
    }

    /// Nothing to start when the library is empty and no station is loaded.
    private var canPlay: Bool {
        player.isPlaying || player.currentStation != nil || !library.stations.isEmpty
    }
}

/// Shared by radio and podcast — both players read it from the coordinator.
private struct VolumeSlider: View {
    @ObservedObject var coordinator: PlaybackCoordinator
    @State private var volumeBeforeMute: Float = 1.0

    var body: some View {
        HStack(spacing: 8) {
            Button {
                if coordinator.volume > 0 {
                    volumeBeforeMute = coordinator.volume
                    coordinator.volume = 0
                } else {
                    coordinator.volume = volumeBeforeMute > 0 ? volumeBeforeMute : 1.0
                }
            } label: {
                Image(systemName: speakerSymbol)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .symbolReplaceTransition()
                    .frame(width: 14)
                    .contentShape(Rectangle())
                    .animation(Motion.snappy, value: speakerSymbol)
            }
            .buttonStyle(.pressable)
            .help(coordinator.volume > 0 ? "Mute" : "Unmute")
            .pointingHandCursor()

            Slider(
                value: Binding(
                    get: { Double(coordinator.volume) },
                    set: { coordinator.volume = Float($0) }
                ),
                in: 0...1
            )
            .controlSize(.small)

            Text("\(Int((coordinator.volume * 100).rounded()))%")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.tertiary)
                .frame(width: 30, alignment: .trailing)
        }
    }

    private var speakerSymbol: String {
        switch coordinator.volume {
        case 0: return "speaker.slash.fill"
        case ..<0.34: return "speaker.fill"
        case ..<0.67: return "speaker.wave.1.fill"
        default: return "speaker.wave.2.fill"
        }
    }
}

private struct TabButton: View {
    let title: String
    let isSelected: Bool
    let namespace: Namespace.ID
    let action: () -> Void
    @State private var isHovering = false
    
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? .primary : (isHovering ? .primary : .secondary))
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background {
                    ZStack {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(isHovering && !isSelected ? Color.secondary.opacity(0.1) : Color.clear)

                        // One pill shared across the tabs, so selection
                        // glides between them rather than blinking.
                        if isSelected {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.accentColor.opacity(0.15))
                                .matchedGeometryEffect(id: "selectedTab", in: namespace)
                        }
                    }
                }
                .contentShape(Rectangle())
                .animation(Motion.hover, value: isHovering)
        }
        .buttonStyle(.plain)
        .pointingHandCursor { isHovering = $0 }
    }
}
