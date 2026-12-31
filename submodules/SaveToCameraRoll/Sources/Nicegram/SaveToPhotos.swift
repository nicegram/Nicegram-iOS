import AccountContext
import Display
import Foundation
import PresentationDataUtils
import SwiftSignalKit
import TelegramCore

public enum SaveToCameraRollError {
    /// `DeviceAccess` presents its own alert, which offers Settings.
    case accessDenied
    case notSaved
}

/// Ends at the first whole file. A download status can still come after it, and it would replace the save that has
/// started: the asset would get to Photos, and the screen would show an error.
func endWithWholeFile() -> (Signal<(FetchMediaDataState, Bool), NoError>) -> Signal<(FetchMediaDataState, Bool), NoError> {
    take(until: { state, _ in
        guard case let .data(data) = state else {
            return SignalTakeAction(passthrough: true, complete: false)
        }
        return SignalTakeAction(passthrough: true, complete: data.isComplete)
    })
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

/// Turns a completion without an asset into `.notSaved`: a media that has no file completes at once, and callers read a
/// completion as "saved".
func failWithoutAsset(
    isAssetSaved: @escaping () -> Bool,
    presentError: @escaping (SaveToCameraRollError) -> Void
) -> (Signal<Float, SaveToCameraRollError>) -> Signal<Float, SaveToCameraRollError> {
    { signal in
        Signal { subscriber in
            let fail: (SaveToCameraRollError) -> Void = { error in
                presentError(error)
                subscriber.putError(error)
            }
            return signal.start(
                next: subscriber.putNext,
                error: fail,
                completed: {
                    if isAssetSaved() {
                        subscriber.putCompletion()
                    } else {
                        fail(.notSaved)
                    }
                }
            )
        }
    }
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
