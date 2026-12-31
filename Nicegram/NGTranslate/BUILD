load("@build_bazel_rules_apple//apple:ios.bzl", "ios_unit_test")
load("@build_bazel_rules_apple//apple/testing/default_runner:ios_test_runner.bzl", "ios_test_runner")
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "NGTranslate",
    module_name = "NGTranslate",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "@swiftpkg_nicegram_assistant_ios//:NGCore",
        "//submodules/AccountContext:AccountContext",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/TelegramCore:TelegramCore",        
        "//Nicegram/NGLogging:NGLogging",
        "//Nicegram/NGData:NGData",
        "//Nicegram/NGModels:NGModels",
        "//Nicegram/NGStrings:NGStrings",
        "//Nicegram/NGUtils:NGUtils"
    ],
    visibility = [
        "//visibility:public",
    ],
)

# The tests link the files they test and not `:NGTranslate`: that one depends on NGUtils and through it on WebRTC,
# which does not link into a test bundle.
swift_library(
    name = "NGTranslateTested",
    module_name = "NGTranslate",
    testonly = True,
    srcs = [
        "Sources/GoogleTranslationEngine.swift",
        "Sources/InstantPageTextToTranslate.swift",
        "Sources/LanguageCode.swift",
        "Sources/MessageTextToTranslate.swift",
        "Sources/OnDeviceTranslationEngine.swift",
        "Sources/TextParts.swift",
        "Sources/TranslationEngine.swift",
    ],
    deps = [
        "//Nicegram/NGLogging:NGLogging",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/TelegramCore:TelegramCore",
        "@swiftpkg_nicegram_assistant_ios//:NGCore",
    ],
)

swift_library(
    name = "NGTranslateTestsLib",
    testonly = True,
    srcs = glob([
        "Tests/**/*.swift",
    ]),
    deps = [
        ":NGTranslateTested",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/TelegramCore:TelegramCore",
    ],
)

ios_test_runner(
    name = "NGTranslateTestRunner",
    device_type = "iPhone 17",
    os_version = "26.5",
)

ios_unit_test(
    name = "NGTranslateTests",
    minimum_os_version = "15.0",
    runner = ":NGTranslateTestRunner",
    deps = [
        ":NGTranslateTestsLib",
    ],
    visibility = [
        "//visibility:public",
    ],
)
