import AccountContext
import AlertComponent
import Foundation
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData

func storyNotPublishedAlert(
    context: AccountContext,
    theme: PresentationTheme,
    reason: StoryNotPublishedReason,
    openPremium: @escaping () -> Void,
    resend: @escaping () -> Void,
    delete: @escaping () -> Void
) -> AlertScreen {
    let presentationData = context.sharedContext.currentPresentationData
        .with { $0 }
        .withUpdated(theme: theme)
    let strings = presentationData.strings
    
    var dismissImpl: ((@escaping () -> Void) -> Void)?
    let alertController = AlertScreen(
        configuration: AlertScreen.Configuration(actionAlignment: .vertical),
        title: strings.VoiceOver_Chat_Failed,
        text: storyNotPublishedText(
            limits: context.userLimits,
            reason: reason,
            strings: strings
        ),
        // Only the Premium text has a link.
        textAction: { _ in
            dismissImpl?(openPremium)
        },
        actions: [
            .init(title: strings.Conversation_MessageDialogRetry, type: .default, action: resend),
            .init(title: strings.Common_Delete, type: .destructive, action: delete),
            .init(title: strings.Common_Cancel)
        ],
        updatedPresentationData: (initial: presentationData, signal: .single(presentationData))
    )
    dismissImpl = { [weak alertController] completion in
        alertController?.dismiss(completion: completion)
    }
    return alertController
}

private func storyNotPublishedText(
    limits: EngineConfiguration.UserLimits,
    reason: StoryNotPublishedReason,
    strings: PresentationStrings
) -> String {
    switch reason {
    case .dailyLimit:
        let limit = strings.StoryFeed_TooltipStoryLimitValue(limits.maxExpiringStoriesCount)
        return strings.StoryFeed_TooltipStoryLimit(limit).string
    case .monthlyLimit:
        return strings.Premium_MaxStoriesMonthlyFinalText("\(limits.maxStoriesMonthlyCount)").string
    case let .other(errorCode):
        // The server's code lets support name a reason the app has no words for.
        let code = errorCode.map { "\n\n\($0)" } ?? ""
        return strings.Login_UnknownError + code
    case .premiumRequired:
        return strings.StoryFeed_TooltipPremiumPosting
    case .weeklyLimit:
        return strings.Premium_MaxStoriesWeeklyFinalText("\(limits.maxStoriesWeeklyCount)").string
    }
}
