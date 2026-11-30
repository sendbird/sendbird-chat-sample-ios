# [Sendbird Chat](https://sendbird.com/docs/chat) SDK Sample for iOS

[![Platform](https://img.shields.io/badge/Platform-iOS-orange.svg)](https://github.com/sendbird/sendbird-chat-sample-ios)
[![Language](https://img.shields.io/badge/Language-Swift-orange.svg)](https://github.com/sendbird/sendbird-chat-sample-ios)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Tuist - Build](https://github.com/sendbird/sendbird-chat-sample-ios/actions/workflows/tuist-build.yml/badge.svg)](https://github.com/sendbird/sendbird-chat-sample-ios/actions/workflows/tuist-build.yml)

This repository provides one small app per feature of the [Sendbird Chat SDK for iOS](https://github.com/sendbird/sendbird-chat-sdk-ios) (v4).
Every feature has two versions:

- **SwiftUI sample** in [`SwiftUIApps`](SwiftUIApps): SwiftUI, iOS 26, Swift 6 with strict concurrency, `@Observable` models and async/await. Start here.
- **UIKit sample** in [`Apps`](Apps): UIKit view controllers, iOS 16.

Each sample focuses on one feature. Open the app file of a SwiftUI sample, for example
[`SwiftUIApps/ReactToMessageGroupChannel/Sources/ReactToMessageGroupChannelApp.swift`](SwiftUIApps/ReactToMessageGroupChannel/Sources/ReactToMessageGroupChannelApp.swift),
to see the SDK calls of that feature.

## 🔒 Security tip
When a new Sendbird application is created in the dashboard the default security settings are set permissive to simplify running samples and implementing your first code.

Before launching make sure to review the security tab under ⚙️ Settings -> Security, and set Access token permission to Read Only or Disabled so that unauthenticated users can not login as someone else. And review the Access Control lists. Most apps will want to disable "Allow retrieving user list" as that could expose usage numbers and other information.

## Requirements

- Xcode 26 or later
- [Tuist](https://github.com/tuist/tuist) 3.17.0, the version in [`.tuist-version`](.tuist-version). Tuist generates the Xcode workspace and fetches the Swift packages.

## Build with Claude Code or Codex

Two Sendbird plugins for Claude Code and Codex help you add this SDK to your iOS app:

- The [Sendbird Client Plugin](https://tools.docs.sendbird.com/plugins/client) writes setup and feature code from verified Sendbird documentation and the Sendbird SDK you have installed.
- The [Sendbird CLI plugin](https://tools.docs.sendbird.com/plugins/cli) signs you in to Sendbird and manages your apps, users, and channels with the Sendbird CLI. The client plugin can take the App ID from the app you choose there.

In Claude Code:

```bash
claude plugin marketplace add sendbird/sendbird-plugins
claude plugin install sendbird-client@sendbird
claude plugin install sendbird-cli@sendbird
```

Start a new session, run `/sendbird-cli:sendbird-setup` to sign in and choose your app, and then run `/sendbird-client:setup --product chat` in your project.

In Codex:

```bash
codex plugin marketplace add sendbird/sendbird-plugins
codex plugin add sendbird-client@sendbird
codex plugin add sendbird-cli@sendbird
```

Start a new session, call `$sendbird-cli:sendbird-setup` to sign in and choose your app, and then call `$sendbird-client:setup --product chat` in your project.

See the [Client plugin guide](https://tools.docs.sendbird.com/plugins/client) and the [CLI plugin guide](https://tools.docs.sendbird.com/plugins/cli) for setup details and example requests.

The client plugin runs local shell scripts as hooks. Review [What runs on your machine](https://github.com/sendbird/sendbird-client-plugin#what-runs-on-your-machine) before installing.

## 🚀 Get started

### 1. Install Tuist

Download the Tuist release pinned in `.tuist-version` and put it on your `PATH`:

```bash
TUIST_VERSION=$(cat .tuist-version)
curl -sSL -o /tmp/tuist.zip "https://github.com/tuist/tuist/releases/download/${TUIST_VERSION}/tuist.zip"
mkdir -p ~/.local/share/tuist-${TUIST_VERSION}
unzip -o -q /tmp/tuist.zip -d ~/.local/share/tuist-${TUIST_VERSION}
export PATH="$HOME/.local/share/tuist-${TUIST_VERSION}:$PATH"
```

### 2. Fetch dependencies

```bash
tuist fetch
```

### 3. Generate the Xcode workspace

```bash
tuist generate
```

### 4. Run a sample

1. Open `Samples.xcworkspace`.
2. Select the scheme of the feature. The SwiftUI sample of a feature is `<Feature>SwiftUI`, the UIKit sample is `<Feature>`.
3. Run it on a simulator or a device, and connect with any user ID.

The samples use a public sample application. To use your own application:

- SwiftUI samples: pass your application ID in the app file, `SampleEnvironment.initializeSendbirdChat(applicationId: "<YOUR_APP_ID>")`.
- UIKit samples: change the application ID in [`EnvironmentUseCase.swift`](Modules/CommonModule/Sources/UseCase/EnvironmentUseCase.swift).

### 5. Receive push notifications (optional)

`PushNotificationsGroupChannel`, `PushNotificationsTranslationGroupChannel` and `UserDoNotDisturbSnooze` receive push notifications through APNs. They need your own Apple team and Sendbird application, because APNs only delivers to apps signed by the team that owns the key.

1. In [`Project+Templates.swift`](Tuist/ProjectDescriptionHelpers/Project+Templates.swift), change the team ID `RM4A5PXTUX` to yours and the bundle ID prefix `com.sendbird.chat` to one your team owns, then run `tuist generate` again.
2. Create an APNs authentication key (.p8) in your Apple Developer account.
3. In your Sendbird dashboard, go to Settings > Chat > Push notifications and add an APNs credential for each bundle ID with the .p8, its key ID and your team ID. Use Development for debug builds and simulators.
4. Use your application ID, as described in [Run a sample](#4-run-a-sample).
5. Run the sample, allow notifications and send a message to the user from another device while the app is in the background. By default, Sendbird sends push notifications only to users who aren't connected.

## 📚 Features

### Group channel

| Feature | SwiftUI sample | UIKit sample |
| --- | --- | --- |
| **AddRemoveOperatorsGroupChannel** — Add and remove operators of a group channel | [SwiftUIApps/AddRemoveOperatorsGroupChannel](SwiftUIApps/AddRemoveOperatorsGroupChannel) | [Apps/AddRemoveOperatorsGroupChannel](Apps/AddRemoveOperatorsGroupChannel) |
| **BanUnBanUserGroupChannel** — Ban and unban members of a group channel | [SwiftUIApps/BanUnBanUserGroupChannel](SwiftUIApps/BanUnBanUserGroupChannel) | [Apps/BanUnBanUserGroupChannel](Apps/BanUnBanUserGroupChannel) |
| **BasicGroupChannel** — Create group channels, send text and file messages, edit, delete and resend them, invite and list members, leave and delete channels | [SwiftUIApps/BasicGroupChannel](SwiftUIApps/BasicGroupChannel) | [Apps/BasicGroupChannel](Apps/BasicGroupChannel) |
| **CategorizeMessageGroupChannel** — Categorize messages with their custom type and list the messages of a category | [SwiftUIApps/CategorizeMessageGroupChannel](SwiftUIApps/CategorizeMessageGroupChannel) | [Apps/CategorizeMessageGroupChannel](Apps/CategorizeMessageGroupChannel) |
| **CategorizeWithCustomTypeGroupChannel** — Create and list group channels by custom type | [SwiftUIApps/CategorizeWithCustomTypeGroupChannel](SwiftUIApps/CategorizeWithCustomTypeGroupChannel) | [Apps/CategorizeWithCustomTypeGroupChannel](Apps/CategorizeWithCustomTypeGroupChannel) |
| **ChannelTypesGroupChannel** — Create private, public and super group channels | [SwiftUIApps/ChannelTypesGroupChannel](SwiftUIApps/ChannelTypesGroupChannel) | [Apps/ChannelTypesGroupChannel](Apps/ChannelTypesGroupChannel) |
| **FreezeUnFreezeGroupChannel** — Freeze and unfreeze a group channel | [SwiftUIApps/FreezeUnFreezeGroupChannel](SwiftUIApps/FreezeUnFreezeGroupChannel) | [Apps/FreezeUnFreezeGroupChannel](Apps/FreezeUnFreezeGroupChannel) |
| **HideOrArchiveGroupChannel** — Hide, archive and unhide group channels | [SwiftUIApps/HideOrArchiveGroupChannel](SwiftUIApps/HideOrArchiveGroupChannel) | [Apps/HideOrArchiveGroupChannel](Apps/HideOrArchiveGroupChannel) |
| **LocalCachingGroupChannel** — Keep channels and messages in the local cache with collections | [SwiftUIApps/LocalCachingGroupChannel](SwiftUIApps/LocalCachingGroupChannel) | [Apps/LocalCachingGroupChannel](Apps/LocalCachingGroupChannel) |
| **MarkAsReadGroupChannel** — Mark one or all channels as read and see when other members read a channel | [SwiftUIApps/MarkAsReadGroupChannel](SwiftUIApps/MarkAsReadGroupChannel) | [Apps/MarkAsReadGroupChannel](Apps/MarkAsReadGroupChannel) |
| **MembersReadMessageGroupChannel** — Show which members read a message | [SwiftUIApps/MembersReadMessageGroupChannel](SwiftUIApps/MembersReadMessageGroupChannel) | [Apps/MembersReadMessageGroupChannel](Apps/MembersReadMessageGroupChannel) |
| **MembersUnReadMessageGroupChannel** — Show which members have not read a message | [SwiftUIApps/MembersUnReadMessageGroupChannel](SwiftUIApps/MembersUnReadMessageGroupChannel) | [Apps/MembersUnReadMessageGroupChannel](Apps/MembersUnReadMessageGroupChannel) |
| **MentionUsersInMessageGroupChannel** — Mention members in a message | [SwiftUIApps/MentionUsersInMessageGroupChannel](SwiftUIApps/MentionUsersInMessageGroupChannel) | [Apps/MentionUsersInMessageGroupChannel](Apps/MentionUsersInMessageGroupChannel) |
| **MessageThreadingGroupChannel** — Reply to a message in a thread | [SwiftUIApps/MessageThreadingGroupChannel](SwiftUIApps/MessageThreadingGroupChannel) | [Apps/MessageThreadingGroupChannel](Apps/MessageThreadingGroupChannel) |
| **MessageUndeliveredCountGroupChannel** — Show how many members have not received a message | [SwiftUIApps/MessageUndeliveredCountGroupChannel](SwiftUIApps/MessageUndeliveredCountGroupChannel) | [Apps/MessageUndeliveredCountGroupChannel](Apps/MessageUndeliveredCountGroupChannel) |
| **MuteAndUnMuteUsersGroupChannel** — Mute and unmute members of a group channel | [SwiftUIApps/MuteAndUnMuteUsersGroupChannel](SwiftUIApps/MuteAndUnMuteUsersGroupChannel) | [Apps/MuteAndUnMuteUsersGroupChannel](Apps/MuteAndUnMuteUsersGroupChannel) |
| **MutedAndBannedUsersListGroupChannel** — List the muted and banned members of a group channel | [SwiftUIApps/MutedAndBannedUsersListGroupChannel](SwiftUIApps/MutedAndBannedUsersListGroupChannel) | [Apps/MutedAndBannedUsersListGroupChannel](Apps/MutedAndBannedUsersListGroupChannel) |
| **OpenGraphTagsGroupChannel** — Show link previews with Open Graph tags | [SwiftUIApps/OpenGraphTagsGroupChannel](SwiftUIApps/OpenGraphTagsGroupChannel) | [Apps/OpenGraphTagsGroupChannel](Apps/OpenGraphTagsGroupChannel) |
| **OperatorsListGroupChannel** — List the operators of a group channel | [SwiftUIApps/OperatorsListGroupChannel](SwiftUIApps/OperatorsListGroupChannel) | [Apps/OperatorsListGroupChannel](Apps/OperatorsListGroupChannel) |
| **OrderedMembersOperatorsGroupChannel** — List members with operators first | [SwiftUIApps/OrderedMembersOperatorsGroupChannel](SwiftUIApps/OrderedMembersOperatorsGroupChannel) | [Apps/OrderedMembersOperatorsGroupChannel](Apps/OrderedMembersOperatorsGroupChannel) |
| **PinMessageGroupChannel** — Pin and unpin messages | [SwiftUIApps/PinMessageGroupChannel](SwiftUIApps/PinMessageGroupChannel) | [Apps/PinMessageGroupChannel](Apps/PinMessageGroupChannel) |
| **PollsGroupChannel** — Create polls, vote and see the results in real time | [SwiftUIApps/PollsGroupChannel](SwiftUIApps/PollsGroupChannel) | [Apps/PollsGroupChannel](Apps/PollsGroupChannel) |
| **PushNotificationsGroupChannel** — Register the APNs device token and choose which messages send push notifications | [SwiftUIApps/PushNotificationsGroupChannel](SwiftUIApps/PushNotificationsGroupChannel) | [Apps/PushNotificationsGroupChannel](Apps/PushNotificationsGroupChannel) |
| **PushNotificationsTranslationGroupChannel** — Receive push notifications translated into preferred languages | [SwiftUIApps/PushNotificationsTranslationGroupChannel](SwiftUIApps/PushNotificationsTranslationGroupChannel) | [Apps/PushNotificationsTranslationGroupChannel](Apps/PushNotificationsTranslationGroupChannel) |
| **ReactToMessageGroupChannel** — Add and remove emoji reactions to messages | [SwiftUIApps/ReactToMessageGroupChannel](SwiftUIApps/ReactToMessageGroupChannel) | [Apps/ReactToMessageGroupChannel](Apps/ReactToMessageGroupChannel) |
| **ReportMessageUserGroupChannel** — Report messages, users and channels | [SwiftUIApps/ReportMessageUserGroupChannel](SwiftUIApps/ReportMessageUserGroupChannel) | [Apps/ReportMessageUserGroupChannel](Apps/ReportMessageUserGroupChannel) |
| **ScheduledMessagesGroupChannel** — Schedule messages, and update, send now or cancel them | [SwiftUIApps/ScheduledMessagesGroupChannel](SwiftUIApps/ScheduledMessagesGroupChannel) | [Apps/ScheduledMessagesGroupChannel](Apps/ScheduledMessagesGroupChannel) |
| **TrackFileUploadAndCancelGroupChannel** — Track the upload progress of a file and cancel it | [SwiftUIApps/TrackFileUploadAndCancelGroupChannel](SwiftUIApps/TrackFileUploadAndCancelGroupChannel) | [Apps/TrackFileUploadAndCancelGroupChannel](Apps/TrackFileUploadAndCancelGroupChannel) |
| **TypingIndicatorGroupChannel** — Show who is typing | [SwiftUIApps/TypingIndicatorGroupChannel](SwiftUIApps/TypingIndicatorGroupChannel) | [Apps/TypingIndicatorGroupChannel](Apps/TypingIndicatorGroupChannel) |
| **UpdateDeleteMessageGroupChannel** — Update and delete messages | [SwiftUIApps/UpdateDeleteMessageGroupChannel](SwiftUIApps/UpdateDeleteMessageGroupChannel) | [Apps/UpdateDeleteMessageGroupChannel](Apps/UpdateDeleteMessageGroupChannel) |
| **iOSTrueGroupChannel** — Show the connection state of the current user and whether members are online | [SwiftUIApps/iOSTrueGroupChannel](SwiftUIApps/iOSTrueGroupChannel) | [Apps/iOSTrueGroupChannel](Apps/iOSTrueGroupChannel) |

### Open channel

| Feature | SwiftUI sample | UIKit sample |
| --- | --- | --- |
| **AddExtraDataMessageOpenChannel** — Add extra data to messages with meta arrays | [SwiftUIApps/AddExtraDataMessageOpenChannel](SwiftUIApps/AddExtraDataMessageOpenChannel) | [Apps/AddExtraDataMessageOpenChannel](Apps/AddExtraDataMessageOpenChannel) |
| **AddStructuredDataMessageOpenChannel** — Add structured data to messages | [SwiftUIApps/AddStructuredDataMessageOpenChannel](SwiftUIApps/AddStructuredDataMessageOpenChannel) | [Apps/AddStructuredDataMessageOpenChannel](Apps/AddStructuredDataMessageOpenChannel) |
| **BasicOpenChannel** — Create and enter open channels, send text and file messages, edit, delete and resend them, list participants | [SwiftUIApps/BasicOpenChannel](SwiftUIApps/BasicOpenChannel) | [Apps/BasicOpenChannel](Apps/BasicOpenChannel) |
| **CategorizeMessageOpenChannel** — Categorize messages with their custom type | [SwiftUIApps/CategorizeMessageOpenChannel](SwiftUIApps/CategorizeMessageOpenChannel) | [Apps/CategorizeMessageOpenChannel](Apps/CategorizeMessageOpenChannel) |
| **CategorizeWithCustomTypeOpenChannel** — Create and list open channels by custom type | [SwiftUIApps/CategorizeWithCustomTypeOpenChannel](SwiftUIApps/CategorizeWithCustomTypeOpenChannel) | [Apps/CategorizeWithCustomTypeOpenChannel](Apps/CategorizeWithCustomTypeOpenChannel) |
| **CopyMessageOpenChannel** — Copy a message to another channel | [SwiftUIApps/CopyMessageOpenChannel](SwiftUIApps/CopyMessageOpenChannel) | [Apps/CopyMessageOpenChannel](Apps/CopyMessageOpenChannel) |
| **DeleteMessageOpenChannel** — Delete messages | [SwiftUIApps/DeleteMessageOpenChannel](SwiftUIApps/DeleteMessageOpenChannel) | [Apps/DeleteMessageOpenChannel](Apps/DeleteMessageOpenChannel) |
| **GenerateThumbnailForFileOpenChannel** — Generate thumbnails of image files | [SwiftUIApps/GenerateThumbnailForFileOpenChannel](SwiftUIApps/GenerateThumbnailForFileOpenChannel) | [Apps/GenerateThumbnailForFileOpenChannel](Apps/GenerateThumbnailForFileOpenChannel) |
| **MentionUsersInMessageOpenChannel** — Mention participants in a message | [SwiftUIApps/MentionUsersInMessageOpenChannel](SwiftUIApps/MentionUsersInMessageOpenChannel) | [Apps/MentionUsersInMessageOpenChannel](Apps/MentionUsersInMessageOpenChannel) |
| **MessageThreadingOpenChannel** — Reply to a message in a thread | [SwiftUIApps/MessageThreadingOpenChannel](SwiftUIApps/MessageThreadingOpenChannel) | [Apps/MessageThreadingOpenChannel](Apps/MessageThreadingOpenChannel) |
| **MetaDataCounterOpenChannel** — Store channel metadata and meta counters | [SwiftUIApps/MetaDataCounterOpenChannel](SwiftUIApps/MetaDataCounterOpenChannel) | [Apps/MetaDataCounterOpenChannel](Apps/MetaDataCounterOpenChannel) |
| **OpenGraphTagsOpenChannel** — Show link previews with Open Graph tags | [SwiftUIApps/OpenGraphTagsOpenChannel](SwiftUIApps/OpenGraphTagsOpenChannel) | [Apps/OpenGraphTagsOpenChannel](Apps/OpenGraphTagsOpenChannel) |
| **ReportMessageUserOpenChannel** — Report messages, users and channels | [SwiftUIApps/ReportMessageUserOpenChannel](SwiftUIApps/ReportMessageUserOpenChannel) | [Apps/ReportMessageUserOpenChannel](Apps/ReportMessageUserOpenChannel) |
| **SendVariousTypesOfFileOpenChannel** — Send images, videos and other files | [SwiftUIApps/SendVariousTypesOfFileOpenChannel](SwiftUIApps/SendVariousTypesOfFileOpenChannel) | [Apps/SendVariousTypesOfFileOpenChannel](Apps/SendVariousTypesOfFileOpenChannel) |
| **UpdateMessageOpenChannel** — Update messages | [SwiftUIApps/UpdateMessageOpenChannel](SwiftUIApps/UpdateMessageOpenChannel) | [Apps/UpdateMessageOpenChannel](Apps/UpdateMessageOpenChannel) |

### User

| Feature | SwiftUI sample | UIKit sample |
| --- | --- | --- |
| **UserDoNotDisturbSnooze** — Set Do Not Disturb schedules and snooze notifications | [SwiftUIApps/UserDoNotDisturbSnooze](SwiftUIApps/UserDoNotDisturbSnooze) | [Apps/UserDoNotDisturbSnooze](Apps/UserDoNotDisturbSnooze) |
| **UserNickNameAndPicture** — Update the nickname and the profile image | [SwiftUIApps/UserNickNameAndPicture](SwiftUIApps/UserNickNameAndPicture) | [Apps/UserNickNameAndPicture](Apps/UserNickNameAndPicture) |

## 🏗 Project structure

```
.
├── Samples.xcworkspace          # Generated by `tuist generate`
├── SwiftUIApps                  # SwiftUI samples, one folder per feature
│   ├── BasicGroupChannel
│   ├── BasicOpenChannel
│   └── <Feature>
├── Apps                         # UIKit samples, one folder per feature
│   ├── BasicGroupChannel
│   ├── BasicOpenChannel
│   └── <Feature>
├── Modules
│   ├── SwiftUICommonModule      # Screens and models shared by the SwiftUI samples
│   └── CommonModule             # Use cases and views shared by the UIKit samples
└── Tuist                        # Project templates and dependencies
```

### [SwiftUICommonModule](Modules/SwiftUICommonModule)

The building blocks of the SwiftUI samples. A feature sample is usually one app file that adds its feature to these screens.

- [`Core`](Modules/SwiftUICommonModule/Sources/Core): SDK initialization, the connected session (`ChatSession`), a paged list model for SDK queries,
  and async/await wrappers of the completion-handler APIs of the SDK that the samples use.
- [`GroupChannel`](Modules/SwiftUICommonModule/Sources/GroupChannel) and [`OpenChannel`](Modules/SwiftUICommonModule/Sources/OpenChannel):
  `@Observable` models of a channel list and a channel, built on the SDK's `GroupChannelCollection` and `MessageCollection`.
- [`Views`](Modules/SwiftUICommonModule/Sources/Views): the login screen, channel lists, channel screens, the message list and input, members and settings.
- [`SampleCustomization.swift`](Modules/SwiftUICommonModule/Sources/Views/Customization/SampleCustomization.swift):
  view modifiers that add a feature to the shared screens, for example `.messageAccessory { message in ReactionsView(message: message) }`.

### [CommonModule](Modules/CommonModule)

The shared code of the UIKit samples.

- [UseCase](Modules/CommonModule/Sources/UseCase): SDK logic grouped by concept, such as loading the messages of a channel, independent of a screen.
- [View](Modules/CommonModule/Sources/View): small views used by both group and open channel samples.

# 🛠 For contributors

## 📲 How to add a feature sample

1. Copy [SwiftUIApps/BasicGroupChannel](SwiftUIApps/BasicGroupChannel) or [SwiftUIApps/BasicOpenChannel](SwiftUIApps/BasicOpenChannel) to `SwiftUIApps/<Feature>`,
   and [Apps/BasicGroupChannel](Apps/BasicGroupChannel) or [Apps/BasicOpenChannel](Apps/BasicOpenChannel) to `Apps/<Feature>`.
2. Rename the app name in each `Project.swift`:
```swift
let project = Project.swiftUIApp(name: "<Feature>") // SwiftUIApps/<Feature>/Project.swift
let project = Project.app(name: "<Feature>")        // Apps/<Feature>/Project.swift
```
3. Generate the workspace again. Tuist collects the source files at generation time, so run it after adding or removing any file.
```bash
tuist generate
```

## Considerations in real world app
 - In this sample repo users are connecting to sendbird using a user ID (Sendbird Dashboard --> Security --> Read & Write). Read & Write is not secure and will create a new user automatically from the SDK if none exists. In production be sure to change the Sendbird Dashboard security settings to Deny login, and [authenticate users](https://sendbird.com/docs/chat/v4/ios/guides/authentication#2-connect-to-sendbird-server-with-a-user-id-and-an-access-token) with a Sendbird generated Session Token.
