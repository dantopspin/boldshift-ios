import SwiftUI
enum Motion {
    static let touchDown = Animation.spring(duration: 0.10, bounce: 0)
    static let release = Animation.spring(duration: 0.16, bounce: 0)
    static let snappy = Animation.spring(duration: 0.22, bounce: 0)
    static let smooth = Animation.spring(duration: 0.30, bounce: 0)
    static let camera = Animation.spring(duration: 0.60, bounce: 0)
    static let celebrate = Animation.spring(duration: 0.50, bounce: 0.15)
}
