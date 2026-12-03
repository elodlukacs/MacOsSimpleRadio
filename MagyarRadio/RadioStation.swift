import Foundation

struct RadioStation: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let streamURL: URL
    let fallbackURL: URL?
    let country: String?
    let countryCode: String?
    let tags: String?
    let bitrate: Int?
    let codec: String?
    let votes: Int?
    let faviconURL: URL?

    init(id: String, name: String, streamURL: URL, fallbackURL: URL? = nil,
         country: String? = nil, countryCode: String? = nil, tags: String? = nil,
         bitrate: Int? = nil, codec: String? = nil, votes: Int? = nil, faviconURL: URL? = nil) {
        self.id = id
        self.name = name
        self.streamURL = streamURL
        self.fallbackURL = fallbackURL
        self.country = country
        self.countryCode = countryCode
        self.tags = tags
        self.bitrate = bitrate
        self.codec = codec
        self.votes = votes
        self.faviconURL = faviconURL
    }

    static let radio1 = RadioStation(
        id: "radio1",
        name: "Rádió 1 Budapest",
        streamURL: URL(string: "https://icast.connectmedia.hu/5202/live.mp3")!,
        fallbackURL: URL(string: "https://icast.connectmedia.hu/5201/live.mp3")
    )

    static let forras = RadioStation(
        id: "forras",
        name: "Forrás Rádió",
        streamURL: URL(string: "http://91.82.85.44:9000/")!,
        fallbackURL: nil
    )

    static let rockAntenneHairMetal = RadioStation(
        id: "rockAntenneHairMetal",
        name: "Hair Metal",
        streamURL: URL(string: "https://s6-webradio.rockantenne.de/hair-metal/stream/aacp")!,
        fallbackURL: nil
    )

    static let rockAntenneSoundOfSummer = RadioStation(
        id: "rockAntenneSoundOfSummer",
        name: "Sound of Summer",
        streamURL: URL(string: "https://stream.rockantenne.de/sound-of-summer/stream/mp3")!,
        fallbackURL: nil
    )

    static let chilloutAntenne = RadioStation(
        id: "chilloutAntenne",
        name: "Chillout Antenne",
        streamURL: URL(string: "https://stream.antenne.de/chillout/stream/mp3")!,
        fallbackURL: nil
    )

    static let allStations: [RadioStation] = [.radio1, .forras, .rockAntenneHairMetal, .rockAntenneSoundOfSummer, .chilloutAntenne]
}
