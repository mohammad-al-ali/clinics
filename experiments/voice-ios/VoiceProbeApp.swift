import SwiftUI
import UIKit

@main
struct VoiceProbeApp: App {
    var body: some Scene {
        WindowGroup { VoiceProbeView() }
    }
}

private struct VoiceProbeView: View {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var probe = LocalSpeechProbe()
    @State private var locale = "ar-SA"

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("تجربة التفريغ المحلي").font(.title.bold())
                    Picker("لغة التفريغ", selection: $locale) {
                        Text("العربية (السعودية)").tag("ar-SA")
                        Text("العربية (الإمارات)").tag("ar-AE")
                    }
                    .disabled(probe.isBusy)
                    if !probe.isReady {
                        Button("تهيئة الميكروفون والتفريغ") { probe.prepare(locale: locale) }
                            .buttonStyle(.borderedProminent)
                            .disabled(probe.isBusy)
                    }
                    Text(probe.message)
                    if !probe.transcript.isEmpty {
                        Text(probe.transcript)
                            .font(.title3)
                            .textSelection(.enabled)
                    }
                    if probe.isReady {
                        Button(probe.isRecording ? "إنهاء التسجيل" : "بدء التسجيل") {
                            if probe.isRecording { probe.finish() } else { probe.start() }
                        }
                        .disabled(probe.isBusy && !probe.isRecording)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            if probe.isReady {
                HoldMicrophone(
                    recording: probe.isRecording,
                    enabled: !probe.isBusy || probe.isRecording,
                    press: probe.start,
                    release: probe.finish,
                    cancel: probe.cancel
                )
                .frame(width: 64, height: 64)
                .padding()
                .accessibilityHidden(true)
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .onChange(of: locale) { _, _ in probe.reset() }
        .onChange(of: scenePhase) { _, next in
            if next != .active { probe.cancel() }
        }
    }
}

private struct HoldMicrophone: UIViewRepresentable {
    let recording: Bool
    let enabled: Bool
    let press: () -> Void
    let release: () -> Void
    let cancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(type: .system)
        button.addTarget(context.coordinator, action: #selector(Coordinator.press), for: .touchDown)
        button.addTarget(context.coordinator, action: #selector(Coordinator.release), for: .touchUpInside)
        button.addTarget(context.coordinator, action: #selector(Coordinator.cancel), for: [.touchUpOutside, .touchCancel])
        return button
    }

    func updateUIView(_ button: UIButton, context: Context) {
        context.coordinator.onPress = press
        context.coordinator.onRelease = release
        context.coordinator.onCancel = cancel
        button.isEnabled = enabled
        var configuration = UIButton.Configuration.filled()
        configuration.cornerStyle = .capsule
        configuration.baseBackgroundColor = recording ? .systemRed : .systemTeal
        configuration.image = UIImage(systemName: recording ? "waveform" : "mic.fill")
        button.configuration = configuration
    }

    final class Coordinator: NSObject {
        var onPress: (() -> Void)?
        var onRelease: (() -> Void)?
        var onCancel: (() -> Void)?

        @objc func press() { onPress?() }
        @objc func release() { onRelease?() }
        @objc func cancel() { onCancel?() }
    }
}
