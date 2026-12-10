load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "PeerInfoData",
    module_name = "PeerInfoData",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/SSignalKit/SwiftSignalKit",
        "//submodules/TelegramCore",
        "//submodules/AccountContext",
        "//submodules/PeerPresenceStatusManager",
        "//submodules/TelegramStringFormatting",
        "//submodules/TelegramPresentationData",
        "//submodules/PeerAvatarGalleryUI",
        "//submodules/TelegramUIPreferences",
        "//submodules/TelegramNotices",
        "//submodules/AccountUtils",
        "//submodules/DeviceAccess",
        "//submodules/TelegramUI/Components/PeerInfo/PeerInfoVisualMediaPaneNode",
        "//submodules/PhotoResources",
        "//submodules/TelegramUI/Components/PeerInfo/PeerInfoPaneNode",
        "//submodules/WebUI",
        "//submodules/WalletContext",
        "//submodules/TemporaryCachedPeerDataManager",
        # Nicegram Imports: PeerInfoData.swift imports these, and moved into this module with 13.5
        "//Nicegram/NGData:NGData",
        "//Nicegram/NGUtils:NGUtils",
        "@swiftpkg_nicegram_assistant_ios//:FeatNftSticker",
        "@swiftpkg_nicegram_assistant_ios//:FeatSpyOnFriends",
        "@swiftpkg_nicegram_assistant_ios//:FeatTgUserNotes",
    ],
    visibility = [
        "//visibility:public",
    ],
)
