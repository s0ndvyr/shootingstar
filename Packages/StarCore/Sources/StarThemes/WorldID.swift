public enum WorldID: String, Codable, CaseIterable, Sendable, Identifiable {
    case frutigerAero, bliss, y2kCyber, spatialGlass, dreamcore, aurora, deepSpace, kawaii, abyss
    case solarpunk, aquatica, goldenAutumn, frostbite, wildwood
    case aeroGlass, retroTech, analogDreams, macintosh
    case celestia, enchanted, cottagecore, surrealism, rococo, liminal
    public var id: String { rawValue }
}
