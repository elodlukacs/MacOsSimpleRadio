import SwiftUI
import UniformTypeIdentifiers

struct StationPickerView: View {
    @ObservedObject var player: RadioPlayer
    @ObservedObject var library: StationLibrary

    @State private var renamingID: String?
    @State private var draftName = ""
    @FocusState private var renameFieldFocused: Bool

    /// Keeps the list from pushing Now Playing and the controls off the
    /// 640pt popover once the user adds stations from Discover.
    private let maxVisibleRows = 6
    private let rowHeight: CGFloat = 40

    var body: some View {
        VStack(spacing: 4) {
            if library.stations.isEmpty {
                emptyState
                    .transition(.opacity)
            } else {
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(library.stations) { station in
                            row(for: station)
                                .transition(.asymmetric(
                                    insertion: .opacity.combined(with: .scale(scale: 0.96)),
                                    removal: .opacity.combined(with: .offset(x: -16))
                                ))
                        }
                    }
                }
                .frame(height: min(CGFloat(library.stations.count), CGFloat(maxVisibleRows)) * rowHeight)
            }

            if let removed = library.lastRemoved {
                undoBar(for: removed)
                    .transition(.rise)
            }
        }
        .animation(Motion.snappy, value: library.stations)
        .animation(Motion.snappy, value: library.lastRemoved)
        .animation(Motion.snappy, value: renamingID)
    }

    @ViewBuilder
    private func row(for station: RadioStation) -> some View {
        if renamingID == station.id {
            RenameRow(
                draftName: $draftName,
                isFocused: $renameFieldFocused,
                placeholder: station.name,
                onCommit: {
                    library.rename(station, to: draftName)
                    renamingID = nil
                },
                onCancel: { renamingID = nil }
            )
        } else {
            StationRowView(
                station: station,
                displayName: library.displayName(for: station),
                isPlaying: player.currentStation?.id == station.id && player.isPlaying,
                isCurrent: player.currentStation?.id == station.id,
                onSelect: { player.play(station: station) },
                onRemove: { library.remove(station) },
                onRename: {
                    draftName = library.displayName(for: station)
                    renamingID = station.id
                    renameFieldFocused = true
                }
            )
            .onDrag {
                // The id is enough — the drop delegate resolves it against the
                // library, which is the source of truth for order.
                NSItemProvider(object: station.id as NSString)
            }
            .onDrop(
                of: [UTType.text],
                delegate: ReorderDropDelegate(target: station, library: library)
            )
        }
    }

    private func undoBar(for removed: StationLibrary.RemovedStation) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "trash")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)

            Text("Removed \(removed.station.name)")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer()

            Button("Undo") { library.undoRemove() }
                .font(.system(size: 11, weight: .medium))
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .pointingHandCursor()

            Button {
                library.dismissUndo()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.primary.opacity(0.05))
        )
    }

    private var emptyState: some View {
        VStack(spacing: 4) {
            Image(systemName: "radio")
                .font(.system(size: 18))
                .foregroundStyle(.secondary)
            Text("No stations")
                .font(.system(size: 12, weight: .medium))
            Text("Add some from the Discover tab")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }
}

// MARK: - Drag to reorder

private struct ReorderDropDelegate: DropDelegate {
    let target: RadioStation
    let library: StationLibrary

    func dropEntered(info: DropInfo) {
        guard let provider = info.itemProviders(for: [UTType.text]).first else { return }

        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let draggedID = object as? String else { return }
            Task { @MainActor in
                guard draggedID != target.id,
                      let from = library.stations.firstIndex(where: { $0.id == draggedID }),
                      let to = library.stations.firstIndex(where: { $0.id == target.id }) else { return }
                withAnimation(Motion.snappy) {
                    // `move(fromOffsets:toOffset:)` inserts *before* the target
                    // index, so dragging downward needs the slot past it.
                    library.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
                }
            }
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool { true }
}

// MARK: - Rows

private struct RenameRow: View {
    @Binding var draftName: String
    var isFocused: FocusState<Bool>.Binding
    let placeholder: String
    let onCommit: () -> Void
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "pencil")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            TextField(placeholder, text: $draftName)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused(isFocused)
                .onSubmit(onCommit)
                .onExitCommand(perform: onCancel)

            Button("Save", action: onCommit)
                .font(.system(size: 11, weight: .medium))
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
                .pointingHandCursor()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.accentColor.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color.accentColor.opacity(0.3), lineWidth: 1)
                )
        )
    }
}

private struct StationRowView: View {
    let station: RadioStation
    let displayName: String
    let isPlaying: Bool
    let isCurrent: Bool
    let onSelect: () -> Void
    let onRemove: () -> Void
    let onRename: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 10) {
                artwork

                Text(displayName)
                    .font(.system(size: 13, weight: isPlaying ? .semibold : .regular))
                    .foregroundStyle(isPlaying ? .primary : .secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if isHovering {
                    rowButton("pencil", tint: .secondary, help: "Rename", action: onRename)
                        .transition(.pop)
                    rowButton("minus.circle.fill", tint: .red.opacity(0.7), help: "Remove", action: onRemove)
                        .transition(.pop)
                } else if isPlaying {
                    Image(systemName: "waveform")
                        .font(.system(size: 11))
                        .foregroundStyle(.green)
                        .transition(.pop)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(isCurrent ? Color.green.opacity(0.1) : (isHovering ? Color.secondary.opacity(0.1) : Color.clear))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(isCurrent ? Color.green.opacity(0.3) : Color.clear, lineWidth: 1)
                    )
            )
            .animation(Motion.hover, value: isHovering)
            .animation(Motion.snappy, value: isCurrent)
            .animation(Motion.snappy, value: isPlaying)
        }
        .buttonStyle(PressableButtonStyle(pressedScale: 0.98))
        .pointingHandCursor { isHovering = $0 }
    }

    private func rowButton(_ systemName: String, tint: Color, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12))
                .foregroundStyle(tint)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .help(help)
    }

    /// The station's own favicon when Discover gave us one, otherwise a tile
    /// carrying the play indicator the list used to show as a bare dot.
    private var artwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5)
                .fill(Color.secondary.opacity(0.1))

            if let faviconURL = station.faviconURL {
                AsyncImage(url: faviconURL, transaction: Motion.imageLoad) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: .fill)
                            .transition(.opacity)
                    default:
                        placeholderGlyph
                    }
                }
            } else {
                placeholderGlyph
            }
        }
        .frame(width: 26, height: 26)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .overlay(
            RoundedRectangle(cornerRadius: 5)
                .strokeBorder(isPlaying ? Color.green : Color.clear, lineWidth: 1.5)
        )
    }

    private var placeholderGlyph: some View {
        Image(systemName: isPlaying ? "waveform" : "radio")
            .font(.system(size: 12))
            .symbolReplaceTransition()
            .foregroundStyle(isPlaying ? Color.green : Color.secondary.opacity(0.6))
    }
}
