import AccountContext
import NGCore
import NGCoreUI
import NGData
import SaveToCameraRoll
import SwiftSignalKit
import TelegramCore

/// Saves one video of the download queue to the gallery. The queue keeps it with the video, so a video that waits for
/// its turn is saved too. False when there is nothing to save, and then Telegram's own auto-save has its turn.
typealias SaveDownloadedVideo = (MediaResourceUserLocation, AnyMediaReference) -> Bool

/// The account is weak: a video can still wait in the queue when the account is gone.
func saveDownloadedVideo(context: AccountContext) -> SaveDownloadedVideo {
    return { [weak context] userLocation, mediaReference in
        guard NGSettings.shouldDownloadVideo, mediaReference.isVideo, let context else {
            return false
        }
        let _ = (saveDownloadedVideo(
            context: context,
            userLocation: userLocation,
            mediaReference: mediaReference
        )
        |> deliverOnMainQueue).start(completed: {
            Task { @MainActor in
                try? await Task.sleep(seconds: 0.2)
                Toasts.show(.success(title: "The video is downloaded to your phone gallery"))
            }
        })
        return true
    }
}

private extension AnyMediaReference {
    /// The file list asks to save every file it loads, also a picture or a document.
    var isVideo: Bool {
        guard let file = self.media as? TelegramMediaFile else {
            return false
        }
        return file.isVideo || file.mimeType.hasPrefix("video/")
    }
}

/// Ends with `.notSaved` when the chat forbids saving. The chat is asked here, after the download: it can turn the
/// protection on while the video waits.
private func saveDownloadedVideo(
    context: AccountContext,
    userLocation: MediaResourceUserLocation,
    mediaReference: AnyMediaReference
) -> Signal<Float, SaveToCameraRollError> {
    guard case let .peer(peerId) = userLocation else {
        return .fail(.notSaved)
    }
    return context.engine.allowsSavingToGallery(fromChat: peerId)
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
