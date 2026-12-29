import AccountContext
import MemberwiseInit
import SwiftSignalKit
import TelegramCore
import TelegramVoip

@MemberwiseInit(.public)
public class CallRecordable {
    public let accountContext: AccountContext
    public weak var audioDevice: OngoingCallContext.AudioDevice?
    public let peerId: EnginePeer.Id?
    public let callActive: Signal<Bool, NoError>
    public let callEnded: Signal<Bool, NoError>
    public let callTitle: () async -> String
}
