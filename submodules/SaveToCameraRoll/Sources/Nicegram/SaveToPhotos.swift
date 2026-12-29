import AccountContext
import Display
import Foundation
import PresentationDataUtils
import TelegramCore

public enum SaveToCameraRollError {
    /// `DeviceAccess` presents its own alert, which offers Settings.
    case accessDenied
    case notSaved
}

/// Asks Photos for a new asset and tells `completion` whether the asset is in the library.
///
/// Photos refuses a video the system cannot play (an unsupported codec or container) only in the completion handler, and
/// it runs a change block that asks for nothing successfully, so `requestAsset` returns whether it asked.
func saveToPhotos(
    completion: @escaping (Bool) -> Void,
    performChanges: (@escaping () -> Void, @escaping (Bool, Error?) -> Void) -> Void,
    requestAsset: @escaping () -> Bool
) {
    var isAssetRequested = false
    performChanges(
        {
            isAssetRequested = requestAsset()
        },
        { isSuccess, error in
            let isSaved = isSuccess && isAssetRequested

            if !isSaved {
                // The domain and code only: a Photos error's user info can hold a path.
                let reason = (error as NSError?).map { "\($0.domain) \($0.code)" } ?? "no file to save"
                Logger.shared.log("SaveToCameraRoll", "not saved: \(reason)")
            }

            completion(isSaved)
        }
    )
}

/// Presents nothing for `.accessDenied`, which has an alert of its own.
public func presentSaveToCameraRollError(
    _ error: SaveToCameraRollError,
    context: AccountContext
) {
    guard case .notSaved = error else {
        return
    }

    let strings = context.sharedContext.currentPresentationData.with { $0 }.strings
    let alert = textAlertController(
        context: context,
        title: nil,
        text: strings.Login_UnknownError,
        actions: [TextAlertAction(type: .defaultAction, title: strings.Common_OK, action: {})]
    )
    context.sharedContext.presentGlobalController(alert, nil)
}
