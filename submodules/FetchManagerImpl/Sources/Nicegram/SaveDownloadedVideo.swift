import AccountContext
import Postbox
import SaveToCameraRoll
import SwiftSignalKit
import TelegramCore

/// Ends with `.notSaved` when the chat forbids saving. The chat is asked here, after the download: it can turn the
/// protection on while the video waits.
func saveDownloadedVideo(
    context: AccountContext,
    userLocation: MediaResourceUserLocation,
    mediaReference: AnyMediaReference
) -> Signal<Float, SaveToCameraRollError> {
    guard case let .peer(peerId) = userLocation else {
        return .fail(.notSaved)
    }
    return context.account.postbox.transaction { transaction in
        transaction.allowsSavingToGallery(fromChat: peerId)
    }
    |> castError(SaveToCameraRollError.self)
    |> mapToSignal { isAllowed in
        guard isAllowed else {
            return .fail(.notSaved)
        }
        return saveToCameraRoll(
            context: context,
            userLocation: userLocation,
            mediaReference: mediaReference,
            presentsError: false
        )
    }
}
