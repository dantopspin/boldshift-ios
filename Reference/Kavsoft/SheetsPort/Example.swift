//
//  ContentView.swift
//  SheetsPort
//
//  Created by Balaji Venkatesh on 16/10/25.
//

import SwiftUI

struct ContentView: View {
    @State private var showSheet: Bool = false
    var body: some View {
        NavigationStack {
            List {
                Button("Show Sheet") {
                    showSheet.toggle()
                }
            }
            .navigationTitle("iOS 26 Style Sheet")
        }
        .iOS26Sheet(minimumCornerRadius: 30, padding: 25, isPresented: $showSheet) {
            Text("Hello World!")
                .presentationDetents([.height(80), .height(400), .fraction(0.99)])
                //.presentationBackgroundInteraction(.enabled(upThrough: .height(400)))
        } background: {
            Rectangle()
                .fill(.background)
        }
    }
}

#Preview {
    ContentView()
}
