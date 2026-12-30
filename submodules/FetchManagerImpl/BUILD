load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")
# Fork change SavingToGallery
load("@build_bazel_rules_apple//apple:ios.bzl", "ios_unit_test")
load("@build_bazel_rules_apple//apple/testing/default_runner:ios_test_runner.bzl", "ios_test_runner")
#

swift_library(
    name = "FetchManagerImpl",
    module_name = "FetchManagerImpl",
    srcs = glob([
		"Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/Postbox:Postbox",
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/TelegramUIPreferences:TelegramUIPreferences",
        "//submodules/AccountContext:AccountContext",
        "//submodules/MediaPlayer:UniversalMediaPlayer",
        "//submodules/Utils/RangeSet:RangeSet",
        
        # Nicegram downloading feature
        "//submodules/SaveToCameraRoll:SaveToCameraRoll",
        "@swiftpkg_nicegram_assistant_ios//:NGCoreUI",
        "//Nicegram/NGData:NGData",
    ],
    visibility = [
        "//visibility:public",
    ],
)

# Fork change SavingToGallery
swift_library(
    name = "FetchManagerImplTestsLib",
    testonly = True,
    srcs = glob([
        "Tests/**/*.swift",
    ]),
    deps = [
        ":FetchManagerImpl",
        "//submodules/AccountContext:AccountContext",
        "//submodules/Postbox:Postbox",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/Utils/RangeSet:RangeSet",
    ],
)

ios_test_runner(
    name = "FetchManagerImplTestRunner",
    device_type = "iPhone 17",
    os_version = "26.5",
)

ios_unit_test(
    name = "FetchManagerImplTests",
    minimum_os_version = "15.0",
    runner = ":FetchManagerImplTestRunner",
    deps = [
        ":FetchManagerImplTestsLib",
    ],
    visibility = [
        "//visibility:public",
    ],
)
