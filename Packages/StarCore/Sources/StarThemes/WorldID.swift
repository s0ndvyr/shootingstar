public enum WorldID: String, Codable, CaseIterable, Sendable, Identifiable {
    case frutigerAero, bliss, y2kCyber, spatialGlass, dreamcore, aurora, deepSpace, kawaii, abyss
    case solarpunk, aquatica, goldenAutumn, frostbite, wildwood
    case aeroGlass, retroTech, analogDreams, macintosh
    case celestia, enchanted, cottagecore, surrealism, rococo, liminal
    /// The three appearance styles: plain dress for the same app, offered first. The 24 worlds live beside them.
    case studio, vivid, pulse
    public var id: String { rawValue }
    public static let styles: [WorldID] = [.studio, .vivid, .pulse]
    public static let worlds: [WorldID] = allCases.filter { !$0.isStyle }
    public var isStyle: Bool { self == .studio || self == .vivid || self == .pulse }
}
