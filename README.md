# [Sendbird Chat](https://sendbird.com/docs/chat) SDK Sample for iOS

[![Platform](https://img.shields.io/badge/Platform-iOS-orange.svg)](https://github.com/sendbird/sendbird-chat-sample-ios)
[![Language](https://img.shields.io/badge/Language-Swift-orange.svg)](https://github.com/sendbird/sendbird-chat-sample-ios)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Tuist - Build](https://github.com/sendbird/sendbird-chat-sample-ios/actions/workflows/tuist-build.yml/badge.svg)](https://github.com/sendbird/sendbird-chat-sample-ios/actions/workflows/tuist-build.yml)

This repository provides one small app per feature of the [Sendbird Chat SDK for iOS](https://github.com/sendbird/sendbird-chat-sdk-ios) (v4).
Every feature has two versions:

- **SwiftUI sample** in [`SwiftUIApps`](SwiftUIApps): SwiftUI, iOS 18, Swift 6 with strict concurrency, `@Observable` models and async/await. Start here.
- **UIKit sample** in [`Apps`](Apps): UIKit view controllers, iOS 16.

Each sample focuses on one feature. Open the app file of a SwiftUI sample, for example
[`SwiftUIApps/ReactToMessageGroupChannel/Sources/ReactToMessageGroupChannelApp.swift`](SwiftUIApps/ReactToMessageGroupChannel/Sources/ReactToMessageGroupChannelApp.swift),
to see the SDK calls of that feature.

## Configure your application

If you use the default sample App ID, skip this section: leave **Access token** empty, and sign in as `sample-alice` on one simulator and as `sample-bob` on another. Everyone who tries the samples shares this application, so use test data only.

To use your own application, create or select a test application in the [Sendbird Dashboard](https://dashboard.sendbird.com). Copy its App ID to the file for your sample.

- SwiftUI samples: `sampleApplicationId` in [`SampleEnvironment.swift`](Modules/SwiftUICommonModule/Sources/Core/SampleEnvironment.swift).
- UIKit samples: `ApplicationId.sample` in [`EnvironmentUseCase.swift`](Modules/CommonModule/Sources/UseCase/EnvironmentUseCase.swift).

You don't need to change any security setting. Keep **Access token permission** on **Deny login** and **Allow retrieving user list** off, which are the defaults for new applications. The sample signs in with an access token and offers only its own two test users as chat partners.

### 1. Create two test users

Create `sample-alice` and `sample-bob` with an access token each, in one of these ways. An access token works like a password: keep it out of your code, Git, and chats.

**Sendbird Dashboard** — Select your application in the [Sendbird Dashboard](https://dashboard.sendbird.com), go to **Users**, and click **Create user+**. Enter the user ID and a nickname, select **Issue access token**, and click **Create**. Copy the access token of each user.

**Claude Code or Codex** — With the [Sendbird Client Plugin](#build-with-claude-code-or-codex) and the Sendbird CLI plugin installed, ask:

```text
In test app `YOUR_APP_ID`, create `sample-alice` and `sample-bob`. For existing users, ask before issuing new tokens. Save each access token to a separate private file outside this repository and tell me the paths. Keep tokens out of chat and Git. Leave the code and app settings unchanged.
```

**Sendbird CLI** — Use a verified Sendbird account and [Sendbird CLI](https://tools.docs.sendbird.com/readme/quickstart) 0.7.0 or later. CLI 0.7.0 requires Node.js 22.23.4+ (22.x) or 24.22.1+ (24.x).

```sh
npm install -g @sendbird/cli@latest
sendbird login
sendbird org list
sendbird app list
```

Replace `YOUR_ORG_ID` and `YOUR_APP_ID` with the IDs from the lists, and run both commands. Each one saves the new user, including the access token, to a new private file.

```sh
sendbird chat user create --org-id YOUR_ORG_ID --app-id YOUR_APP_ID --user-id sample-alice --nickname sample-alice --issue-access-token true --secret-output ~/sample-alice.json --yes
sendbird chat user create --org-id YOUR_ORG_ID --app-id YOUR_APP_ID --user-id sample-bob --nickname sample-bob --issue-access-token true --secret-output ~/sample-bob.json --yes
```

The token is the `access_token` value in each file. Delete the files when you finish testing.

### 2. Sign in

Sign in as `sample-alice` with its token on one simulator or device, and as `sample-bob` with its token on another. To start a channel, pick the other user. The sample doesn't store the token, so enter it again after you restart the app.

To use other user IDs, change them in `sampleUserIds` in [`SampleEnvironment.swift`](Modules/SwiftUICommonModule/Sources/Core/SampleEnvironment.swift) and `sampleUsers` in [`EnvironmentUseCase.swift`](Modules/CommonModule/Sources/UseCase/EnvironmentUseCase.swift).

### In production

Your app gets the access token from your own server. The server checks who the user is and issues the token with the [Platform API](https://sendbird.com/docs/chat/platform-api/v3/user/creating-users/create-a-user). Never put a Platform API token in the app. Get the users that a user can chat with from your server, too.

### If something doesn't work

- **Sign-in fails**: Check that the access token belongs to that user ID and that both are from the application whose App ID you use. A user ID without a token can't sign in while **Access token permission** is **Deny login**.
- **The CLI can't save the token**: `--secret-output` writes only to a new file. Use a path that doesn't exist yet.
- **Creating a channel fails**: Create both test users first. The sample shows their IDs even if they aren't in your application yet.

## 🔒 Security tip

In production, keep **Allow retrieving user list** off and **Access token permission** on **Deny login**, and [authenticate users](https://sendbird.com/docs/chat/v4/ios/guides/authentication#2-connect-to-sendbird-server-with-a-user-id-and-an-access-token) with a token that your server gets from Sendbird.

## Requirements

- Xcode 26 or later
- [Tuist](https://github.com/tuist/tuist) 3.17.0, the version in [`.tuist-version`](.tuist-version). Tuist generates the Xcode workspace and fetches the Swift packages.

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
3. Run it on a simulator. With the default App ID, sign in as `sample-alice` and leave **Access token** empty.

To use your own App ID, see [Configure your application](#configure-your-application).

To run a sample on a device, change the team ID `RM4A5PXTUX` and the bundle ID prefix `com.sendbird.chat` in [`Project+Templates.swift`](Tuist/ProjectDescriptionHelpers/Project+Templates.swift) to yours, and run `tuist generate` again.

## Build with Claude Code or Codex

The [Sendbird Client Plugin](https://tools.docs.sendbird.com/plugins/client) is Sendbird's official plugin for Claude Code and Codex. It adds Sendbird Chat, UIKit, and Calls (1-to-1 voice and video calls) to iOS, Android, React, and React Native apps, writing code from Sendbird documentation and the Sendbird SDK installed in your project. Its source is at [sendbird/sendbird-client-plugin](https://github.com/sendbird/sendbird-client-plugin).

The [Sendbird CLI plugin](https://tools.docs.sendbird.com/plugins/cli) signs you in to Sendbird and manages your apps, users, and channels, and the Client Plugin can take the App ID from the app you choose there. The CLI plugin needs Node.js 22.23.4 or a later 22.x release, or 24.22.1 or a later 24.x release, and its setup installs the Sendbird CLI with npm if it is missing.

In Claude Code:

```bash
claude plugin marketplace add sendbird/sendbird-plugins
claude plugin install sendbird-client@sendbird
claude plugin install sendbird-cli@sendbird
```

Open this sample's folder in a new session and run `/sendbird-cli:sendbird-setup` to sign in and choose your app. Then ask for a feature, for example "set up push notifications".

In Codex:

```bash
codex plugin marketplace add sendbird/sendbird-plugins
codex plugin add sendbird-client@sendbird
codex plugin add sendbird-cli@sendbird
```

Start a new session. When Codex shows **Hooks need review**, choose **Review hooks**, check what each hook runs, and press `t` to trust them. Then call `$sendbird-cli:sendbird-setup` in this sample's folder to sign in and choose your app, and ask for a feature, for example "set up push notifications".

The Client Plugin runs local shell scripts as hooks. Review [What runs on your machine](https://github.com/sendbird/sendbird-client-plugin#what-runs-on-your-machine) before installing.

## Code snippets

The snippets come from the SwiftUI samples. The samples turn on local caching, and load channels and messages with `GroupChannelCollection` and `MessageCollection`.
Where the SDK has only a completion handler, the samples call an async wrapper from [`SendbirdChat+Async.swift`](Modules/SwiftUICommonModule/Sources/Core/SendbirdChat+Async.swift).

### Initialize and connect

From [`SampleEnvironment.swift`](Modules/SwiftUICommonModule/Sources/Core/SampleEnvironment.swift) and [`ChatSession.swift`](Modules/SwiftUICommonModule/Sources/Core/ChatSession.swift):

```swift
let params = InitParams(
    applicationId: applicationId,
    isLocalCachingEnabled: true,
    appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
)
SendbirdChat.initialize(params: params)

// The async wrapper of `connect(userId:authToken:completionHandler:)`.
let user = try await SendbirdChat.connect(userId: userId, authToken: accessToken)
```

### List group channels

From [`GroupChannelListModel.swift`](Modules/SwiftUICommonModule/Sources/GroupChannel/GroupChannelListModel.swift):

```swift
let query = GroupChannel.createMyGroupChannelListQuery {
    $0.order = .latestLastMessage
    $0.limit = 20
    $0.includeEmptyChannel = true
}
guard let collection = SendbirdChat.createGroupChannelCollection(query: query) else { return }
collection.delegate = events

// Loads the next page each time, while `collection.hasNext` is true.
_ = try await collection.loadMore()
channels = collection.channelList
```

### Load messages

From [`GroupChannelModel.swift`](Modules/SwiftUICommonModule/Sources/GroupChannel/GroupChannelModel.swift):

```swift
let collection = SendbirdChat.createMessageCollection(channel: channel, startingPoint: .max, params: params)
collection.delegate = events
collection.startCollection(
    initPolicy: .cacheAndReplaceByApi,
    cacheResultHandler: { _, _ in syncMessages() },  // The cached messages show first.
    apiResultHandler: { _, error in syncMessages() }  // Then the messages from the server.
)

// Loads the next older page each time, while `collection.hasPrevious` is true.
_ = try await collection.loadPrevious()
```

### Receive events

The collections report every change to their delegate, including new, updated and deleted messages. From [`GroupChannelModel.swift`](Modules/SwiftUICommonModule/Sources/GroupChannel/GroupChannelModel.swift):

```swift
/// The SDK calls delegates on the main queue by default.
@MainActor
final class MessageCollectionEvents: NSObject, @preconcurrency MessageCollectionDelegate {
    func messageCollection(_ collection: MessageCollection, context: MessageContext, channel: GroupChannel, addedMessages: [BaseMessage]) {
        onMessagesChange([])
    }

    func messageCollection(_ collection: MessageCollection, context: MessageContext, channel: GroupChannel, updatedMessages: [BaseMessage]) {
        onMessagesChange(updatedMessages)
    }

    // deletedMessages, updatedChannel, deletedChannel and didDetectHugeGap
}
```

The model is `@Observable`, so a view that reads `model.messages` redraws when it changes.

### Send a message

From [`GroupChannelModel.swift`](Modules/SwiftUICommonModule/Sources/GroupChannel/GroupChannelModel.swift):

```swift
channel.sendUserMessage(params: UserMessageCreateParams(message: text)) { message, error in
    // The sent or failed message.
}
```

The collection shows the pending message right away. The sent or failed message replaces it.

### Add a feature to the shared screens

A feature sample adds its views to the shared screens with view modifiers. A modifier for each message or channel takes a `ContentProvider`,
which makes the view from the message or channel. From [`ReactToMessageGroupChannelApp.swift`](SwiftUIApps/ReactToMessageGroupChannel/Sources/ReactToMessageGroupChannelApp.swift):

```swift
GroupChannelSampleView(title: "React to Message") { channel in
    // Messages carry their reactions only when the message list parameters include them.
    GroupChannelView(channel: channel, makeParams: Reactions.messageListParams)
}
.messageAccessory(ReactionBarAccessory())
.messageMenuItems(ReactionPickerMessageMenu())

struct ReactionBarAccessory: ContentProvider {
    func makeBody(_ item: MessageItem) -> some View {
        ReactionBar(item: item)
    }
}
```

Providers are `Equatable` values that store only plain values, such as enums and strings, so the shared screens
redraw their rows only when a provider changes. The views they return read state and actions from `@Observable` models
that the sample puts in the environment with `.environment(_:)`. Providers don't store SDK objects, such as
`GroupChannel` or `BaseMessage`: the SDK updates them in place, so a provider that keeps one compares equal to itself
after a change, and the change doesn't redraw its views. A view in a channel screen reads the channel from the model in
the environment, `@Environment(GroupChannelModel.self)` or `@Environment(OpenChannelModel.self)`.

The other modifiers, such as `.groupChannelHeader(_:)`, take the view itself.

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
  view modifiers that add a feature to the shared screens, for example `.messageAccessory(ReactionBarAccessory())`.

### [CommonModule](Modules/CommonModule)

The shared code of the UIKit samples.

- [UseCase](Modules/CommonModule/Sources/UseCase): SDK logic grouped by concept, such as loading the messages of a channel, independent of a screen.
- [View](Modules/CommonModule/Sources/View): small views used by both group and open channel samples.

## 🛠 For contributors

### 📲 How to add a feature sample

1. Copy [SwiftUIApps/BasicGroupChannel](SwiftUIApps/BasicGroupChannel) or [SwiftUIApps/BasicOpenChannel](SwiftUIApps/BasicOpenChannel) to `SwiftUIApps/<Feature>`.
2. Rename the app name in `SwiftUIApps/<Feature>/Project.swift`:
```swift
let project = Project.swiftUIApp(name: "<Feature>")
```
3. Generate the workspace again. Tuist collects the source files at generation time, so run it after adding or removing any file.
```bash
tuist generate
```

