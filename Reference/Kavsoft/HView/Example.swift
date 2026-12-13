//
//  ContentView.swift
//  HView
//
//  Created by Balaji Venkatesh on 04/11/26.
//

import SwiftUI

let description = "Lorem Ipsum is simply dummy text of the printing and typesetting industry."
struct ContentView: View {
    @State private var showHighlightView: Bool = false
    @State private var group: [Int: Highlight] = [:]
    var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                VStack(spacing: 15) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        
                        TextField("Search", text: .constant(""))
                    }
                    .padding(.horizontal, 15)
                    .padding(.vertical, 10)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .highlight(
                        order: 1,
                        title: "Search With Filters",
                        description: description,
                        maskShape: .capsule,
                        /// Use inset to enlarge the masking shape!
                        inset: 15,
                        group: $group
                    )
                    
                    DummyCard()
                        .highlight(
                            order: 2,
                            title: "Expenses at a Glance",
                            description: description,
                            maskShape: .rect(cornerRadius: 37.5),
                            /// Use inset to enlarge the masking shape!
                            inset: 15,
                            group: $group
                        )
                        .padding(.top, 5)
                }
                .padding(15)
            }
            .navigationTitle("Home")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        
                    } label: {
                        Image(systemName: "chart.pie.fill")
                    }
                    .highlight(
                        order: 0,
                        title: "Categorized Expenses",
                        description: description,
                        maskShape: .circle,
                        /// Use inset to enlarge the masking shape!
                        inset: 30,
                        group: $group
                    )
                }
                
                ToolbarSpacer(.flexible, placement: .bottomBar)
                
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        
                    } label: {
                        Image(systemName: "plus")
                    }
                    .highlight(
                        order: 3,
                        title: "Log Expenses",
                        description: description,
                        maskShape: .circle,
                        /// Use inset to enlarge the masking shape!
                        inset: 30,
                        group: $group
                    )
                }
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(0.4))
            showHighlightView = true
        }
        .highlightOverlay(isPresented: $showHighlightView, group: $group)
    }
    
    @ContentBuilder
    private func DummyCard() -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Total Expenses")
                .font(.callout)
                .foregroundStyle(.secondary)
            
            Text("$6,571.68")
                .font(.largeTitle.bold())
            
            Spacer()
            
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Income", systemImage: "arrow.down.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    
                    Text("$9,878")
                        .font(.title3)
                        .fontWeight(.semibold)
                }
                
                Spacer(minLength: 0)
                
                VStack(alignment: .trailing, spacing: 6) {
                    Label("Expense", systemImage: "arrow.up.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    
                    Text("$3,307")
                        .font(.title3)
                        .fontWeight(.semibold)
                }
            }
        }
        .padding(20)
        .frame(height: 190)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 30))
    }
}

#Preview {
    ContentView()
}
