//
//  ContentView.swift
//  TruncationEffect
//
//  Created by Balaji Venkatesh on 16/12/25.
//

import SwiftUI

let sampleText: String = "Lorem Ipsum is simply dummy text of the printing and typesetting industry. Lorem Ipsum has been the industry's standard dummy text ever since the 1500s, when an unknown printer took a galley of type and scrambled it to make a type specimen book. It has survived not only five centuries, but also the leap into electronic typesetting, remaining essentially unchanged. It was popularised in the 1960s with the release of Letraset sheets containing Lorem Ipsum passages, and more recently with desktop publishing software like Aldus PageMaker including versions of Lorem Ipsum."

struct ContentView: View {
    @State private var isEnabled: Bool = true
    var body: some View {
        NavigationStack {
            ScrollView(.vertical) {
                VStack(spacing: 15) {
                    ForEach(1...2, id: \.self) { _ in
                        CardView()
                    }
                }
                .padding()
            }
            .navigationTitle("Instagram")
            .scrollIndicators(.hidden)
        }
    }
}

struct CardView: View {
    @State private var trigger: Bool = true
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle()
                .fill(.gray.opacity(0.15))
                .frame(height: 250)
            
            HStack(spacing: 20) {
                Image(systemName: "suit.heart")
                Image(systemName: "message")
                Image(systemName: "arrow.2.squarepath")
                Image(systemName: "paperplane")
                
                Spacer()
                
                Image(systemName: "bookmark")
            }
            .font(.title3)
            .padding(.bottom, 10)
            
            Text(sampleText)
                .truncationEffect(
                    length: 2,
                    isEnabled: trigger,
                    animation: .interpolatingSpring(duration: 0.55, bounce: 0, initialVelocity: 0)
                )
                .font(.callout)
                .onTapGesture {
                    trigger.toggle()
                }
            
            Text("15 mins ago")
                .font(.caption2)
                .foregroundStyle(.gray)
                .padding(.top, 5)
        }
    }
}


#Preview {
    ContentView()
}
