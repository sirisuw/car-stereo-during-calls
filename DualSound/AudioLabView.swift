import AVFAudio
import Combine
import CoreTransferable
import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor
struct AudioLabView: View {
    @StateObject private var lab = AudioLab()
    @State private var experiment = Experiment.externalPlayback
    @State private var callPhase = CallPhase.beforeCall
    @State private var observation = ListeningObservation.notChecked
    @State private var showClearConfirmation = false

    private var activeExperiment: Experiment {
        lab.experiment ?? experiment
    }

    var body: some View {
        NavigationStack {
            Form {
                experimentSection
                metadataSection
                routeSection
                checkpointSection
                logSection
            }
            .navigationTitle("DualSound Audio Lab")
            .navigationBarTitleDisplayMode(.inline)
        }
        .onReceive(notifications(for: AVAudioSession.routeChangeNotification), perform: lab.routeChanged)
        .onReceive(notifications(for: AVAudioSession.interruptionNotification), perform: lab.interruptionChanged)
        .onReceive(notifications(for: AVAudioSession.silenceSecondaryAudioHintNotification), perform: lab.silenceSecondaryAudioHintChanged)
        .onReceive(notifications(for: .AVAudioEngineConfigurationChange), perform: lab.microphoneConfigurationChanged)
        .onReceive(notifications(for: AVAudioSession.mediaServicesWereLostNotification)) { _ in
            lab.mediaServicesLost()
        }
        .onReceive(notifications(for: AVAudioSession.mediaServicesWereResetNotification)) { _ in
            lab.mediaServicesReset()
        }
        .onReceive(notifications(for: UIApplication.didEnterBackgroundNotification)) { _ in
            lab.enteredBackground()
        }
        .onReceive(notifications(for: UIApplication.didBecomeActiveNotification)) { _ in
            lab.returnedToForeground()
        }
        .confirmationDialog("Clear diagnostic log?", isPresented: $showClearConfirmation, titleVisibility: .visible) {
            Button("Clear log", role: .destructive) {
                lab.clearLog()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes all in-memory events so you can start a clean trial.")
        }
    }

    private var experimentSection: some View {
        Section {
            Picker("Experiment", selection: $experiment) {
                ForEach(Experiment.allCases) { experiment in
                    Text(experiment.title).tag(experiment)
                }
            }
            .pickerStyle(.navigationLink)
            .disabled(lab.experiment != nil)

            Text(experiment.instructions)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if lab.experiment != nil {
                Button(lab.isStarting ? "Cancel start" : "Stop test", role: .destructive) { lab.stop() }
            } else {
                Button("Start test") {
                    let selected = experiment
                    Task { await lab.start(selected) }
                }
            }
            if lab.isStarting {
                ProgressView(lab.status)
            } else {
                Text(lab.status).font(.subheadline)
            }
        } header: {
            Text("Test")
        } footer: {
            Text("Test while parked. Select Bluetooth Audio or connect CarPlay, pause other media and begin at low volume.")
        }
    }

    private var metadataSection: some View {
        Section {
            DisclosureGroup("Run tags (non-PII)") {
                TextField("Vehicle (e.g., 2018 Corolla, BMW 5)", text: $lab.metadata.vehicle)
                TextField("Head unit (optional)", text: $lab.metadata.headUnit)
                metadataPicker("Connection", selection: $lab.metadata.connectionType, options: RunMetadata.connectionTypeOptions)
                metadataPicker("Call app", selection: $lab.metadata.callApp, options: RunMetadata.callAppOptions)
                metadataPicker("Direction", selection: $lab.metadata.callDirection, options: RunMetadata.callDirectionOptions)
                metadataPicker("Call destination", selection: $lab.metadata.callDestination, options: RunMetadata.callDestinationOptions)
            }
        } footer: {
            Text("Tag any car or head unit. Each exported event keeps the tags it was saved with. Leave names, numbers and VINs out.")
        }
    }

    private var routeSection: some View {
        Section {
            if let route = lab.route {
                LabeledContent("Output", value: portList(route.outputs))
                if activeExperiment == .microphoneProbe {
                    LabeledContent("Input", value: portList(route.inputs))
                    LabeledContent("Input channels", value: channelCount(route.inputChannels))
                    LabeledContent("Microphone frames", value: route.microphoneFramesObserved == true ? "Received" : "Waiting")
                }
                LabeledContent("Output channels", value: channelCount(route.outputChannels))
                LabeledContent("Sample rate", value: sampleRate(route.sampleRateHz))
                LabeledContent("Output volume", value: String(format: "%.0f%%", route.outputVolume * 100))
                LabeledContent("Silence hint", value: route.secondaryAudioShouldBeSilencedHint ? "Yes" : "No")
                LabeledContent("Other audio", value: route.isOtherAudioPlaying ? "Playing" : "None")
                LabeledContent("Test tone", value: route.tonePlaying ? "Player running" : "Player stopped")
            } else {
                Text("Start a test to see this app’s audio route.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("App audio route")
        } footer: {
            Text("iOS reports these values for the lab’s session. Use the checkpoint to record what came out of the car speakers.")
        }
    }

    private var checkpointSection: some View {
        Section {
            if activeExperiment == .externalPlayback {
                Picker("Call phase", selection: $callPhase) {
                    ForEach(CallPhase.allCases) { phase in
                        Text(phase.rawValue).tag(phase)
                    }
                }
                .pickerStyle(.navigationLink)
            }
            Picker("Heard in the car", selection: $observation) {
                ForEach(ListeningObservation.allCases) { observation in
                    Text(observation.rawValue).tag(observation)
                }
            }
            .pickerStyle(.navigationLink)
            Button("Save checkpoint") {
                lab.checkpoint(experiment: activeExperiment, phase: callPhase, observation: observation)
                observation = .notChecked
            }
            .disabled(lab.isStarting)
        } header: {
            Text("Checkpoint")
        } footer: {
            if lab.experiment == nil {
                Text("No active test session. Checkpoints saved now record blank route fields.")
            }
        }
    }

    private var logSection: some View {
        Section {
            if let report = lab.diagnosticReport() {
                ShareLink(item: DiagnosticJSONFile(data: report), preview: SharePreview("DualSound diagnostics (JSON)")) {
                    Label("Share diagnostics", systemImage: "square.and.arrow.up")
                }
            }
            if let summary = lab.markdownSummary() {
                ShareLink(item: DiagnosticMarkdownFile(text: summary), preview: SharePreview("DualSound summary (Markdown)")) {
                    Label("Share Markdown summary", systemImage: "doc.text")
                }
            }
            if !lab.entries.isEmpty {
                Button("Clear log", role: .destructive) {
                    showClearConfirmation = true
                }
            }
            if lab.droppedEntryCount > 0 {
                Text("\(lab.droppedEntryCount) earlier entries were dropped (200-entry limit).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if lab.entries.isEmpty {
                Text("Test events and checkpoints appear here.")
                    .foregroundStyle(.secondary)
            }
            ForEach(lab.entries.suffix(12).reversed()) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.event.title).font(.subheadline.weight(.semibold))
                    Text(entry.timestamp, format: .dateTime.hour().minute().second())
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    if let detail = entry.detail { Text(detail).font(.subheadline) }
                    if let phase = entry.callPhase { Text(phase.rawValue).font(.subheadline) }
                    if let observation = entry.listeningObservation { Text(observation.rawValue).font(.subheadline) }
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("Recent events")
        } footer: {
            Text("The screen shows the latest 12 entries. Exports keep up to 200 entries in memory until you clear or close the app.")
        }
    }

    private func metadataPicker(_ title: String, selection: Binding<String>, options: [String]) -> some View {
        Picker(title, selection: selection) {
            ForEach(options, id: \.self) { option in
                Text(option).tag(option)
            }
        }
    }

    private func notifications(for name: Notification.Name) -> some Publisher<Notification, Never> {
        NotificationCenter.default.publisher(for: name).receive(on: DispatchQueue.main)
    }

    private func portList(_ ports: [String]) -> String {
        ports.isEmpty ? "None reported" : ports.joined(separator: ", ")
    }

    private func channelCount(_ count: Int?) -> String {
        count.map { $0.formatted() } ?? "Unavailable"
    }

    private func sampleRate(_ rate: Double?) -> String {
        guard let rate else { return "Unavailable" }
        return "\((rate / 1000).formatted(.number.precision(.fractionLength(0...2)))) kHz"
    }
}

private struct DiagnosticJSONFile: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { $0.data }
            .suggestedFileName("dualsound-diagnostics.json")
    }
}

private struct DiagnosticMarkdownFile: Transferable {
    let text: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { Data($0.text.utf8) }
            .suggestedFileName("dualsound-summary.md")
    }
}
