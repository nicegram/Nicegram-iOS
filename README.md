# Nicegram for iOS

Nicegram for iOS is an independent Telegram client built from the
[Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS) codebase. It keeps
Telegram account and chat compatibility while adding Nicegram account management,
privacy, messaging, translation, media, AI, and wallet integration surfaces.

- Product: [nicegram.me](https://nicegram.me)
- Install: [Apple App Store](https://apps.apple.com/app/id1608870673)
- User documentation: [Nicegram Help Center](https://wiki.nicegram.me)
- Upstream: [Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS)

Nicegram is not affiliated with Telegram.

## Nicegram additions visible in this repository

The public host project includes or integrates:

- expanded multi-account handling and account-transfer entry points;
- Double Bottom and hidden-chat behavior;
- local quick replies and additional message actions;
- incoming/outgoing translation and speech-to-text helpers;
- profile ID, registration-date, and privacy-related controls;
- round-video and media conveniences;
- call-recording integration;
- entry points for Nicegram AI, subscriptions, wallet, dApps, agents, and other
  remotely configured product surfaces.

Some integrations depend on private submodules, backend services, entitlements, or
remote configuration. A type or navigation entry in this repository is not proof
that a feature is available to every App Store user. See the
[platform matrix](https://wiki.nicegram.me/getting-started/availability) for public
availability language.

## Requirements

- macOS with the Xcode version declared in [`versions.json`](versions.json)
- Python 3
- Bazel and the other tool versions checked by Nicegram’s inherited build system
- iOS 15 or later for the current application target
- access to any private submodules or signing assets required by the configuration
  you intend to build

## Get the code

```bash
git clone https://github.com/nicegram/Nicegram-iOS.git
cd Nicegram-iOS
git submodule update --init --recursive
```

The recursive submodule step can require credentials for Nicegram-private
dependencies. If you only need to inspect the public host source, clone without
initializing those submodules.

## Generate a development project

1. Read Telegram’s [API ID requirements](https://core.telegram.org/api/obtaining_api_id)
   and [security guidelines](https://core.telegram.org/mtproto/security_guidelines).
2. Create a development configuration from
   `build-system/template_minimal_development_configuration.json` with your own
   bundle identity, API credentials, and Apple team.
3. Generate the project:

```bash
python3 build-system/Make/Make.py \
  --cacheDir="$HOME/telegram-bazel-cache" \
  generateProject \
  --configurationPath=build-system/template_minimal_development_configuration.json \
  --xcodeManagedCodesigning
```

For simulator-only work, add `--disableProvisioningProfiles`. A production Nicegram
build requires configuration and dependencies that are not intended to be copied
from the public repository.

## Licensing and trademarks

Follow the license files in this repository and the upstream Telegram requirements.
Do not publish an application using Nicegram or Telegram names, credentials, logos,
or signing assets without the relevant permission.
