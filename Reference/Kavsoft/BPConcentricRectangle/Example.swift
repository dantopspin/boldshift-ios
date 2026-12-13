//
//  ContentView.swift
//  BPConcentricRectangle
//
//  Created by Balaji Venkatesh on 17/03/26.
//

import SwiftUI

struct ContentView: View {
    @Environment(\.self) private var env
    @State private var isUniform: Bool = false
    @State private var offset: CGSize = .zero
    var body: some View {
        ZStack {
            Rectangle()
                .fill(.black)
                .overlay {
                    Toggle("is Uniform", isOn: $isUniform)
                        .frame(width: 250)
                        .padding(10)
                        .padding(.horizontal, 5)
                        .background(.white.opacity(0.1), in: .capsule)
                        .environment(\.colorScheme, .dark)
                }
                .concentricClipShape(isUniform)
                .offset(y: offset.height)
                .gesture(
                    DragGesture()
                        .onChanged({ value in
                            offset = value.translation
                        })
                        .onEnded({ _ in
                            withAnimation(.bouncy) {
                                offset = .zero
                            }
                        })
                )
                .frame(height: 250)
        }
        .padding(.horizontal, 10)
        .ignoresSafeArea()
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }
}

#Preview {
    ContentView()
}
