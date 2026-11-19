import AVFoundation
import Foundation
import Speech
import SwiftUI

@MainActor
final class LocalSpeechProbe: ObservableObject {
    @Published private(set) var message = "جهّز الميكروفون ثم اضغط عليه باستمرار وتكلّم."
    @Published private(set) var transcript = ""
    @Published private(set) var isReady = false
    @Published private(set) var isBusy = false
    @Published private(set) var isRecording = false

    private var recognizer: SFSpeechRecognizer?
    private var recorder: AVAudioRecorder?
    private var recognition: SFSpeechRecognitionTask?
    private var recordingURL: URL?
    private var startedAt: TimeInterval = 0
    private var requestID = UUID()
    private var timeout: Task<Void, Never>?

    func prepare(locale: String) {
        guard !isBusy else { return }
        isBusy = true
        message = "جارٍ التحقق من الأذونات."
        Task {
            let micAllowed = await AVAudioApplication.requestRecordPermission()
            let speechAllowed = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
            }
            isBusy = false
            guard micAllowed && speechAllowed else {
                message = "اسمح بالميكروفون والتعرّف على الكلام من إعدادات التطبيق."
                return
            }
            guard let candidate = SFSpeechRecognizer(locale: Locale(identifier: locale)),
                  candidate.supportsOnDeviceRecognition else {
                message = "التفريغ المحلي غير متاح لهذه اللغة على هذا الجهاز."
                return
            }
            recognizer = candidate
            isReady = true
            message = "اضغط على الميكروفون باستمرار، ثم أفلت الزر لتحويل الصوت إلى نص."
        }
    }

    func start() {
        guard isReady, !isBusy else { return }
        transcript = ""
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).wav")
        recordingURL = url
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)
            let capture = try AVAudioRecorder(url: url, settings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVLinearPCMBitDepthKey: 16
            ])
            recorder = capture
            guard capture.record(forDuration: 15) else {
                clear(message: "تعذّر تشغيل الميكروفون.")
                return
            }
            startedAt = ProcessInfo.processInfo.systemUptime
            isBusy = true
            isRecording = true
            message = "جارٍ التسجيل."
            timeout = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                self?.finish()
            }
        } catch {
            clear(message: "تعذّر تشغيل الميكروفون.")
        }
    }

    func finish() {
        guard isRecording, let url = recordingURL else { return }
        let duration = ProcessInfo.processInfo.systemUptime - startedAt
        stopRecording()
        guard duration >= 0.35 else {
            clear(message: "المقطع قصير. اضغط باستمرار أثناء الكلام.")
            return
        }
        guard let recognizer, recognizer.supportsOnDeviceRecognition else {
            clear(message: "التفريغ المحلي غير متاح الآن.")
            return
        }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        let id = UUID()
        requestID = id
        message = "جارٍ تحويل الصوت إلى نص على الآيفون."
        recognition = recognizer.recognitionTask(with: request) { [weak self] result, error in
            let finalText = result.flatMap { $0.isFinal ? $0.bestTranscription.formattedString : nil }
            let failed = error != nil
            Task { @MainActor in
                guard let self, self.requestID == id else { return }
                if let finalText, !finalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.transcript = finalText
                    self.clear(message: "ظهر النص. راجع الاسم والأرقام.")
                } else if failed || finalText != nil {
                    self.clear(message: "تعذّر التفريغ المحلي. جرّب مقطعًا أوضح.")
                }
            }
        }
        timeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(20)) } catch { return }
            self?.clear(message: "انتهت مهلة التفريغ. حاول مرة أخرى.")
        }
    }

    func cancel() {
        guard recorder != nil || recognition != nil else { return }
        clear(message: "أُلغي التسجيل. يمكنك المحاولة مرة أخرى.")
    }

    func reset() {
        cancel()
        recognizer = nil
        isReady = false
        transcript = ""
        message = "جهّز الميكروفون للغة المحدّدة."
    }

    private func stopRecording() {
        timeout?.cancel()
        timeout = nil
        recorder?.stop()
        recorder = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    private func clear(message: String) {
        requestID = UUID()
        stopRecording()
        recognition?.cancel()
        recognition = nil
        if let recordingURL { try? FileManager.default.removeItem(at: recordingURL) }
        recordingURL = nil
        isBusy = false
        self.message = message
    }
}
