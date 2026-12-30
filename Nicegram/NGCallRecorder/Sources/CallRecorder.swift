import CasePaths
import Combine
import Foundation
import NGCore
import NGData

@preconcurrency @MainActor
public class CallRecorder: ObservableObject {
    @CasePathable @dynamicMemberLookup
    public enum State: Equatable {
        case recording(Recording)
        case notRecording
        
        public struct Recording: Equatable {
            public let startDate: Date
        }
    }
    
    //  MARK: - Public Properties
    
    @Published public var state: State = .notRecording
    
    //  MARK: - Internal Properties
    
    var call: CallRecordable?
    var isCallEnded = false
    
    let partLength: TimeInterval = 30 * .minute
    var partNumber = 1
    var partsTimer: AnyCancellable?
    var callEndSubscription: AnyCancellable?
    
    let log = Log(category: "call-recorder")
    
    //  MARK: - Lifecycle
    
    public init() {}
}

//  MARK: - Public Functions

public extension CallRecorder {
    func updateCall(_ call: CallRecordable) {
        let isInitial = (self.call == nil)
        
        self.call = call
        self.isCallEnded = false
        
        // The next group call can reuse this call's audio device, and nothing there stops a recording it did not start.
        self.callEndSubscription = call.callEnded
            .toPublisher()
            .filter { $0 }
            .sink { [weak self] _ in
                guard let self else { return }
                isCallEnded = true
                if state.is(\.recording) {
                    endRecording()
                }
            }
        
        if isInitial, NGSettings.recordAllCalls {
            _ = Task {
                try await waitForCallActive()
                // Checked here because Premium and the setting can change while the call waits for an answer, and a call can
                // end before this task goes on.
                guard !isCallEnded, CallRecordingPolicy.current.startsAutomatically else { return }
                trackCallRecorderEvent(.startAuto)
                startRecordCall()
            }
        }
    }
    
    func onStartClick() {
        guard !isCallEnded, CallRecordingPolicy.current.canStart else { return }
        trackCallRecorderEvent(.start)
        startRecordCall()
    }
    
    func onStopClick() {
        showCallRecordingEndConfirmation()
    }
    
    func onToggleClick() {
        switch state {
        case .notRecording: onStartClick()
        case .recording: onStopClick()
        }
    }
}

//  MARK: - Internal Functions

extension CallRecorder {
    func startRecordCall() {
        self.state = .recording(
            .init(
                startDate: Date()
            )
        )
        
        self.partNumber = 1
        self.partsTimer = Timer
            .publish(every: partLength, tolerance: 0, on: .main, in: .common)
            .autoconnect()
            .prepend(Date())
            .sink { [weak self] _ in
                guard let self else { return }
                
                stopRecordAudioDevice()
                startRecordAudioDevice()
            }
    }
    
    func stopRecordCall() {
        // The confirmation can stay open past the end of the call, and the device can then belong to the next one.
        guard state.is(\.recording) else { return }
        endRecording()
        trackCallRecorderEvent(.end)
    }
}

private extension CallRecorder {
    func endRecording() {
        self.partsTimer = nil
        self.state = .notRecording
        
        stopRecordAudioDevice()
    }
    
    func startRecordAudioDevice() {
        guard let audioDevice = call?.audioDevice else {
            log("audio device not found (start)")
            return
        }
        
        log("start recording audio device")
        audioDevice.startNicegramRecording(
            callback: { [self] path, duration, size in
                log("audio device success")
                processRecordedAudio(
                    RecordedAudio(
                        path: path,
                        duration: duration,
                        size: size
                    )
                )
            },
            errorCallback: { [self] _ in
                log("audio device error")
                trackCallRecorderEvent(.error)
            }
        )
    }
    
    func stopRecordAudioDevice() {
        guard let audioDevice = call?.audioDevice else {
            log("audio device not found (stop)")
            return
        }
        
        log("stop recording audio device")
        audioDevice.stopNicegramRecording()
    }
    
    func processRecordedAudio(_ audio: RecordedAudio) {
        let partNumber = self.partNumber
        self.partNumber += 1
        
        _ = Task {
            let receiverId = try await sendAudioToChat(
                audio: audio,
                partNumber: partNumber
            )
            showRecordSavedToast(receiverId: receiverId)
            log("record saved")
        }
    }
    
    func waitForCallActive() async throws {
        _ = try await call.unwrap().callActive
            .toPublisher()
            .filter { $0 }
            .awaitForFirstValue()
    }
}
