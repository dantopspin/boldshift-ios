//
//  ContentView.swift
//  ATPicker
//
//  Created by Balaji Venkatesh on 10/10/26.
//

import SwiftUI

struct ContentView: View {
    @State private var showPicker: Bool = false
    @AppStorage("theme") private var activeTheme: Theme = .light
    @Environment(\.colorScheme) private var colorScheme
    var body: some View {
        NavigationStack {
            List {
                Section("Appearance") {
                    Button("Change Theme") {
                        showPicker.toggle()
                    }
                }
            }
            .navigationTitle("Settings")
        }
        .themePicker(
            isPresented: $showPicker,
            value: $activeTheme,
            envColorScheme: colorScheme
        )
        .preferredColorScheme(activeTheme == .light ? .light : activeTheme == .dark ? .dark : nil)
    }
}

#Preview {
    ContentView()
}
