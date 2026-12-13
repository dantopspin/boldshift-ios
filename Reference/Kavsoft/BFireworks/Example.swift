//
//  ContentView.swift
//  BFireworks
//
//  Created by Balaji Venkatesh on 27/10/26.
//

import SwiftUI

struct ContentView: View {
    @State private var showView: Bool = false
    var body: some View {
        Rectangle()
            .fill(.clear)
            .background {
                Image(.wallpaper)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            }
            .ignoresSafeArea()
            .overlay {
                GlassEffectContainer {
                    if showView {
                        ZStack {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Birthday · Found in Contacts")
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(.secondary)
                                
                                Text("Today, Mar 13")
                                    .font(.largeTitle.bold())
                            }
                            .padding(.horizontal, 20)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            
                            let colors: [Color] = [.green, .purple, .indigo, .red, .pink, .yellow, .cyan, .white]
                            
                            Fireworks(
                                colors: colors,
                                rocketDuration: 1.0,
                                burstDuration: 2.0
                            )
                        }
                        .frame(height: 100)
                        .clipShape(.rect(cornerRadius: 30))
                        .glassEffect(.regular, in: .rect(cornerRadius: 30))
                        .glassEffectTransition(.matchedGeometry)
                        .padding()
                    }
                }
            }
            .overlay(alignment: .bottom) {
                Button {
                    withAnimation(.easeIn(duration: 0.2)) {
                        showView.toggle()
                    }
                } label: {
                    Text("Show Birthday Card")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.glass)
                .padding(15)
            }
            .preferredColorScheme(.dark)
    }
}

#Preview {
    ContentView()
}
