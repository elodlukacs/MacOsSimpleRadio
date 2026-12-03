import Foundation

/// The user's editable list of stations shown in the Rádió tab.
///
/// Persists *intent* rather than a snapshot: which stations were added from
/// Discover, which built-ins were removed, the display order and any renames.
/// A flat snapshot would freeze the list at the moment of the first edit, so
/// stations added to `RadioStation.allStations` in a later release would never
/// reach anyone who had ever touched their library.
@MainActor
final class StationLibrary: ObservableObject {
    @Published private(set) var stations: [RadioStation] = []

    /// The last removal, kept so the UI can offer an undo.
    @Published private(set) var lastRemoved: RemovedStation?

    struct RemovedStation: Equatable {
        let station: RadioStation
        let index: Int
    }

    /// Cleared when the station it was playing is removed.
    weak var radioPlayer: RadioPlayer?

    private var state: LibraryState
    private let defaults: UserDefaults
    private let storageKey = "userStations"
    private let backupKey = "userStationsUnreadableBackup"
    /// Set when stored data existed but could not be decoded. Saving is then
    /// refused so a schema change can't quietly wipe a curated list.
    private(set) var storageIsUnreadable = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let data = defaults.data(forKey: storageKey) {
            if let decoded = try? JSONDecoder().decode(LibraryState.self, from: data) {
                state = decoded
            } else if let legacy = try? JSONDecoder().decode([RadioStation].self, from: data) {
                state = LibraryState(migratingFrom: legacy)
            } else {
                // Keep the original bytes: a future version may understand them.
                defaults.set(data, forKey: backupKey)
                state = LibraryState()
                storageIsUnreadable = true
            }
        } else {
            state = LibraryState()
        }

        rebuild()
    }

    // MARK: - Reading

    func contains(_ station: RadioStation) -> Bool {
        stations.contains { $0.id == station.id }
    }

    /// The user's rename if there is one, otherwise the station's own name.
    func displayName(for station: RadioStation) -> String {
        state.renames[station.id] ?? station.name
    }

    func isRenamed(_ station: RadioStation) -> Bool {
        state.renames[station.id] != nil
    }

    // MARK: - Editing

    func add(_ station: RadioStation) {
        guard !contains(station) else { return }
        state.removedBuiltInIDs.remove(station.id)
        if !RadioStation.allStations.contains(where: { $0.id == station.id }) {
            state.added.append(station)
        }
        state.order.append(station.id)
        persist()
    }

    func remove(_ station: RadioStation) {
        guard let index = stations.firstIndex(where: { $0.id == station.id }) else { return }

        // Don't leave a removed station streaming with no row to stop it from.
        if radioPlayer?.currentStation?.id == station.id {
            radioPlayer?.stop()
            radioPlayer?.currentStation = nil
            if defaults.string(forKey: "lastStationId") == station.id {
                defaults.removeObject(forKey: "lastStationId")
            }
        }

        state.added.removeAll { $0.id == station.id }
        if RadioStation.allStations.contains(where: { $0.id == station.id }) {
            state.removedBuiltInIDs.insert(station.id)
        }
        state.order.removeAll { $0 == station.id }
        state.renames.removeValue(forKey: station.id)

        lastRemoved = RemovedStation(station: station, index: index)
        persist()
    }

    func undoRemove() {
        guard let removed = lastRemoved else { return }
        add(removed.station)
        move(removed.station, to: removed.index)
        lastRemoved = nil
    }

    func dismissUndo() {
        lastRemoved = nil
    }

    func toggle(_ station: RadioStation) {
        if contains(station) { remove(station) } else { add(station) }
    }

    func rename(_ station: RadioStation, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == station.name {
            state.renames.removeValue(forKey: station.id)
        } else {
            state.renames[station.id] = trimmed
        }
        persist()
    }

    /// Drag-reorder support for the Rádió tab.
    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        var ids = stations.map(\.id)
        ids.move(fromOffsets: source, toOffset: destination)
        state.order = ids
        persist()
    }

    private func move(_ station: RadioStation, to index: Int) {
        var ids = stations.map(\.id)
        guard let current = ids.firstIndex(of: station.id) else { return }
        ids.remove(at: current)
        ids.insert(station.id, at: min(max(index, 0), ids.count))
        state.order = ids
        persist()
    }

    // MARK: - Private

    /// Built-ins the user hasn't removed, then their additions, arranged by the
    /// stored order. Anything the order doesn't mention — a station shipped in
    /// a later release — lands at the end rather than disappearing.
    private func rebuild() {
        let builtIns = RadioStation.allStations.filter { !state.removedBuiltInIDs.contains($0.id) }
        let all = builtIns + state.added

        var byID = [String: RadioStation]()
        for station in all { byID[station.id] = station }

        var ordered: [RadioStation] = []
        var seen = Set<String>()
        for id in state.order {
            if let station = byID[id], seen.insert(id).inserted {
                ordered.append(station)
            }
        }
        for station in all where !seen.contains(station.id) {
            ordered.append(station)
        }

        stations = ordered
    }

    private func persist() {
        rebuild()
        guard !storageIsUnreadable else { return }
        guard let data = try? JSONEncoder().encode(state) else {
            assertionFailure("StationLibrary state failed to encode")
            return
        }
        defaults.set(data, forKey: storageKey)
    }
}

/// Decoded field by field with defaults so that adding a field in a later
/// release can't make the whole payload unreadable.
private struct LibraryState: Codable {
    var added: [RadioStation] = []
    var removedBuiltInIDs: Set<String> = []
    var order: [String] = []
    var renames: [String: String] = [:]

    init() {}

    /// The first version of the library persisted a flat snapshot of the list.
    /// Read it back as the intent that produced it, so upgrading doesn't wipe
    /// anyone's stations or silently make the store unreadable.
    init(migratingFrom stations: [RadioStation]) {
        let presentIDs = Set(stations.map(\.id))
        let builtInIDs = Set(RadioStation.allStations.map(\.id))

        added = stations.filter { !builtInIDs.contains($0.id) }
        removedBuiltInIDs = builtInIDs.subtracting(presentIDs)
        order = stations.map(\.id)
        renames = [:]
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        added = try container.decodeIfPresent([RadioStation].self, forKey: .added) ?? []
        removedBuiltInIDs = try container.decodeIfPresent(Set<String>.self, forKey: .removedBuiltInIDs) ?? []
        order = try container.decodeIfPresent([String].self, forKey: .order) ?? []
        renames = try container.decodeIfPresent([String: String].self, forKey: .renames) ?? [:]
    }
}
