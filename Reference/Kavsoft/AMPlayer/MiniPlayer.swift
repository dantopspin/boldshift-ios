//
//  MiniPlayer.swift
//  AMPlayer
//
//  Created by Balaji Venkatesh on 09/09/26.
//

import SwiftUI

struct MiniPlayer: View {
    var namespace: Namespace.ID
    var body: some View {
        /// Dummy Mini Player
        HStack(spacing: 10) {
            /// Customizing the effect just like apple music without introducing any custom properties
            RoundedRectangle(cornerRadius: 5)
                .overlay {
                    Image(.artwork)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                }
                .clipShape(.rect(cornerRadius: 5))
                .matchedGeometryEffect(id: "Artwork", in: namespace)
                .frame(width: 30, height: 30)
            
            VStack(alignment: .leading, spacing: 2) {
                Text("Resident Evil 2")
                    .font(.callout)
                
                Text("Capcom, Co., Ltd.")
                    .font(.caption)
            }
            
            Spacer(minLength: 0)
            
            Button {
                
            } label: {
                Image(systemName: "play.fill")
                    .font(.title3)
                    .padding(.horizontal, 5)
            }
        }
        .foregroundStyle(Color.primary)
        .padding(.leading, 20)
        .padding(.trailing, 15)
    }
}

#Preview {
    ContentView()
}
