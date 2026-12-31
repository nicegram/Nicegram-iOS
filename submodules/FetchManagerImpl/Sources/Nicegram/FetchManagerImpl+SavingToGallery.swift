import AccountContext
import RangeSet
import SwiftSignalKit
import TelegramCore

public extension FetchManagerImpl {
    /// `shouldSave` puts the video into the gallery when its own download ends, whatever started that download.
    func interactivelyFetched(
        category: FetchManagerCategory,
        location: FetchManagerLocation,
        locationKey: FetchManagerLocationKey,
        mediaReference: AnyMediaReference?,
        resourceReference: MediaResourceReference,
        ranges: RangeSet<Int64>,
        statsCategory: MediaResourceStatsCategory,
        elevatedPriority: Bool,
        userInitiated: Bool,
        priority: FetchManagerPriority = .userInitiated,
        storeToDownloadsPeerId: EnginePeer.Id?,
        accountContext: AccountContext?,
        shouldSave: Bool = false
    ) -> Signal<Void, NoError> {
        var saveVideo: SaveDownloadedVideo?
        if shouldSave, let accountContext {
            saveVideo = saveDownloadedVideo(context: accountContext)
        }
        return self.interactivelyFetched(
            category: category,
            location: location,
            locationKey: locationKey,
            mediaReference: mediaReference,
            resourceReference: resourceReference,
            ranges: ranges,
            statsCategory: statsCategory,
            elevatedPriority: elevatedPriority,
            userInitiated: userInitiated,
            priority: priority,
            storeToDownloadsPeerId: storeToDownloadsPeerId,
            saveVideo: saveVideo
        )
    }
}
