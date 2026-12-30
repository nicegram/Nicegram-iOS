import Postbox
import SwiftSignalKit

public extension Message {
    /// Not a protected message, not a one-time one, not paid media. The Save button of the gallery has the same rule, but it
    /// misses the timer of a video sent as a file. `TelegramEngine.allowsSavingToGallery(fromChat:)` answers for the chat.
    var allowsSavingToGallery: Bool {
        return !self.isCopyProtected() && !self.hasMediaViewTimer && self.paidContent == nil
    }
}

public extension TelegramEngine {
    func allowsSavingToGallery(fromChat peerId: EnginePeer.Id) -> Signal<Bool, NoError> {
        return self.account.postbox.transaction { transaction in
            transaction.allowsSavingToGallery(fromChat: peerId)
        }
    }
}

public extension Transaction {
    /// For Telegram's auto-save, which has only a reference to the message. A message that is not stored is judged by its
    /// chat alone, so the gallery, which opens messages from the search, asks the message itself.
    func allowsSavingToGallery(
        _ media: AnyMediaReference,
        fromChat peerId: PeerId
    ) -> Bool {
        if case let .message(reference, _) = media, let messageId = reference.id, let message = self.getMessage(messageId), !message.allowsSavingToGallery {
            return false
        }
        return self.allowsSavingToGallery(fromChat: peerId)
    }
}

extension Transaction {
    /// False when a group or a channel forbids saving, when the channel an old group became does, or when either side of
    /// a private or a secret chat does. A private chat whose profile is not loaded yet counts as allowed.
    func allowsSavingToGallery(fromChat peerId: PeerId) -> Bool {
        guard let peer = self.getPeer(peerId) else {
            return true
        }
        if peer.isCopyProtectionEnabled {
            return false
        }
        if let group = peer as? TelegramGroup, let channelId = group.migrationReference?.peerId, let channel = self.getPeer(channelId), channel.isCopyProtectionEnabled {
            return false
        }
        // The setting of a secret chat is stored with the user, not with the chat.
        let userId = (peer as? TelegramSecretChat)?.regularPeerId ?? peerId
        if let cachedData = self.getPeerCachedData(peerId: userId) as? CachedUserData {
            return cachedData.flags.isDisjoint(with: [.copyProtectionEnabled, .myCopyProtectionEnabled])
        }
        return true
    }
}
