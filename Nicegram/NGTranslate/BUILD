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

swift_library(
    name = "NGTranslateTestsLib",
    testonly = True,
    srcs = glob([
        "Tests/**/*.swift",
    ]),
    deps = [
        ":NGTranslate",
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
