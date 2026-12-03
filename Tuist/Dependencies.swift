//
//  Dependencies.swift
//  Config
//
//  Created by Ernest Hong on 2022/03/15.
//

import ProjectDescription

let dependencies = Dependencies(
    swiftPackageManager: .init(
        [
            .remote(url: "https://github.com/sendbird/sendbird-chat-sdk-ios", requirement: .exact("4.39.15")),
            .remote(url: "https://github.com/onevcat/Kingfisher", requirement: .exact("8.16.0")),
        ],
        // The SDK packages declare iOS 13, which Xcode 27 no longer accepts. The samples need a later iOS anyway.
        baseSettings: .settings(base: ["IPHONEOS_DEPLOYMENT_TARGET": "15.0"])
    ),
    platforms: [.iOS]
)
