//
//  BaseAppearance.swift
//  CommonModule
//
//  Created by Ernest Hong on 2022/02/13.
//

import UIKit

public struct BaseAppearance {
    
    public static func apply() {
        let tabBarAppearance: UITabBarAppearance = UITabBarAppearance()
        tabBarAppearance.configureWithDefaultBackground()
        tabBarAppearance.backgroundColor = .secondarySystemBackground
        UITabBar.appearance().standardAppearance = tabBarAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabBarAppearance
    }
    
}
