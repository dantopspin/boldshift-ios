import SwiftUI

enum Palette {
    /// The same by day and by night.
    static func color(_ value: UInt32) -> Color { Color(uiColor: ui(value)) }
    /// One value for each appearance. The phone picks; views never ask which one is on.
    static func color(_ day: UInt32, night: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? ui(night) : ui(day) })
    }
    private static func ui(_ value: UInt32) -> UIColor {
        UIColor(red: CGFloat((value >> 16) & 255) / 255,
                green: CGFloat((value >> 8) & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: 1)
    }
    static let ink = color(0x14161C, night: 0xF3F6FA)
    static let inkSecondary = color(0x4E5A6B, night: 0xAEBCCE)
    static let ground = color(0xEEF4FC, night: 0x0F1B2A)
    static let card = color(0xFFFFFF, night: 0x1B2B3F)
    static let cardMuted = color(0xEEF2F8, night: 0x24364C)
    /// Fill of a secondary or disabled button. Dark enough to stand out on `ground` and on `card`
    /// (`Scripts/test_contrast.py`); `cardMuted` is only for quiet areas that aren't controls.
    static let control = color(0xDAE2EE, night: 0x2C405A)
    static let hairline = color(0xDCE3EE, night: 0x2E4259)
    static let disabledMark = color(0xA9B6C8, night: 0x6E839E)
    static let onAction = color(0xFFFFFF)
    static let gold = color(0xF5A623)
    static let onGold = color(0x2A1A00)
    static let goldText = color(0x8A5A00, night: 0xFFCB66)
    static let goldTint = color(0xFFF4DE, night: 0x3D3120)
    static let goldLine = color(0xF5D28F, night: 0x8A6A2A)
    static let sunrise = color(0xFFE9C7, night: 0x4A3A22)
    static let emberText = color(0xB93A20, night: 0xFF9C85)
    /// Destructive actions only (erase data): the fill, and words on a card.
    static let destructive = color(0xC8321E)
    static let destructiveText = color(0xC8321E, night: 0xFF9C85)
    /// Shadows, the veil behind a coach mark, and dark controls on a photo. Dark in both appearances.
    static let shade = color(0x14161C)
    /// Dark surfaces that never change: the toast and the Live Activity.
    static let panel = color(0x14161C, night: 0x2C405A)
    static let activityGround = color(0x14161C)
    /// At night a card's shadow can't be seen, so a thin edge lifts it off the page.
    static let cardEdge = color(0xFFFFFF, night: 0x2E4259)
    static let skyTop = color(0xE3EEFC, night: 0x0C1829)
    static let skyBottom = color(0xF5F9FE, night: 0x22384F)
    static let sun = color(0xFFE7B3, night: 0xE9EEF4)
    static let ridgeFar = color(0xE6EDF8, night: 0x1C3044)
    static let ridgeNear = color(0xD2DFF0, night: 0x2A445C)
    static let slope = color(0xC9D8EC, night: 0x1D3348)
    static let roadCurb = color(0xAEBFD8, night: 0x26384E)
    static let pipLight = color(0xFFE7A8)
    // Pip's drawing (`PipInk`)
    static let pipBody = color(0xFFCF3D)
    static let pipOutline = color(0x39435F)
    /// Lines beside Pip, such as the sleeping z's: they sit on the page, not on Pip.
    static let pipAir = color(0x39435F, night: 0xAEBCCE)
    static let pipInk = color(0x1B2440)
    static let pipOrange = color(0xFF8A2B)
    static let pipSweat = color(0xBFE3FF)
    static let pipCurtain = color(0xE8543F)
    static let pipCurtainFold = color(0xC93F2E)
    static let pipGlow = color(0xFFC453)
    // Trail scene (mockup 1)
    static let ridgeMid = color(0xDCE6F4, night: 0x223A50)
    static let roadMid = color(0xFAFCFF, night: 0x435873)
    static let roadFar = color(0xEDF2F9, night: 0x3E526C)
    static let trailPost = color(0xB89B72, night: 0x8C7658)
    static let stopSide = color(0xC9D4E3, night: 0x33475F)
    static let tentSide = color(0xE3C27A, night: 0x9A7A3A)
    static let tentLine = color(0xB87A10)
    static let ember = color(0xFB5436)
    static let platformSide = color(0xC27F0E)
    static let platformShadow = color(0x784600)
    // What is white by day in a scene
    static let road = color(0xFFFFFF, night: 0x4A607D)
    static let stone = color(0xFFFFFF, night: 0x5F7694)
    static let cloud = color(0xFFFFFF, night: 0x48607B)
    static let haze = color(0xFFFFFF, night: 0x2C4E58)
    static let snow = color(0xFFFFFF)
    static let pole = color(0x39435F, night: 0xDCE5F0)
    static let sunGlow = color(0xFFE7B3, night: 0xC6D8EE)
    /// The foot of the Home Screen widget; its top is `skyTop`.
    static let widgetSky = color(0xFFFFFF, night: 0x22384F)
    static let star = color(0xDCE8F7)
    static let pipWhite = color(0xFFFFFF)
    // Altitude (path idea 3)
    static let hillFar = color(0xE2ECEF, night: 0x1C3344)
    static let hillMid = color(0xD3E4DA, night: 0x21433F)
    static let hillNear = color(0xC2DBC5, night: 0x1D3E3A)
    static let hillSlope = color(0xB1D0B3, night: 0x193631)
    static let hillBush = color(0x9FC79F, night: 0x28524A)
    static let forestFar = color(0xDCE7EF, night: 0x1B3242)
    static let forestMid = color(0xC9DBD3, night: 0x1E3D3B)
    static let forestNear = color(0xB0CCBB, night: 0x1A3735)
    static let forestSlope = color(0x9CBFA6, night: 0x16302D)
    static let pine = color(0x5E8C6C, night: 0x2F5A49)
    static let pineLight = color(0x78A584, night: 0x3F7059)
    static let lake = color(0xB9D6EE, night: 0x2F4F70)
    static let snowFar = color(0xF1F4F9, night: 0x2A3B52)
    static let snowMid = color(0xE6ECF4, night: 0x33465F)
    static let snowNear = color(0xDDE4EE, night: 0x3B506B)
    static let snowSlope = color(0xD2DBE8, night: 0x2F4259)
    static let track = color(0xE6ECF4, night: 0x2C405A)
    static let journal = color(0xFFFBF2, night: 0x2B2A25)
    static let journalLine = color(0xF3E3C3, night: 0x4A4230)
    // Things in a step's small scene. Drawn with Pip's own outline, and a little dimmer at night.
    static let propCream = color(0xFFF8EC, night: 0xDDD3BF)
    static let propBlue = color(0x7FB8F5, night: 0x5E93CC)
    static let propWood = color(0xE8C08F, night: 0xB9925F)
    static let propWoodLight = color(0xF2D3AC, night: 0xCDAA7D)
    /// Words painted on `propWoodLight`, day and night.
    static let signInk = color(0x2B2113)
    static let propTrunk = color(0x8A6A45, night: 0x70573A)
    /// Stands, legs and rings: a line with nothing filled behind it, lighter at night so it still shows.
    static let propLine = color(0x39435F, night: 0x8FA0BD)
    static let propLeaf = color(0x8FC09A, night: 0x5C9070)
}
