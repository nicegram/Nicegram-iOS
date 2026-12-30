/// Premium is needed to start a call recording, never to stop one or to switch automatic recording off.
public struct CallRecordingPolicy {
    let isPremium: Bool
    let recordAllCalls: Bool
}

public extension CallRecordingPolicy {
    static var current: CallRecordingPolicy {
        CallRecordingPolicy(
            isPremium: NGData.isPremium(),
            recordAllCalls: NGSettings.recordAllCalls
        )
    }
    
    var canStart: Bool {
        isPremium
    }
    
    var startsAutomatically: Bool {
        canStart && recordAllCalls
    }
    
    /// The Premium screen has this switch too, but it opens only with Premium.
    var showsSwitchOutsidePremiumScreen: Bool {
        !isPremium && recordAllCalls
    }
    
    func showsControl(isCallActive: Bool, isRecording: Bool) -> Bool {
        isRecording || (isCallActive && canStart)
    }
}
