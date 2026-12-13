//
//  ContentView.swift
//  AMPlayer
//
//  Created by Balaji Venkatesh on 09/09/26.
//

import SwiftUI

/// Sample Tabs
enum AppTab: String {
    case home = "Home"
    case new = "New"
    case radio = "Radio"
    case library = "Library"
    case search = "Search"
    
    var symbol: String {
        switch self {
        case .home:
            return "house"
        case .new:
            return "square.grid.2x2.fill"
        case .radio:
            return "dot.radiowaves.left.and.right"
        case .library:
            return "music.note.square.stack"
        case .search:
            return "magnifyingglass"
        }
    }
    
    @ContentBuilder
    var tabLabel: some View {
        Group {
            Text(self.rawValue)
            Image(systemName: self.symbol)
        }
    }
}

struct ContentView: View {
    @State private var config: PlayerContainerConfig = .init()
    var body: some View {
        TabView {
            Tab.init {
                /// Dummy Scrollview to illustrate minimize tab behaviour
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(), count: 2)) {
                        ForEach(0..<30) { _ in
                            RoundedRectangle(cornerRadius: 10)
                                .fill(.fill.opacity(0.5))
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                    .padding(15)
                }
            } label: {
                AppTab.home.tabLabel
            }
            
            Tab.init {
                
            } label: {
                AppTab.new.tabLabel
            }
            
            Tab.init {
                
            } label: {
                AppTab.radio.tabLabel
            }
            
            Tab.init {
                
            } label: {
                AppTab.library.tabLabel
            }
            
            Tab.init(role: .search) {
                
            } label: {
                AppTab.search.tabLabel
            }
        }
        /// I'm going to place the expanded player as the same tab view context and not as any fullscreencover or any sheet, as it depends on the bottom accessory!
        .overlay(alignment: .topLeading) {
            if config.attachExpandedPlayer {
                PlayerContainer(config: $config)
                    .transition(.identity)
            }
        }
        .tabViewBottomAccessory(isEnabled: !config.attachExpandedPlayer) {
            PlayerContainer(config: $config)
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tint(.pink)
    }
}

#Preview {
    ContentView()
}
