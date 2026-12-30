import Foundation
import Postbox
import SwiftSignalKit

// Why a story was not published. The story stays in the queue until the person sends it again or deletes it.
public enum StoryNotPublishedReason: Equatable {
    case dailyLimit
    case monthlyLimit
    case other(errorCode: String?)
    case premiumRequired
    case weeklyLimit
    
    public init(errorCode: String?) {
        let code = errorCode ?? ""
        if code.hasPrefix("PREMIUM_ACCOUNT_REQUIRED") {
            self = .premiumRequired
        } else if code.hasPrefix("STORIES_TOO_MUCH") {
            self = .dailyLimit
        } else if code.hasPrefix("STORY_SEND_FLOOD_MONTHLY_") {
            self = .monthlyLimit
        } else if code.hasPrefix("STORY_SEND_FLOOD_WEEKLY_") {
            self = .weeklyLimit
        } else {
            self = .other(errorCode: errorCode)
        }
    }
}

public extension Stories {
    struct NotPublishedItem: Codable, Equatable {
        let errorCode: String?
        let stableId: Int32
    }
}

extension Stories.LocalState {
    // The queue without the stories that wait for the person. Only these are uploaded and shown as uploading.
    func withoutNotPublished() -> Stories.LocalState {
        var state = self
        state.items.removeAll { self.isNotPublished($0) }
        return state
    }
    
    func hasNotPublishedMyStory() -> Bool {
        return self.items.contains { item in
            guard case .myStories = item.target else {
                return false
            }
            return self.isNotPublished(item)
        }
    }
    
    func hasNotPublishedStory(peerId: PeerId) -> Bool {
        return self.items.contains { item in
            guard case .peer(peerId) = item.target else {
                return false
            }
            return self.isNotPublished(item)
        }
    }
    
    func notPublishedReason(stableId: Int32) -> StoryNotPublishedReason? {
        return self.notPublished?
            .first { $0.stableId == stableId }
            .map { StoryNotPublishedReason(errorCode: $0.errorCode) }
    }
    
    // The first reason is kept. A story that left the queue was published or deleted, there is nothing to mark.
    mutating func keepAsNotPublished(stableId: Int32, errorCode: String?) {
        guard self.items.contains(where: { $0.stableId == stableId }),
              self.notPublishedReason(stableId: stableId) == nil else {
            return
        }
        let queuedIds = Set(self.items.map(\.stableId))
        let current = (self.notPublished ?? []).filter { queuedIds.contains($0.stableId) }
        self.notPublished = current + [Stories.NotPublishedItem(errorCode: errorCode, stableId: stableId)]
    }
    
    mutating func publishAgain(stableId: Int32) {
        self.notPublished?.removeAll { $0.stableId == stableId }
    }
    
    // iOS or the person has stopped the upload. A bot preview has no screen to send it again from, so it leaves the queue.
    mutating func stopUpload(stableId: Int32) {
        self.items.removeAll { item in
            guard case .botPreview = item.target else {
                return false
            }
            return item.stableId == stableId
        }
        self.keepAsNotPublished(stableId: stableId, errorCode: nil)
    }
    
    private func isNotPublished(_ item: Stories.PendingItem) -> Bool {
        return self.notPublishedReason(stableId: item.stableId) != nil
    }
}

// Completes without a value, after the story is marked.
func _internal_keepStoryAsNotPublished<T>(
    postbox: Postbox,
    stableId: Int32,
    errorCode: String?
) -> Signal<T, NoError> {
    return updateLocalStoryState(postbox: postbox) { state in
        state.keepAsNotPublished(stableId: stableId, errorCode: errorCode)
    }
    |> mapToSignal { _ -> Signal<T, NoError> in
        return .complete()
    }
}

public extension TelegramEngine.Messages {
    func retryStoryUpload(stableId: Int32) {
        let _ = updateLocalStoryState(postbox: self.account.postbox) { state in
            state.publishAgain(stableId: stableId)
        }
        .startStandalone()
    }
    
    func stopStoryUpload(stableId: Int32) {
        let _ = updateLocalStoryState(postbox: self.account.postbox) { state in
            state.stopUpload(stableId: stableId)
        }
        .startStandalone()
    }
    
    // nil while the story is being published.
    func storyNotPublishedReason(stableId: Int32) -> Signal<StoryNotPublishedReason?, NoError> {
        let key: PostboxViewKey = .storiesState(key: .local)
        return self.account.postbox.combinedView(keys: [key])
        |> map { views -> StoryNotPublishedReason? in
            let view = views.views[key] as? StoryStatesView
            return view?.value?.get(Stories.LocalState.self)?.notPublishedReason(stableId: stableId)
        }
        |> distinctUntilChanged
    }
}

private func updateLocalStoryState(
    postbox: Postbox,
    _ update: @escaping (inout Stories.LocalState) -> Void
) -> Signal<Void, NoError> {
    return postbox.transaction { transaction in
        guard let previousState = transaction.getLocalStoryState()?.get(Stories.LocalState.self) else {
            return
        }
        var state = previousState
        update(&state)
        if state != previousState {
            transaction.setLocalStoryState(state: CodableEntry(state))
        }
    }
}
