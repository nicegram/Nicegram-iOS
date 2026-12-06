import NGCore
import UIKit
import UndoUI

extension PeerInfoScreenNode {
    func ngPerform(_ tap: ProfileRowTap) {
        switch tap.action {
        case let .copy(text):
            UIPasteboard.general.string = text
            presentCopiedToast(tap)
        case let .share(url):
            openUsername(value: url, isMainUsername: true, progress: nil)
        }
    }

    private func presentCopiedToast(_ tap: ProfileRowTap) {
        let strings = presentationData.strings
        let text = if case .username = tap {
            strings.Conversation_UsernameCopied
        } else {
            strings.Conversation_TextCopied
        }
        controller?.present(
            UndoOverlayController(
                presentationData: presentationData,
                content: .copy(text: text),
                elevatedLayout: false,
                animateInAsReplacement: false,
                action: { _ in false }
            ),
            in: .current
        )
    }
}
