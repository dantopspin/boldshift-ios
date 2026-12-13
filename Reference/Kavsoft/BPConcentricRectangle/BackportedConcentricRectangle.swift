//
//  BackportedConcentricRectangle.swift
//  BPConcentricRectangle
//
//  Created by Balaji Venkatesh on 17/03/26.
//

import SwiftUI

extension View {
    @ViewBuilder
    func concentricClipShape(_ isUniform: Bool) -> some View {
        self
            .modifier(ConcentricClipShape(isUniform: isUniform))
    }
}

fileprivate struct ConcentricClipShape: ViewModifier {
    var isUniform: Bool
    @State private var globalRect: CGRect = .zero
    @Environment(\.self) private var env
    func body(content: Content) -> some View {
        let clipShape = BackportedConcentricRectangle(
            env: env,
            globalRect: globalRect,
            isUniform: isUniform
        )
        
        content
            .clipShape(clipShape)
            /// Optional
            .contentShape(clipShape)
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .global)
            } action: { newValue in
                globalRect = newValue
            }
    }
}

struct BackportedConcentricRectangle: Shape, @unchecked Sendable {
    let env: EnvironmentValues
    var globalRect: CGRect
    var isUniform: Bool
    init(env: EnvironmentValues, globalRect: CGRect, isUniform: Bool = false) {
        self.env = env
        self.globalRect = globalRect
        self.isUniform = isUniform
        
        /// Extracting Device Size
        if let screen = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen {
            deviceSize = screen.bounds.size
        } else {
            deviceSize = .zero
        }
    }
    
    private let deviceSize: CGSize
    
    nonisolated func path(in rect: CGRect) -> Path {
        return Path { path in
            let cornerRadius = extractDeviceCornerRadius(env) ?? 0
            let leading = globalRect.minX
            let trailing = deviceSize.width - globalRect.maxX
            let top = globalRect.minY
            let bottom = deviceSize.height - globalRect.maxY
            
            /// Using the max value on that direction
            let tl = max(cornerRadius - max(top, leading), 0)
            let bl = max(cornerRadius - max(bottom, leading), 0)
            let bt = max(cornerRadius - max(bottom, trailing), 0)
            let tt = max(cornerRadius - max(top, trailing), 0)
            
            let maxValue = max(tl, max(bl, max(bt, tt)))
            
            path.addRoundedRect(in: rect, cornerRadii: .init(
                topLeading: isUniform ? maxValue : tl,
                bottomLeading: isUniform ? maxValue : bl,
                bottomTrailing: isUniform ? maxValue : bt,
                topTrailing: isUniform ? maxValue : tt
            ))
        }
    }
}

/// Extracting Device Corner Radius
extension View {
    nonisolated
    func extractDeviceCornerRadius(_ env: EnvironmentValues) -> CGFloat? {
        let envText = String(describing: env)
        
        let pattern = /EnvironmentPropertyKey<DisplayCornerRadiusKey> = Optional\(([\d.]+)\)/
        guard let firstMatch = envText.firstMatch(of: pattern),
              let value = Float(firstMatch.1) else {
            return nil
        }
        
        return CGFloat(value)
    }
}
