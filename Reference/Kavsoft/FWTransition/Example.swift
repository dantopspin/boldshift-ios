//
//  ContentView.swift
//  FWTransition
//
//  Created by Balaji Venkatesh on 28/08/26.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                Grid {
                    GridRow {
                        FlipTransition {
                            DummyLabel(
                                title: "Distance",
                                subtitle: "Today",
                                highlight: "0.54KM",
                                highlightColor: .cyan
                            )
                        } destination: { dismiss in
                            DummyDestination(
                                symbol: "figure.walk",
                                title: "Distance"
                            )
                        } contextActions: {
                            Button("Share", systemImage: "square.and.arrow.up") {
                                
                            }
                        }
                        
                        FlipTransition {
                            DummyLabel(
                                title: "Step Count",
                                subtitle: "Today",
                                highlight: "707",
                                highlightColor: .indigo
                            )
                        } destination: { dismiss in
                            DummyDestination(
                                symbol: "plus.forwardslash.minus",
                                title: "Step Count"
                            )
                        } contextActions: {
                            Button("Share", systemImage: "square.and.arrow.up") {
                                
                            }
                        }
                    }
                    
                    FlipTransition {
                        DummyLabel(
                            title: "Sessions",
                            subtitle: "Indoor Walk",
                            highlight: "2.28KM",
                            highlightColor: .green
                        )
                    } destination: { dismiss in
                        DummyDestination(
                            symbol: "list.bullet",
                            title: "Sessions"
                        )
                    } contextActions: {
                        Button("Share", systemImage: "square.and.arrow.up") {
                            
                        }
                    }
                }
                .padding(15)
            }
            .navigationTitle("Summary")
            .toolbarTitleDisplayMode(.inlineLarge)
        }
    }
}

/// Dummy Label View
struct DummyLabel: View {
    var title: String
    var subtitle: String
    var highlight: String
    var highlightColor: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.title3)
                    .fontWeight(.semibold)
                
                Spacer(minLength: 0)
                
                Image(systemName: "chevron.right.circle.fill")
                    .font(.callout)
                    .foregroundStyle(.gray.secondary)
            }
            
            Text(subtitle)
                .font(.callout)
            
            Text(highlight)
                .font(.title)
                .fontWeight(.medium)
                .foregroundStyle(highlightColor)
            
            /// Place Holder!
            HStack {
                Text("12 AM")
                Spacer(minLength: 0)
                Text("6 AM")
                Spacer(minLength: 0)
                Text("12 PM")
                Spacer(minLength: 0)
                Text("6 PM")
            }
            .font(.caption2)
            .foregroundStyle(.gray)
            .padding(.top, 40)
        }
        .padding(15)
        .background {
            RoundedRectangle(cornerRadius: 20)
                .fill(Color(UIColor.systemGray6))
        }
    }
}

/// Dummy Destination View
struct DummyDestination: View {
    var symbol: String
    var title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.title3)
                
                Text(title)
                    .font(.title3)
                    .fontWeight(.semibold)
            }
            
            ContentUnavailableView(
                "Not enough metric available to display.",
                systemImage: "exclamationmark.triangle"
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(20)
    }
}

#Preview {
    ContentView()
}
