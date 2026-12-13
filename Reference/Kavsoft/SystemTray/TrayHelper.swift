//
//  TrayHelper.swift
//  SystemTray
//
//  Created by Balaji Venkatesh on 05/03/25.
//

import SwiftUI

struct TrayConfig {
    var maxDetent: PresentationDetent
    var cornerRadius: CGFloat = 30
    var isInteractiveDismissDisabled: Bool = false
    /// Add Other Properties as per your needs
    var horizontalPadding: CGFloat = 15
    var bottomPadding: CGFloat = {
        if #available(iOS 26, *) {
            return 20
        }
        return 15
    }()
}

extension View {
    @ViewBuilder
    func systemTrayView<Content: View>(
        _ show: Binding<Bool>,
        config: TrayConfig = .init(maxDetent: .fraction(0.99)),
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        self
            .sheet(isPresented: show) {
                Group {
                    if #available(iOS 26, *) {
                        content()
                            .background(.background)
                            .clipShape(ConcentricRectangle(corners: .concentric(minimum: .fixed(config.cornerRadius)), isUniform: true))
                    } else {
                        content()
                            .background(.background)
                            .clipShape(.rect(cornerRadius: config.cornerRadius))
                            .presentationCornerRadius(0)
                    }
                }
                .padding(.horizontal, config.horizontalPadding)
                .padding(.bottom, config.bottomPadding)
                .frame(maxHeight: .infinity, alignment: .bottom)
                /// Presentation Configurations
                .presentationDetents([config.maxDetent])
                .presentationBackground(.clear)
                .presentationDragIndicator(.hidden)
                .interactiveDismissDisabled(config.isInteractiveDismissDisabled)
                .background(RemoveSheetShadow())
                .ignoresSafeArea(.all, edges: isiOS26 ? .bottom : [])
            }
    }
}

fileprivate struct RemoveSheetShadow: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        
        DispatchQueue.main.async {
            /// Removes Sheet Background for iOS 26+ devices
            if #available(iOS 26, *), let superView = view.parentViewController?.sheetPresentationController {
                for view in superView.containerView?.subviews ?? [] {
                    view.backgroundColor = .clear
                }
            }
            
            if let shadowView = view.dropShadowView {
                shadowView.layer.shadowColor = UIColor.clear.cgColor
            }
        }
        
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {
        
    }
}

extension UIView {
    var dropShadowView: UIView? {
        if let superview, String(describing: type(of: superview)) == "UIDropShadowView" {
            return superview
        }
        
        return superview?.dropShadowView
    }
}

extension UIView {
    /// Extracts Parent UIViewController from the given UIView
    var parentViewController: UIViewController? {
        sequence(first: self) { $0.next }
            .compactMap{ $0 as? UIViewController }
            .first
    }
}

extension View {
    var isiOS26: Bool {
        if #available(iOS 26, *) {
            return true
        }
        return false
    }
}
