import Foundation

enum Experiment: String, CaseIterable, Identifiable, Codable {
    case externalPlayback
    case microphoneProbe

    var id: Self { self }

    var title: String {
        switch self {
        case .externalPlayback: "Playback during another app’s call"
        case .microphoneProbe: "Stereo output with the iPhone mic"
        }
    }

    var instructions: String {
        switch self {
        case .externalPlayback:
            "Play the left/right test tone, then start a call from Phone, FaceTime or another app. If the tone stops, try starting it again while the call is active."
        case .microphoneProbe:
            "End any active call first. The lab requests the iPhone mic and allows A2DP output. It checks for incoming frames and discards the audio."
        }
    }
}

enum CallPhase: String, CaseIterable, Identifiable, Codable {
    case beforeCall = "Before call"
    case duringCall = "During call"
    case afterCall = "After call"

    var id: Self { self }
}

enum ListeningObservation: String, CaseIterable, Identifiable, Codable {
    case notChecked = "Not checked"
    case distinctSides = "Distinct left and right"
    case noSeparation = "No clear separation"
    case silent = "Silent"
    case inconsistent = "Intermittent or unclear"

    var id: Self { self }
}

struct RunMetadata: Equatable, Codable {
    var vehicle = ""
    var headUnit = ""
    var connectionType = "Not set"
    var callApp = "Not set"
    var callDirection = "Not set"
    var callDestination = "Not set"

    static let connectionTypeOptions = ["Not set", "Bluetooth (Classic)", "Wireless CarPlay", "Wired CarPlay", "AUX / USB", "Other"]
    static let callAppOptions = ["Not set", "Phone (cellular)", "FaceTime Audio", "Discord", "WhatsApp", "LINE", "Other"]
    static let callDirectionOptions = ["Not set", "Outgoing", "Incoming", "No call"]
    static let callDestinationOptions = ["Not set", "Car Bluetooth", "CarPlay", "iPhone Speaker", "iPhone Earpiece", "No call"]
}

struct RouteSnapshot: Equatable, Codable {
    let category: String
    let mode: String
    let inputs: [String]
    let outputs: [String]
    let sampleRateHz: Double?
    let inputChannels: Int?
    let outputChannels: Int?
    let outputVolume: Float
    let secondaryAudioShouldBeSilencedHint: Bool
    let isOtherAudioPlaying: Bool
    let tonePlaying: Bool
    let microphoneFramesObserved: Bool?
}

enum Event: String, Codable {
    case startRequested
    case started
    case stopped
    case checkpoint
    case routeChanged
    case interruptionBegan
    case interruptionEnded
    case silenceSecondaryAudioHint
    case callStateChanged
    case microphoneFramesReceived
    case mediaServicesLost
    case mediaServicesReset
    case sessionFailed
    case deactivationFailed

    var title: String {
        switch self {
        case .startRequested: "Start requested"
        case .started: "Test started"
        case .stopped: "Test stopped"
        case .checkpoint: "Checkpoint saved"
        case .routeChanged: "Route changed"
        case .interruptionBegan: "Interruption began"
        case .interruptionEnded: "Interruption ended"
        case .silenceSecondaryAudioHint: "Secondary audio hint changed"
        case .callStateChanged: "Call state changed"
        case .microphoneFramesReceived: "Microphone frames received"
        case .mediaServicesLost: "Audio services lost"
        case .mediaServicesReset: "Audio services reset"
        case .sessionFailed: "Test could not run"
        case .deactivationFailed: "Session deactivation returned an error"
        }
    }
}

struct LogEntry: Codable, Identifiable {
    let id: Int
    let timestamp: Date
    let metadata: RunMetadata
    let event: Event
    let experiment: Experiment?
    let detail: String?
    let callPhase: CallPhase?
    let listeningObservation: ListeningObservation?
    let route: RouteSnapshot?
}

struct DiagnosticReport: Encodable {
    let schemaVersion = 3
    let iOSVersion: String
    let droppedEntryCount: Int
    let entries: [LogEntry]

    func encode() -> Data? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? encoder.encode(self)
    }

    func markdownSummary() -> String {
        let formatter = ISO8601DateFormatter()
        var lines: [String] = [
            "# DualSound Audio Lab Summary",
            "",
            "- **iOS version**: \(iOSVersion)",
            "- **Entries exported**: \(entries.count) (dropped: \(droppedEntryCount))",
            "",
            "| Time (UTC) | Event | Phase | Run tags | Input / Output | Sample rate | Volume | Heard in car | Detail |",
            "| --- | --- | --- | --- | --- | --- | --- | --- | --- |"
        ]

        for entry in entries {
            let time = formatter.string(from: entry.timestamp)
            let phase = entry.callPhase?.rawValue ?? ""
            let routeText: String
            let rateText: String
            let volumeText: String
            if let route = entry.route {
                let ins = route.inputs.isEmpty ? "—" : route.inputs.joined(separator: ", ")
                let outs = route.outputs.isEmpty ? "—" : route.outputs.joined(separator: ", ")
                routeText = "\(ins) / \(outs)"
                if let hz = route.sampleRateHz {
                    rateText = String(format: "%.1f kHz", hz / 1000)
                } else {
                    rateText = "—"
                }
                volumeText = String(format: "%.0f%%", route.outputVolume * 100)
            } else {
                routeText = "—"
                rateText = "—"
                volumeText = "—"
            }
            let obs = entry.listeningObservation?.rawValue ?? ""
            let tags = markdownTags(entry.metadata)
            let detail = markdownCell(entry.detail ?? "")
            lines.append("| \(time) | \(entry.event.title) | \(phase) | \(tags) | \(routeText) | \(rateText) | \(volumeText) | \(obs) | \(detail) |")
        }

        return lines.joined(separator: "\n") + "\n"
    }

    private func markdownTags(_ metadata: RunMetadata) -> String {
        let fields = [
            ("Vehicle", metadata.vehicle),
            ("Head unit", metadata.headUnit),
            ("Connection", metadata.connectionType),
            ("Call app", metadata.callApp),
            ("Direction", metadata.callDirection),
            ("Call destination", metadata.callDestination)
        ]
        let tags = fields.compactMap { (label, value) -> String? in
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed != "Not set" else { return nil }
            return "\(label) \(markdownCell(trimmed))"
        }
        return tags.isEmpty ? "—" : tags.joined(separator: " · ")
    }

    private func markdownCell(_ value: String) -> String {
        var cell = value.split(whereSeparator: \.isNewline).joined(separator: " ")
        cell = cell.replacingOccurrences(of: "&", with: "&amp;")
        cell = cell.replacingOccurrences(of: "<", with: "&lt;")
        cell = cell.replacingOccurrences(of: ">", with: "&gt;")
        cell = cell.replacingOccurrences(of: "\\", with: "\\\\")
        for character in ["|", "`", "*", "_", "[", "]"] {
            cell = cell.replacingOccurrences(of: character, with: "\\\(character)")
        }
        return cell
    }
}
