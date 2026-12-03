import SwiftUI

struct DiscoverView: View {
    @ObservedObject var player: RadioPlayer
    @ObservedObject var library: StationLibrary
    @StateObject private var service = RadioBrowserService()
    @State private var searchText = ""

    var body: some View {
        VStack(spacing: 0) {
            // Search bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                TextField("Search radio stations...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .onSubmit {
                        Task { await service.search(query: searchText) }
                    }

                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                        Task { await service.loadCategory(service.selectedCategory) }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.pressable)
                    .transition(.pop)
                }
            }
            .animation(Motion.snappy, value: searchText.isEmpty)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.secondary.opacity(0.1))
            )
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 6)

            // Category chips
            HorizontalScrollView {
                HStack(spacing: 5) {
                    ForEach(StationCategory.allCases) { category in
                        CategoryChip(
                            title: category.rawValue,
                            isSelected: service.selectedCategory == category && searchText.isEmpty
                        ) {
                            searchText = ""
                            Task { await service.loadCategory(category) }
                        }
                    }
                }
                .padding(.horizontal, 10)
            }
            .frame(height: 28)
            .padding(.bottom, 6)

            Divider()
                .padding(.horizontal, 8)

            // Content
            ZStack {
                if service.isLoading && service.stations.isEmpty {
                    loadingView
                        .transition(.opacity)
                } else if let error = service.error {
                    errorView(error)
                        .transition(.rise)
                } else if service.stations.isEmpty {
                    emptyView
                        .transition(.rise)
                } else {
                    stationList
                        .transition(.opacity)
                }
            }
            .frame(maxHeight: .infinity)
            .animation(Motion.fade, value: contentState)
        }
        .task {
            await service.loadCategory(.popular)
        }
    }

    private var contentState: Int {
        if service.isLoading && service.stations.isEmpty { return 0 }
        if service.error != nil { return 1 }
        return service.stations.isEmpty ? 2 : 3
    }

    private var stationList: some View {
        ScrollView {
            LazyVStack(spacing: 3) {
                ForEach(service.stations) { station in
                    DiscoverStationRow(
                        station: station,
                        isPlaying: player.currentStation?.id == station.id && player.isPlaying,
                        isSelected: player.currentStation?.id == station.id,
                        isSaved: library.contains(station),
                        onTap: { player.play(station: station) },
                        onToggleSave: { library.toggle(station) }
                    )
                    .transition(.opacity)
                }

                if service.hasMore {
                    Button {
                        Task { await service.loadMore() }
                    } label: {
                        HStack(spacing: 6) {
                            if service.isLoading {
                                ProgressView()
                                    .scaleEffect(0.6)
                            }
                            Text("Load more")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color.primary.opacity(0.04))
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(service.isLoading)
                    .pointingHandCursor()
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .animation(Motion.fade, value: service.stations)
        }
    }

    private var loadingView: some View {
        VStack(spacing: 8) {
            Spacer()
            ProgressView()
                .scaleEffect(0.8)
            Text("Loading...")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer()
        }
    }

    private func errorView(_ error: String) -> some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 24))
                .foregroundStyle(.secondary)
            Text("Something went wrong")
                .font(.system(size: 13, weight: .medium))
            Text(error)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
            Button("Retry") {
                Task { await service.loadCategory(service.selectedCategory) }
            }
            .font(.system(size: 12))
            .buttonStyle(.plain)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.accentColor.opacity(0.15))
            )
            Spacer()
        }
    }

    private var emptyView: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "radio")
                .font(.system(size: 24))
                .foregroundStyle(.secondary)
            Text("No results")
                .font(.system(size: 13, weight: .medium))
            Text("Try a different search")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Spacer()
        }
    }
}

// MARK: - Category Chip

private struct CategoryChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? Color.accentColor : (isHovering ? Color.primary : Color.secondary))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(isSelected ? Color.accentColor.opacity(0.15) : (isHovering ? Color.secondary.opacity(0.1) : Color.primary.opacity(0.05)))
                )
                .contentShape(Rectangle())
                .animation(Motion.hover, value: isHovering)
                .animation(Motion.snappy, value: isSelected)
        }
        .buttonStyle(.pressable)
        .pointingHandCursor { isHovering = $0 }
    }
}

// MARK: - Station Row

