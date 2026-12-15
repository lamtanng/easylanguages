import Foundation

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() { fatalError(message) }
}

let fixturePath = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1] : "test/fixtures/widget_snapshot.json"
let json = try String(contentsOfFile: fixturePath, encoding: .utf8)
guard let payload = WidgetPayload.decode(json) else { fatalError("Dart snapshot contract did not decode") }
let anchor = Date(timeIntervalSince1970: payload.selectedAt / 1000)
check(payload.phrase(at: anchor)?.id == "use-my-laptop", "Preferred phrase must display first")
check(payload.phrase(at: anchor.addingTimeInterval(8 * 3600))?.id == "a-cup-of-tea", "8-hour rotation")
check(payload.phrase(at: anchor.addingTimeInterval(24 * 3600))?.id == "use-my-laptop", "Rotation wraps")
check(payload.phrase(at: anchor.addingTimeInterval(-100))?.id == "use-my-laptop", "Clock rollback")
check(payload.nextChange(after: anchor) == anchor.addingTimeInterval(8 * 3600), "Next timeline date")
check(payload.phrase(at: anchor)?.deepLink?.absoluteString ==
    "easylanguages://phrase/use-my-laptop?homeWidget=1", "Dart deep-link contract")
check(WidgetPayload.decode(nil) == nil, "Missing snapshot")
check(WidgetPayload.decode("broken json") == nil, "Malformed snapshot")
check(WidgetPayload.decode(json.replacingOccurrences(of: "\"version\": 1", with: "\"version\": 99")) == nil,
    "Unsupported version")
let empty = WidgetPayload.decode("{\"version\":1,\"selectedAt\":0,\"preferredId\":null,\"phrases\":[]}")
check(empty != nil && empty?.phrase(at: anchor) == nil, "Empty library")
print("Widget contract checks passed: decoding, selection, rotation, clock rollback, deep links, empty/error states.")
