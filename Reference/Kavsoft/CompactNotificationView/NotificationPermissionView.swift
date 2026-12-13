//
//  NotificationPermissionView.swift
//  CompactNotificationView
//
//  Created by Balaji Venkatesh on 07/10/26.
//

import SwiftUI

/// Config
struct NotificationPermissionConfig {
    var title: String = "Enable Push Notifications"
    var description: String = "Lorem Ipsum is simply dummy text of the\nprinting and typesetting industry."
    var tint: Color = .blue
    var primaryButtonTitle: String = "Enable Notifications"
    var secondaryButtonTitle: String = "May Be Later"
    var showsSecondaryButton: Bool = true
    
    /// Notification Stack
    var topNotification: Notification = .init()
    var centerNotification: Notification = .init()
    var bottomNotification: Notification = .init()
    
    struct Notification {
        var assetName: String = "Pic"
        var title: String = "This is a Notification"
        var caption: String = "This is a description for the notification"
    }
}

struct NotificationPermissionView: View {
    var config: NotificationPermissionConfig = .init()
    var primaryAction: () -> ()
    var secondaryAction: () -> ()
    /// View Properties
    @State private var containerCornerRadius: CGFloat = 15
    @Environment(\.horizontalSizeClass) private var hClass
    @Environment(\.verticalSizeClass) private var vClass
    var body: some View {
        VStack(spacing: 10) {
            /// Animated View Using Keyframe Animator
            KeyframeAnimator(initialValue: CGFloat.zero, repeating: true) { progress in
                /// Dismiss Progress
                let dismissProgress = progress > 3.2 ? (progress - 3.2) / 0.8 : 0
                
                VStack(spacing: 15) {
                    NotificationStack(progress)
                        .compositingGroup()
                        .visualEffect { content, proxy in
                            return content
                                .blur(radius: 20 * dismissProgress)
                                .opacity(1 - dismissProgress)
                                .offset(y: -proxy.size.height * dismissProgress)
                        }
                    
                    IconView(progress, dismissProgress)
                }
            } keyframes: { _ in
                /// 0-3 Notification Keyframes, 3-4 Resetting Keyframe!
                MoveKeyframe(0)
                LinearKeyframe(0, duration: 0.5)
                SpringKeyframe(1, duration: 1, spring: .bouncy(duration: 0.9, extraBounce: 0.1))
                SpringKeyframe(2, duration: 1, spring: .bouncy(duration: 0.9, extraBounce: 0.1))
                SpringKeyframe(3, duration: 1, spring: .bouncy(duration: 0.9, extraBounce: 0.1))
                /// Delay Before Resetting
                LinearKeyframe(3, duration: 1)
                SpringKeyframe(4, duration: 1, spring: .bouncy(duration: 0.9, extraBounce: 0))
            }
            /// Reading Concentric Container Value!
            .onGeometryChange(for: CGFloat.self) {
                let radii = $0.concentricCornerRadii
                let topLeft = radii?.topLeading ?? 0
                let topRight = radii?.topTrailing ?? 0
                
                return max(max(topLeft, topRight), 15)
            } action: { newValue in
                containerCornerRadius = newValue
            }
            
            Contents()
        }
        .padding([.horizontal, .top], 15)
        .padding(.bottom, 20)
        .ignoresSafeArea(.all, edges: .bottom)
        .presentationDetents([.height(450)])
        .presentationSizing(.page.fitted(horizontal: true, vertical: false))
        .presentationCompactAdaptation(.sheet)
        .interactiveDismissDisabled()
        .disableVerticalToolBar(status: vClass == .regular && hClass == .compact)
    }
    
