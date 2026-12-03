import Foundation

enum RSSError: LocalizedError {
    case network(String)
    case badStatus(Int)
    case emptyResponse
    case malformedXML(String)

    var errorDescription: String? {
        switch self {
        case .network(let message): return message
        case .badStatus(let code): return "Server returned HTTP \(code)."
        case .emptyResponse: return "The feed returned no data."
        case .malformedXML(let message): return "Could not read the feed: \(message)"
        }
    }
}

class RSSParser: NSObject, XMLParserDelegate {
    private var episodes: [PodcastEpisode] = []
    private var currentTitle = ""
    private var currentDescription = ""
    private var currentAudioURL = ""
    private var currentPubDate = ""
    private var currentDuration = ""
    private var currentGUID = ""
    private var currentImageURL = ""
    private var channelImageURL = ""
    private var isInItem = false
    private var currentCharacters = ""
    private var parseError: Error?

    /// Elements whose text we capture. Only these reset the character buffer, so
    /// text before a nested tag (`<description>Intro <b>x</b> rest</description>`)
    /// is preserved instead of discarded.
    private static let capturedElements: Set<String> = [
        "title", "description", "itunes:summary", "itunes:subtitle",
        "pubDate", "itunes:duration", "guid", "url"
    ]

    func parse(url: URL, completion: @escaping (Result<[PodcastEpisode], Error>) -> Void) {
        let task = URLSession.shared.dataTask(with: url) { [weak self] data, response, error in
            guard let self = self else { return }

            if let error = error {
                DispatchQueue.main.async { completion(.failure(RSSError.network(error.localizedDescription))) }
                return
            }

            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                DispatchQueue.main.async { completion(.failure(RSSError.badStatus(http.statusCode))) }
                return
            }

            guard let data = data, !data.isEmpty else {
                DispatchQueue.main.async { completion(.failure(RSSError.emptyResponse)) }
                return
            }

            self.reset()

            let parser = XMLParser(data: data)
            parser.delegate = self
            parser.shouldProcessNamespaces = false
            parser.shouldReportNamespacePrefixes = false
            let ok = parser.parse()

            let result: Result<[PodcastEpisode], Error>
            if let parseError = self.parseError {
                result = .failure(RSSError.malformedXML(parseError.localizedDescription))
            } else if !ok {
                result = .failure(RSSError.malformedXML(parser.parserError?.localizedDescription ?? "unknown error"))
            } else {
                result = .success(self.episodes)
            }

            DispatchQueue.main.async { completion(result) }
        }
        task.resume()
    }

    /// Without this, a reused parser appends a second full copy of the feed on
    /// every refresh.
    private func reset() {
        episodes.removeAll()
        currentTitle = ""
        currentDescription = ""
        currentAudioURL = ""
        currentPubDate = ""
        currentDuration = ""
        currentGUID = ""
        currentImageURL = ""
        channelImageURL = ""
        isInItem = false
        currentCharacters = ""
        parseError = nil
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        if Self.capturedElements.contains(elementName) {
            currentCharacters = ""
        }

        if elementName == "item" {
            isInItem = true
            currentTitle = ""
            currentDescription = ""
            currentAudioURL = ""
            currentPubDate = ""
            currentDuration = ""
            currentGUID = ""
            currentImageURL = ""
            currentCharacters = ""
        } else if elementName == "enclosure" && isInItem {
            if let url = attributeDict["url"] {
                currentAudioURL = url
            }
        } else if elementName == "image" && !isInItem {
            if let url = attributeDict["url"] {
                channelImageURL = url
            }
        } else if elementName.hasSuffix(":image") {
            // itunes:image carries its URL in href, both at channel and item level.
            if let href = attributeDict["href"] {
                if isInItem {
                    currentImageURL = href
                } else {
                    channelImageURL = href
                }
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentCharacters += string
    }

    /// Feeds commonly wrap titles and descriptions in CDATA. Without this the
    /// text arrived empty and every episode was silently dropped.
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let string = String(data: CDATABlock, encoding: .utf8) {
            currentCharacters += string
        }
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        self.parseError = parseError
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let trimmed = currentCharacters.trimmingCharacters(in: .whitespacesAndNewlines)

        if elementName == "item" {
            isInItem = false

            guard !currentTitle.isEmpty, !currentAudioURL.isEmpty,
                  let audioURL = URL(string: currentAudioURL) else {
                currentCharacters = ""
                return
            }

            let date = parseDate(currentPubDate)
            let duration = parseDuration(currentDuration)
            let image = currentImageURL.isEmpty ? channelImageURL : currentImageURL
            let imageURL = image.isEmpty ? nil : URL(string: image)

            // A stable id from the feed. A fresh UUID per parse broke list
            // identity, the now-playing highlight, and play/pause toggling
            // after every refresh.
            let stableID = currentGUID.isEmpty ? currentAudioURL : currentGUID

            let episode = PodcastEpisode(
                id: stableID,
                title: currentTitle.strippingHTML(),
                description: currentDescription.strippingHTML(),
                audioURL: audioURL,
                publishedDate: date,
                duration: duration,
                imageURL: imageURL
            )
            episodes.append(episode)

        } else if isInItem {
            switch elementName {
            case "title":
                if currentTitle.isEmpty { currentTitle = trimmed }
            case "description", "itunes:summary", "itunes:subtitle":
                if currentDescription.isEmpty { currentDescription = trimmed }
            case "pubDate":
                if currentPubDate.isEmpty { currentPubDate = trimmed }
            case "itunes:duration":
                if currentDuration.isEmpty { currentDuration = trimmed }
            case "guid":
                if currentGUID.isEmpty { currentGUID = trimmed }
            default:
                break
            }
        } else if elementName == "url" && channelImageURL.isEmpty {
            channelImageURL = trimmed
        }

        currentCharacters = ""
    }

    // Hoisted: these were rebuilt for every single <item>, and DateFormatter is
    // expensive to construct.
    private static let dateFormatters: [DateFormatter] = {
        ["EEE, dd MMM yyyy HH:mm:ss Z",
         "EEE, dd MMM yyyy HH:mm:ss zzz",
         "yyyy-MM-dd'T'HH:mm:ssZ"].map { format in
            let f = DateFormatter()
            f.dateFormat = format
            f.locale = Locale(identifier: "en_US_POSIX")
            return f
        }
    }()

    private func parseDate(_ dateString: String) -> Date {
        let trimmed = dateString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return Date() }

        for formatter in Self.dateFormatters {
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }
        return Date()
    }

    private func parseDuration(_ durationString: String) -> TimeInterval? {
        let trimmed = durationString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let seconds = Double(trimmed), seconds > 0 {
            return seconds
        }

        let parts = trimmed.split(separator: ":").compactMap { Int($0) }
        switch parts.count {
        case 3:
            return TimeInterval(parts[0] * 3600 + parts[1] * 60 + parts[2])
        case 2:
            return TimeInterval(parts[0] * 60 + parts[1])
        case 1:
            return TimeInterval(parts[0])
        default:
            return nil
        }
    }
}

private extension String {
    /// Plain string manipulation only. The previous implementation round-tripped
    /// through NSAttributedString's HTML importer, which is WebKit-backed and
    /// main-thread-only — it was being called from the URLSession background
    /// thread, twice per episode.
    func strippingHTML() -> String {
        var result = replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)

        let entities = [
            ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""),
            ("&#39;", "'"), ("&apos;", "'"), ("&nbsp;", " "),
            ("&hellip;", "…"), ("&ndash;", "–"), ("&mdash;", "—"),
            ("&amp;", "&")  // last, so it can't re-introduce another entity
        ]
        for (entity, character) in entities {
            result = result.replacingOccurrences(of: entity, with: character)
        }

        return result
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
