//
//  ContentView.swift
//  CompactNotificationView
//
//  Created by Balaji Venkatesh on 07/10/26.
//

import SwiftUI

struct ContentView: View {
    @State private var showPermissionView: Bool = false
    var body: some View {
        NavigationStack {
            List {
                Section("Usage") {
                    Text(
                    """
                    **PermissionView(config) {**
                     // Primary Action
                    **} secondaryAction: {**
                     // Secondary Action
                    **}**
                    """
                    )
                    .font(.callout)
                    .monospaced()
                }
                
                Button("Show Permission View") {
                    showPermissionView.toggle()
                }
            }
            .listSectionSpacing(15)
            .navigationTitle("Compact")
            .navigationSubtitle("Navigation Permission View")
        }
        .sheet(isPresented: $showPermissionView) {
            NotificationPermissionView(config: .init()) {
                /// ASK PERMISSION HERE...
            } secondaryAction: {
                showPermissionView = false
            }
        }
    }
}

#Preview {
    ContentView()
}
