import Foundation

struct StudyPhrase: Decodable, Equatable {
    let id: String
    let english: String
    let meaning: String
    let ipa: String

    var deepLink: URL? {
        var parts = URLComponents()
        parts.scheme = "easylanguages"
        parts.host = "phrase"
        parts.path = "/\(id)"
        parts.queryItems = [URLQueryItem(name: "homeWidget", value: "1")]
        return parts.url
    }
}

struct WidgetPayload: Decodable {
    let version: Int
    let selectedAt: Double
    let preferredId: String?
    let phrases: [StudyPhrase]

    static let interval: TimeInterval = 8 * 60 * 60

    static func decode(_ json: String?) -> WidgetPayload? {
        guard let json, let bytes = json.data(using: .utf8),
              let payload = try? JSONDecoder().decode(Self.self, from: bytes),
              payload.version == 1,
              payload.selectedAt.isFinite,
              payload.selectedAt >= 0,
              payload.phrases.count <= 5,
              Set(payload.phrases.map(\.id)).count == payload.phrases.count,
              payload.phrases.allSatisfy({ phrase in
                  phrase.id.range(of: "^[a-z0-9-]{1,64}$", options: .regularExpression) != nil
                    && !phrase.english.isEmpty && !phrase.meaning.isEmpty && !phrase.ipa.isEmpty
              })
        else { return nil }
        return payload
    }

    private var anchor: Date {
        Date(timeIntervalSince1970: selectedAt / 1000)
    }

    func phrase(at date: Date) -> StudyPhrase? {
        guard !phrases.isEmpty else { return nil }
        let first = phrases.firstIndex { $0.id == preferredId } ?? 0
        let elapsed = max(0, date.timeIntervalSince(anchor))
        let step = Int((elapsed / Self.interval).rounded(.down))
        return phrases[(first + step) % phrases.count]
    }

    func nextChange(after date: Date) -> Date {
        let elapsed = max(0, date.timeIntervalSince(anchor))
        let step = (elapsed / Self.interval).rounded(.down) + 1
        return max(date.addingTimeInterval(60), anchor.addingTimeInterval(step * Self.interval))
    }
}
