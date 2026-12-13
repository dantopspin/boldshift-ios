//
//  FlipTransition.swift
//  FWTransition
//
//  Created by Balaji Venkatesh on 28/08/26.
//

import SwiftUI

/// Config
struct FlipTransitionConfig {
    var sourceCornerRadius: CGFloat = 20
    var destinationCornerRadius: CGFloat = 35
    var contextMenuTitle: String = "Edit"
    var contextMenuSymbol: String? = "pencil"
    var sourceExtendedBackgroundColor: Color = Color(UIColor.systemGray6)
}

struct FlipTransition<Content: View, Destination: View, ContextActions: View>: View {
    var config: FlipTransitionConfig = .init()
    @ContentBuilder var content: Content
    @ContentBuilder var destination: (_ dismiss: @escaping () -> ()) -> Destination
    @ContentBuilder var contextActions: ContextActions
    /// View Properties
    @State private var sourceImage: UIImage?
    @State private var sourceRect: CGRect = .zero
    @State private var showDestination: Bool = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    var body: some View {
        content
            .contentShape(.contextMenuPreview, .rect(cornerRadius: config.sourceCornerRadius))
            .opacity(showDestination ? 0 : 1)
            .onGeometryChange(for: CGRect.self, of: {
                $0.frame(in: .global)
            }, action: { newValue in
                sourceRect = newValue
            })
            .contextMenu {
                /// Transition Open Button
                Button(action: expandDestination) {
                    Group {
                        if let symbol = config.contextMenuSymbol {
                            Image(systemName: symbol)
                        }
                        
                        Text(config.contextMenuTitle)
                    }
                }
                
                /// Additional Actions
                contextActions
            }
            /// Optional Start:
//            preview: {
//                content
//                    .frame(width: sourceRect.width, height: sourceRect.height)
//            }
            /// Optional End:
            .fullScreenCover(isPresented: $showDestination) {
                FlipDestinationView(
                    config: config,
                    sourceRect: $sourceRect,
                    sourceImage: $sourceImage,
                    destination: destination
                )
                /// if targetting iOS 27+ use this fail-case modifier as well!
                /// Incase transaction fails to not animate the full-screen-cover!
                .navigationTransition(.crossFade)
            }
    }
    
    private func expandDestination() {
        /// Creating Source Content Image using Image Renderer for transition animation.
        let renderer = ImageRenderer(content:
            content
             /// Making sure that the color scheme matches!
            .environment(\.colorScheme, colorScheme)
        )
        renderer.proposedSize = .init(sourceRect.size)
        renderer.scale = displayScale
        sourceImage = renderer.uiImage
        
        /// NOTE: Remove Dispatch Queue if you're  using Context Menu With Optional Preview!
        /// Increase delay if you want to start transition after the menu settles down!
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                showDestination = true
            }
        }
    }
}

fileprivate struct FlipDestinationView<Destination: View>: View {
    var config: FlipTransitionConfig
    @Binding var sourceRect: CGRect
    @Binding var sourceImage: UIImage?
    @ContentBuilder var destination: (_ dismiss: @escaping () -> ()) -> Destination
    /// View Properties
    @State private var animate: Bool = false
    @State private var rotation: CGFloat = 0
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        GeometryReader {
            let size = $0.size
            let maxWidth = min(size.width * 0.88, 500)
            let maxHeight = min(size.height * 0.5, 500)
            
            let transformWidth = animate ? maxWidth : sourceRect.width
            let transformHeight = animate ? maxHeight : sourceRect.height
            
            let transformX = animate ? 0 : sourceRect.minX
            let transformY = animate ? 0 : sourceRect.minY
            
            let transformAlignment: Alignment = animate ? .center : .topLeading
            
            ZStack {
                Rectangle()
                    .fill(.clear)
                    /// Source
                    .overlay {
                        if let sourceImage {
                            Image(uiImage: sourceImage)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(
                                    maxWidth: .infinity, maxHeight: .infinity,
                                    /// Currently while filling, the source content stays at top, but you can change to center, if you wish so!
                                    alignment: .top
                                )
                                /// When destination is larger than source, this property can be used to fill!
                                .background(config.sourceExtendedBackgroundColor)
                                .clipShape(.rect(cornerRadius: config.sourceCornerRadius))
                                .compositingGroup()
                                .modifier(FlipEffectModifier(
                                    isFlipped: false,
                                    progress: animate ? 1 : 0,
                                ))
                        }
                    }
                    /// Destination
                    .overlay {
                        /// Scaling
                        /// Use Max for Aspect Fill, this is for fit!
                        let scale = min(transformWidth / maxWidth, transformHeight / maxHeight)
                        
                        destination(dismissTransition)
                            .frame(width: maxWidth, height: maxHeight)
                            .scaleEffect(scale)
                            .frame(width: transformWidth, height: transformHeight)
                            /// Flipping Content, as it's rotated!
                            .scaleEffect(x: -1)
                            .background {
                                /// NOTE: Change it to non-liquid glass background, if you wish so or liquid glass is not giving some janky animations while rotation!
                                Rectangle()
                                    .fill(.clear)
                                    .glassEffect(.regular, in: .rect(cornerRadius: config.destinationCornerRadius))
                            }
                            .clipShape(.rect(cornerRadius: config.destinationCornerRadius))
                            .compositingGroup()
                            .modifier(FlipEffectModifier(
                                isFlipped: true,
                                progress: animate ? 1 : 0,
                            ))
                    }
            }
            .frame(width: transformWidth, height: transformHeight)
            .compositingGroup()
            .rotation3DEffect(
                .init(degrees: rotation),
                axis: (x: 0, y: 1, z: 0),
                anchor: .center,
                perspective: 0.5
            )
            .offset(x: transformX, y: transformY)
            .frame(
                maxWidth: .infinity, maxHeight: .infinity,
                alignment: transformAlignment
            )
            .ignoresSafeArea()
        }
        .presentationBackground {
            Rectangle()
                .fill(.black.opacity(animate ? 0.35 : 0))
                .onTapGesture(perform: dismissTransition)
        }
        .onAppear(perform: animateTransition)
    }
    
    func animateTransition() {
        guard !animate else { return }
        withAnimation(animation) {
            animate = true
            rotation = 180
        }
    }
    
    func dismissTransition() {
        guard animate else { return }
        withAnimation(animation, completionCriteria: .logicallyComplete) {
            animate = false
            rotation = 360
        } completion: {
            sourceImage = nil
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                dismiss()
            }
        }
    }
    
    /// Animation
    /// Customize it according to your own needs!
    var animation: Animation {
        //.smooth(duration: 0.5, extraBounce: 0.1)
        .interpolatingSpring(duration: 0.45, bounce: 0.1, initialVelocity: 0)
    }
}

/// Flip Modifier which will removes/adds view based on progress view!
@Animatable
fileprivate struct FlipEffectModifier: ViewModifier {
    @AnimatableIgnored var isFlipped: Bool
    var progress: CGFloat
    func body(content: Content) -> some View {
        content
            .opacity(isFlipped ? (progress > 0.5 ? 1 : 0) : (progress > 0.5 ? 0 : 1))
    }
}

#Preview {
    ContentView()
}