private struct DiscoverStationRow: View {
    let station: RadioStation
    let isPlaying: Bool
    let isSelected: Bool
    let isSaved: Bool
    let onTap: () -> Void
    let onToggleSave: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 10) {
                // Favicon or default icon
                stationIcon

                // Station info
                VStack(alignment: .leading, spacing: 2) {
                    Text(station.name)
                        .font(.system(size: 12, weight: isPlaying ? .semibold : .regular))
                        .foregroundStyle(isPlaying ? .primary : .secondary)
                        .lineLimit(1)

                    HStack(spacing: 5) {
                        if let cc = station.countryCode, !cc.isEmpty {
                            BadgeView(text: cc.uppercased(), color: .blue)
                        }
                        if let bitrate = station.bitrate, bitrate > 0,
                           let codec = station.codec, !codec.isEmpty {
                            BadgeView(text: "\(bitrate) \(codec)", color: .purple)
                        } else if let codec = station.codec, !codec.isEmpty {
                            BadgeView(text: codec, color: .purple)
                        }
                        if let votes = station.votes, votes > 0 {
                            HStack(spacing: 2) {
                                Image(systemName: "heart.fill")
                                    .font(.system(size: 7))
                                Text("\(votes)")
                                    .font(.system(size: 9))
                            }
                            .foregroundStyle(.pink.opacity(0.7))
                        }
                    }
                }

                Spacer()

                // Add to / remove from the Radio tab
                Button(action: onToggleSave) {
                    Image(systemName: isSaved ? "checkmark.circle.fill" : "plus.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(isSaved ? Color.accentColor : (isHovering ? Color.primary : Color.secondary))
                        .symbolReplaceTransition()
                        .bounce(on: isSaved)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .help(isSaved ? "Remove from Radio tab" : "Add to Radio tab")

                // Play indicator
                Image(systemName: isPlaying ? "waveform" : "play.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(isPlaying ? AnyShapeStyle(.green) : (isHovering ? AnyShapeStyle(.primary) : AnyShapeStyle(.tertiary)))
                    .symbolReplaceTransition()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isSelected ? Color.green.opacity(0.1) : (isHovering ? Color.secondary.opacity(0.08) : Color.clear))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(isSelected ? Color.green.opacity(0.3) : Color.clear, lineWidth: 1)
                    )
            )
            .animation(Motion.hover, value: isHovering)
            .animation(Motion.snappy, value: isSelected)
            .animation(Motion.snappy, value: isPlaying)
            .animation(Motion.snappy, value: isSaved)
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.98))
        .pointingHandCursor { isHovering = $0 }
    }

    private var stationIcon: some View {
        Group {
            if let faviconURL = station.faviconURL {
                AsyncImage(url: faviconURL, transaction: Motion.imageLoad) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .transition(.opacity)
                    default:
                        defaultIcon
                    }
                }
                .frame(width: 28, height: 28)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            } else {
                defaultIcon
            }
        }
    }

    private var defaultIcon: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.secondary.opacity(0.08))
            Image(systemName: "radio")
                .font(.system(size: 12))
                .foregroundStyle(.secondary.opacity(0.5))
        }
        .frame(width: 28, height: 28)
    }
}

// MARK: - Horizontal Scroll View (mouse wheel + drag support)

private struct HorizontalScrollView<Content: View>: NSViewRepresentable {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = HorizontalNSScrollView()
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.drawsBackground = false
        scrollView.horizontalScrollElasticity = .allowed
        scrollView.verticalScrollElasticity = .none

        let hostingView = NSHostingView(rootView: content)
        hostingView.translatesAutoresizingMaskIntoConstraints = false

        let documentView = NSView()
        documentView.translatesAutoresizingMaskIntoConstraints = false
        documentView.addSubview(hostingView)

        scrollView.documentView = documentView

        NSLayoutConstraint.activate([
            hostingView.leadingAnchor.constraint(equalTo: documentView.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: documentView.trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: documentView.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: documentView.bottomAnchor),
            documentView.heightAnchor.constraint(equalTo: scrollView.heightAnchor),
        ])

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        if let hostingView = scrollView.documentView?.subviews.first as? NSHostingView<Content> {
            hostingView.rootView = content
        }
    }
}

private class HorizontalNSScrollView: NSScrollView {
    override func scrollWheel(with event: NSEvent) {
        if abs(event.deltaX) > abs(event.deltaY) {
            super.scrollWheel(with: event)
        } else {
            // Convert vertical scroll to horizontal
            let converted = event.cgEvent.flatMap { cgEvent -> NSEvent? in
                cgEvent.setDoubleValueField(.scrollWheelEventDeltaAxis2, value: cgEvent.getDoubleValueField(.scrollWheelEventDeltaAxis1))
                cgEvent.setDoubleValueField(.scrollWheelEventDeltaAxis1, value: 0)
                return NSEvent(cgEvent: cgEvent)
            }
            if let converted = converted {
                super.scrollWheel(with: converted)
            } else {
                super.scrollWheel(with: event)
            }
        }
    }
}

// MARK: - Badge

private struct BadgeView: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 9, weight: .medium))
            .foregroundStyle(color.opacity(0.8))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(color.opacity(0.1))
            )
    }
}
