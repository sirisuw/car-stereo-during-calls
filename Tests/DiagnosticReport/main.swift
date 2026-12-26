import Foundation

private struct Export: Decodable {
    let schemaVersion: Int
    let metadata: RunMetadata?
    let entries: [LogEntry]
}

private func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        FileHandle.standardError.write(Data("Diagnostic report: \(message)\n".utf8))
        exit(1)
    }
}

private func checkpoint(_ id: Int, tags: RunMetadata) -> LogEntry {
    LogEntry(
        id: id,
        timestamp: Date(timeIntervalSince1970: Double(id)),
        metadata: tags,
        event: .checkpoint,
        experiment: .externalPlayback,
        detail: nil,
        callPhase: .duringCall,
        listeningObservation: .distinctSides,
        route: nil
    )
}

var tags = RunMetadata()
tags.vehicle = "2018 Corolla"
tags.headUnit = "Entune | <demo>\r\nAudio"
tags.connectionType = "Bluetooth (Classic)"
tags.callApp = "Phone (cellular)"
tags.callDirection = "Outgoing"
tags.callDestination = "Car Bluetooth"
let first = checkpoint(1, tags: tags)

tags.vehicle = "BMW 5"
tags.headUnit = "iDrive"
tags.connectionType = "Wireless CarPlay"
tags.callApp = "FaceTime Audio"
tags.callDirection = "Incoming"
tags.callDestination = "iPhone Speaker"
let second = checkpoint(2, tags: tags)
tags.vehicle = "Unsaved edit"

let report = DiagnosticReport(iOSVersion: "16.0", droppedEntryCount: 0, entries: [first, second])
guard let json = report.encode() else { fatalError("Could not encode diagnostic report") }
let decoder = JSONDecoder()
decoder.dateDecodingStrategy = .iso8601
private let decoded = try decoder.decode(Export.self, from: json)
check(decoded.schemaVersion == 3, "per-entry tags require schema 3")
check(decoded.metadata == nil, "a report-wide tag can mislabel earlier entries")
check(decoded.entries.map(\.metadata) == [first.metadata, second.metadata], "JSON must keep each checkpoint's original tags")
check(decoded.entries.map(\.metadata.vehicle) == ["2018 Corolla", "BMW 5"], "later tag edits changed a saved checkpoint")

let rows = report.markdownSummary().split(separator: "\n").filter { $0.contains("| Checkpoint saved |") }
check(rows.count == 2, "expected one line per checkpoint")
check(rows[0].contains("Vehicle 2018 Corolla · Head unit Entune \\| &lt;demo&gt; Audio · Connection Bluetooth (Classic)"), "first Markdown row lost its tags or escaping")
check(rows[0].contains("Call app Phone (cellular) · Direction Outgoing · Call destination Car Bluetooth"), "first row lost its call context")
check(rows[1].contains("Vehicle BMW 5 · Head unit iDrive · Connection Wireless CarPlay"), "second Markdown row lost its own tags")
check(rows[1].contains("Call app FaceTime Audio · Direction Incoming · Call destination iPhone Speaker"), "second row lost its call context")
print("Verified historical run tags in JSON and Markdown.")
