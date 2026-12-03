//
//  VersionedItems.swift
//  SwiftUICommonModule
//
//  The SDK updates messages and channels in place, so a view that takes only the object doesn't see the changes.
//  The models give each object a version that increases when the object changes, and views take the object with its
//  version. SwiftUI then redraws only the views whose object changed.
//

import Foundation
@preconcurrency import SendbirdChatSDK

/// A message with the version of its content.
public struct MessageItem: Identifiable, Equatable {
    public let message: BaseMessage
    public let version: Int

    public init(message: BaseMessage, version: Int = 0) {
        self.message = message
        self.version = version
    }

    public var id: String { message.listID }

    public static func == (lhs: MessageItem, rhs: MessageItem) -> Bool {
        lhs.message === rhs.message && lhs.version == rhs.version
    }
}

/// A group channel with the version of its content.
public struct ChannelItem: Identifiable, Equatable {
    public let channel: GroupChannel
    public let version: Int

    public init(channel: GroupChannel, version: Int = 0) {
        self.channel = channel
        self.version = version
    }

    public var id: String { channel.channelURL }

    public static func == (lhs: ChannelItem, rhs: ChannelItem) -> Bool {
        lhs.channel === rhs.channel && lhs.version == rhs.version
    }
}

/// A navigation value for a channel. The SDK's channel objects hash by identity but compare by content,
/// which navigation can't rely on, so a route compares and hashes by channel URL.
public struct ChannelRoute<Channel: BaseChannel>: Hashable {
    public let channel: Channel

    public init(_ channel: Channel) {
        self.channel = channel
    }

    public static func == (lhs: ChannelRoute, rhs: ChannelRoute) -> Bool {
        lhs.channel.channelURL == rhs.channel.channelURL
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(channel.channelURL)
    }
}

/// The versions of the objects that changed in place, by ID, for a model that makes `MessageItem`s or `ChannelItem`s.
public struct Versions: Equatable {
    private var values: [String: Int] = [:]

    public init() { }

    public subscript(id: String) -> Int { values[id, default: 0] }

    public mutating func increase(_ ids: some Sequence<String>) {
        for id in ids { values[id, default: 0] += 1 }
    }
}
