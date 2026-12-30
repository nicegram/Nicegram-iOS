import Postbox

public extension Message {
    /// The rule of the Save button in the gallery: not a protected message, not a one-time one, not paid media.
    /// `Transaction.allowsSavingToGallery(fromChat:)` answers for the chat.
    var allowsSavingToGallery: Bool {
        return !self.isCopyProtected() && !self.containsSecretMedia && self.paidContent == nil
    }
}

public extension Transaction {
    /// False when a group or a channel forbids saving, when the channel an old group became does, or when either side of
    /// a private chat does.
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
        if let cachedData = self.getPeerCachedData(peerId: peerId) as? CachedUserData {
            return cachedData.flags.isDisjoint(with: [.copyProtectionEnabled, .myCopyProtectionEnabled])
        }
        return true
    }
}