    /// Notifications Stack
    @ContentBuilder
    private func NotificationStack(_ progress: CGFloat) -> some View {
        ZStack {
            ForEach(0..<3, id: \.self) { index in
                let notification = index == 0 ? config.bottomNotification : index == 1 ? config.centerNotification : config.topNotification
                /// Animation Values
                let indexProgress = progress - CGFloat(index)
                let progress = max(min(indexProgress, 1), 0)
                
                let offset = 10 * max(indexProgress - 1, 0)
                let scale = 1 - max(indexProgress - 1, 0) * 0.05
                
                NotificationView(notification)
                    .compositingGroup()
                    .opacity(progress)
                    .scaleEffect(0.7 + (progress * 0.3))
                    .scaleEffect(scale, anchor: .bottom)
                    .blur(radius: 10 * (1 - progress))
                    .offset(y: -100 * (1 - progress))
                    .offset(y: offset)
            }
        }
    }
    
    /// Notification View
    @ContentBuilder
    private func NotificationView(_ value: NotificationPermissionConfig.Notification) -> some View {
        HStack(spacing: 8) {
            Image(value.assetName)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .frame(width: 50, height: 50)
                .clipShape(ConcentricRectangle(corners: .concentric, isUniform: true))
            
            VStack(alignment: .leading, spacing: 4) {
                Text(value.title)
                    .font(.callout)
                
                Text(value.caption)
                    .font(.caption)
                    .foregroundStyle(.gray)
            }
            .lineLimit(1)
            
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 5)
        .frame(height: 60)
        .glassEffect(.regular, in: ConcentricRectangle())
        .containerShape(.rect(cornerRadius: containerCornerRadius))
    }
    
    /// Bell Symbol View
    @ContentBuilder
    private func IconView(_ progress: CGFloat, _ dismissProgress: CGFloat) -> some View {
        GeometryReader {
            let size = $0.size
            let symbolSize = size.height / 2
            
            /// Animation Values
            let offsetProgress = 1 - (min(progress / 3, 1) - dismissProgress)
            let opacity = min(progress, 1) - dismissProgress
            let count = max(min(Int(progress.rounded()), 3), 1)
            
            ZStack {
                Image(systemName: "bell")
                    .font(.system(size: symbolSize))
                    .foregroundStyle(.gray)
                    .opacity(1 - opacity)
                
                Image(systemName: "bell.badge")
                    .font(.system(size: symbolSize))
                    .foregroundStyle(.red, .gray)
                    .overlay(alignment: .topTrailing) {
                        let fontSize = symbolSize * 0.2
                        
                        Text("\(count)")
                            .font(.system(size: fontSize, weight: .bold))
                            .fontDesign(.rounded)
                            .frame(width: fontSize)
                            .fixedSize()
                            .foregroundStyle(.white)
                            .contentTransition(.numericText())
                            .animation(.linear, value: count)
                            .offset(x: -fontSize * 1.1, y: fontSize * 0.98)
                    }
                    .compositingGroup()
                    .opacity(opacity)
            }
            .compositingGroup()
            .geometryGroup()
            .offset(y: -30 * offsetProgress)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
    
    /// Text And Action Content
    @ContentBuilder
    private func Contents() -> some View {
        VStack(spacing: 10) {
            Text(config.title)
                .font(.title3.bold())
                .lineLimit(1)
            
            Text(config.description)
                .multilineTextAlignment(.center)
                .font(.callout)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 15)
            
            Button(action: primaryAction) {
                Text(config.primaryButtonTitle)
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
            }
            .buttonStyle(.glassProminent)
            .padding(.top, 15)
            .padding(.horizontal, 15)
            
            if config.showsSecondaryButton {
                Button(config.secondaryButtonTitle, action: secondaryAction)
            }
        }
        .tint(config.tint)
    }
}

/// Additional Modifier for iPhone Duo!
extension View {
    @ContentBuilder
    func disableVerticalToolBar(status: Bool) -> some View {
        if #available(iOS 27.1, *) {
            self
                .toolbarVerticalBehavior(status ? .disabled : .automatic)
        } else {
            self
        }
    }
}

#Preview {
    ContentView()
}
