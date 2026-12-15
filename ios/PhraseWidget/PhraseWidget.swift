import SwiftUI
import WidgetKit

struct PhraseEntry: TimelineEntry {
    let date: Date
    let phrase: StudyPhrase?
}

struct PhraseProvider: TimelineProvider {
    private func payload() -> WidgetPayload? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String else {
            return nil
        }
        return WidgetPayload.decode(
            UserDefaults(suiteName: group)?.string(forKey: "phrase_snapshot")
        )
    }

    func placeholder(in context: Context) -> PhraseEntry {
        PhraseEntry(date: Date(), phrase: StudyPhrase(
            id: "at-my-desk", english: "at my desk",
            meaning: "ở bàn làm việc của tôi", ipa: "/æt maɪ desk/"
        ))
    }

    func getSnapshot(in context: Context, completion: @escaping (PhraseEntry) -> Void) {
        if context.isPreview {
            completion(placeholder(in: context))
        } else {
            completion(PhraseEntry(date: Date(), phrase: payload()?.phrase(at: Date())))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PhraseEntry>) -> Void) {
        let now = Date()
        guard let data = payload(), !data.phrases.isEmpty else {
            completion(Timeline(entries: [PhraseEntry(date: now, phrase: nil)], policy: .never))
            return
        }
        var entries = [PhraseEntry(date: now, phrase: data.phrase(at: now))]
        var next = data.nextChange(after: now)
        // Prepare entries without assuming the Flutter app runs in the background.
        for _ in 0..<9 {
            entries.append(PhraseEntry(date: next, phrase: data.phrase(at: next)))
            next = data.nextChange(after: next)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct PhraseWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PhraseEntry

    private var content: some View {
        VStack(alignment: .leading, spacing: family == .accessoryRectangular ? 1 : 8) {
            if let phrase = entry.phrase {
                Text(phrase.english)
                    .font(family == .accessoryRectangular ? .headline : .title3)
                    .fontWeight(.bold)
                    .lineLimit(family == .accessoryRectangular ? 1 : 2)
                    .minimumScaleFactor(0.85)
                    .layoutPriority(2)
                Text(phrase.meaning)
                    .font(family == .accessoryRectangular ? .caption : .subheadline)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .layoutPriority(1)
                Text(phrase.ipa)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            } else {
                Text("Cụm đầu tiên của bạn").font(.headline)
                Text("Mở app và lưu một cụm").font(.caption)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(entry.phrase?.deepLink ?? URL(string: "easylanguages://home?homeWidget=1"))
        .accessibilityElement(children: .combine)
    }

    var body: some View {
        if #available(iOSApplicationExtension 17.0, *) {
            content.containerBackground(for: .widget) {
                Color(red: 0.92, green: 0.95, blue: 0.89)
            }
        } else {
            content.padding(family == .accessoryRectangular ? 0 : 12)
        }
    }
}

@main
struct PhraseWidget: Widget {
    let kind = "PhraseWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: PhraseProvider()) { entry in
            PhraseWidgetView(entry: entry)
        }
        .configurationDisplayName("Một cụm tiếng Anh")
        .description("Cụm đã lưu, nghĩa tiếng Việt và IPA.")
        .supportedFamilies([.accessoryRectangular, .systemSmall])
    }
}
