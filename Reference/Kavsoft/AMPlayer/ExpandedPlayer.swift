//
//  ExpandedPlayer.swift
//  AMPlayer
//
//  Created by Balaji Venkatesh on 09/09/26.
//

import SwiftUI

struct ExpandedPlayer: View {
    var size: CGSize
    var safeArea: EdgeInsets
    var namespace: Namespace.ID
    /// Customize it according to your own needs!
    @Binding var config: PlayerContainerConfig
    var dismissAction: () -> () = { }
    /// View Properties
    @State private var fadeIn: Bool = false
    var body: some View {
        VStack(spacing: 15) {
            Capsule()
                .fill(.white.secondary)
                .frame(width: 50, height: 4)
                /// Optional: Faster Fade Out
                .animation(config.animation.speed(2)) {
                    $0.opacity(config.expandPlayer ? 1 : 0)
                }
                /// Optional: Delayed Fade In
                .opacity(fadeIn ? 1 : 0)
            
            Spacer(minLength: 0)
            
            /// Artwork
            let artworkSize: CGFloat = min(size.width - 120, 350)
            /// Customizing the effect just like apple music without introducing any custom properties
            RoundedRectangle(cornerRadius: 5)
                .overlay {
                    Image(.artwork)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                }
                .clipShape(.rect(cornerRadius: 10))
                .matchedGeometryEffect(id: "Artwork", in: namespace)
                .frame(width: artworkSize, height: artworkSize)
                .onTapGesture {
                    dismissAction()
                }
            
            Spacer(minLength: 0)
            
            /// Dummy Controls
            DummyControls()
                .frame(maxWidth: 450)
                /// Optional: Faster Fade Out
                .animation(config.animation.speed(2)) {
                    $0.opacity(config.expandPlayer ? 1 : 0)
                }
                /// Optional: Delayed Fade In
                .opacity(fadeIn ? 1 : 0)
        }
        .padding(.top, safeArea.top)
        .padding(.bottom, safeArea.bottom + 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            LinearGradient(colors: [.G_1, .G_2], startPoint: .top, endPoint: .bottom)
        }
        .onAppear {
            withAnimation(config.animation.delay(0.1)) {
                fadeIn = true
            }
        }
    }
    
    @ContentBuilder
    private func DummyControls() -> some View {
        /// Everything is a placeholder UI!
        VStack(spacing: 12) {
            HStack(spacing: 15) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Resident Evil 2")
                        .font(.title.bold())
                        .foregroundStyle(.white)
                    
                    Text("Capcom, Co., LTD.")
                        .fontWeight(.medium)
                        .foregroundStyle(.white.secondary)
                }
                
                Spacer(minLength: 0)
                
                Button {
                    
                } label: {
                    Image(systemName: "star.circle.fill")
                        .font(.title)
                }
                .foregroundStyle(.white, .white.tertiary)

                Button {
                    
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.title)
                }
                .foregroundStyle(.white, .white.tertiary)
            }
            
            VStack(spacing: 2) {
                Slider(value: .constant(0.5))
                    .sliderThumbVisibility(.hidden)
                    .tint(.white)
                
                HStack {
                    Text("0:00")
                    Spacer(minLength: 0)
                    Text("4:31")
                }
                .foregroundStyle(.white)
                .font(.caption)
            }
            .padding(.top, 10)
            
            HStack {
                Button {
                    
                } label: {
                    Image(systemName: "backward.fill")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .contentShape(.rect)
                }
                
                Button {
                    
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 50))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .contentShape(.rect)
                }
                
                Button {
                    
                } label: {
                    Image(systemName: "forward.fill")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .contentShape(.rect)
                }
            }
            .foregroundStyle(.white)
            .font(.largeTitle)
            .frame(maxHeight: 100)
            
            VStack(spacing: 2) {
                HStack(spacing: 10) {
                    Image(systemName: "speaker.fill")
                        .foregroundStyle(.white.secondary)
                    
                    Slider(value: .constant(1))
                        .sliderThumbVisibility(.hidden)
                        .tint(.white)
                    
                    Image(systemName: "speaker.wave.3.fill")
                        .foregroundStyle(.white.secondary)
                }
                
                HStack {
                    Image(systemName: "quote.bubble")
                        .frame(maxWidth: .infinity)
                    
                    Image(systemName: "airpods.gen4")
                        .frame(maxWidth: .infinity)
                    
                    Image(systemName: "list.dash")
                        .frame(maxWidth: .infinity)
                }
                .font(.title3)
                .foregroundStyle(.white)
                .padding(.top, 10)
            }
            .padding(.vertical, 10)
        }
        .padding(.horizontal, 30)
        .compositingGroup()
    }
}

#Preview {
    ContentView()
}
