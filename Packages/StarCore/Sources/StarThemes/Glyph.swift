/// Meaning, not appearance: each world decides what an icon looks like.
public enum Glyph: String, Codable, CaseIterable, Sendable {
    case home, library, studio, record, worlds
    case play, pause, next, previous, shuffle, repeatAll, repeatOne, queue, loop, speed, pitch, timer, airplay
    case favorite, favoriteFilled, search, sort, filter, more, add, close, back, check, edit, trash, share, undo, info
    case song, album, artist, folder, playlist, project, collection, smart, history, stats, settings, storage, duplicate, importFile
    case eq, effects, stems, trim, export, notes, versions, compare, visualizer, sound, preset, mic, stop, mute, solo, lock

    public var symbol: String {
        switch self {
        case .home: "music.note.house"
        case .library: "square.stack"
        case .studio: "slider.horizontal.3"
        case .record: "mic"
        case .worlds: "sparkles"
        case .play: "play.fill"
        case .pause: "pause.fill"
        case .next: "forward.fill"
        case .previous: "backward.fill"
        case .shuffle: "shuffle"
        case .repeatAll: "repeat"
        case .repeatOne: "repeat.1"
        case .queue: "list.bullet"
        case .loop: "point.forward.to.point.capsulepath"
        case .speed: "gauge.with.needle"
        case .pitch: "tuningfork"
        case .timer: "moon.zzz"
        case .airplay: "airplayaudio"
        case .favorite: "heart"
        case .favoriteFilled: "heart.fill"
        case .search: "magnifyingglass"
        case .sort: "arrow.up.arrow.down"
        case .filter: "line.3.horizontal.decrease"
        case .more: "ellipsis"
        case .add: "plus"
        case .close: "xmark"
        case .back: "chevron.left"
        case .check: "checkmark"
        case .edit: "pencil"
        case .trash: "trash"
        case .share: "square.and.arrow.up"
        case .undo: "arrow.uturn.backward"
        case .info: "info.circle"
        case .song: "music.note"
        case .album: "opticaldisc"
        case .artist: "person"
        case .folder: "folder"
        case .playlist: "music.note.list"
        case .project: "shippingbox"
        case .collection: "rectangle.stack"
        case .smart: "wand.and.stars"
        case .history: "clock"
        case .stats: "chart.bar"
        case .settings: "gearshape"
        case .storage: "internaldrive"
        case .duplicate: "doc.on.doc"
        case .importFile: "square.and.arrow.down"
        case .eq: "slider.vertical.3"
        case .effects: "dial.medium"
        case .stems: "square.split.2x2"
        case .trim: "scissors"
        case .export: "arrow.up.doc"
        case .notes: "note.text"
        case .versions: "square.on.square"
        case .compare: "rectangle.split.2x1"
        case .visualizer: "waveform"
        case .sound: "hifispeaker"
        case .preset: "bookmark"
        case .mic: "mic.fill"
        case .stop: "stop.fill"
        case .mute: "speaker.slash.fill"
        case .solo: "headphones"
        case .lock: "lock"
        }
    }

    /// One-bit drawings for the classic desktop, on a 13 × 13 grid.
    public var pixels: [String]? {
        switch self {
        case .home: ["      #      ", "     # # ##  ", "    #   ###  ", "   #     ##  ", "  #       #  ", " #         # ", "###       ###", "  #  ###  #  ", "  #  # #  #  ", "  #  # #  #  ", "  #  # #  #  ", "  #  # #  #  ", "  #########  "]
        case .library, .album, .collection: ["#############", "#     #     #", "# ### # ### #", "# # # # # # #", "# # # # # # #", "# # # # # # #", "# # # # # # #", "# ### # ### #", "#     #     #", "#  #  #  #  #", "#     #     #", "#############", " #         # "]
        case .studio, .eq, .effects: ["  #   #   #  ", "  #   #   #  ", " ###  #   #  ", " # #  #   #  ", " ###  #   #  ", "  #   #  ### ", "  #   #  # # ", "  #  ### ### ", "  #  # #  #  ", "  #  ###  #  ", "  #   #   #  ", "  #   #   #  ", "  #   #   #  "]
        case .record, .mic: ["    #####    ", "    #   #    ", "    # # #    ", "    #   #    ", "    # # #    ", "  # #   # #  ", "  # # # # #  ", "  # #   # #  ", "  # ##### #  ", "   #     #   ", "    #####    ", "      #      ", "   #######   "]
        case .worlds: ["    #####    ", "  ##  #  ##  ", " #   # #   # ", " #   # #   # ", "#############", "#   #   #   #", "#   #   #   #", "#   #   #   #", "#############", " #   # #   # ", " #   # #   # ", "  ##  #  ##  ", "    #####    "]
        case .play: ["             ", "  ##         ", "  ####       ", "  ######     ", "  ########   ", "  ########## ", "  ###########", "  ########## ", "  ########   ", "  ######     ", "  ####       ", "  ##         ", "             "]
        case .pause: ["             ", "  ###   ###  ", "  ###   ###  ", "  ###   ###  ", "  ###   ###  ", "  ###   ###  ", "  ###   ###  ", "  ###   ###  ", "  ###   ###  ", "  ###   ###  ", "  ###   ###  ", "  ###   ###  ", "             "]
        case .next: ["             ", "             ", "#     #     #", "##    ##    #", "###   ###   #", "####  ####  #", "##### ##### #", "####  ####  #", "###   ###   #", "##    ##    #", "#     #     #", "             ", "             "]
        case .previous: ["             ", "             ", "#     #     #", "#    ##    ##", "#   ###   ###", "#  ####  ####", "# ##### #####", "#  ####  ####", "#   ###   ###", "#    ##    ##", "#     #     #", "             ", "             "]
        case .folder: ["             ", "  #####      ", " #     #     ", "#############", "#           #", "#           #", "#           #", "#           #", "#           #", "#           #", "#           #", "#############", "             "]
        case .search: ["   #####     ", "  #     #    ", " #       #   ", " #       #   ", " #       #   ", " #       #   ", " #       #   ", "  #     #    ", "   ######    ", "        ###  ", "         ### ", "          ###", "           # "]
        case .favorite: ["             ", "  ###   ###  ", " #   # #   # ", "#     #     #", "#           #", "#           #", "#           #", " #         # ", "  #       #  ", "   #     #   ", "    #   #    ", "     # #     ", "      #      "]
        case .favoriteFilled: ["             ", "  ###   ###  ", " ##### ##### ", "#############", "#############", "#############", "#############", " ########### ", "  #########  ", "   #######   ", "    #####    ", "     ###     ", "      #      "]
        case .queue, .playlist: ["             ", "## ##########", "## ##########", "             ", "             ", "## ##########", "## ##########", "             ", "             ", "## ##########", "## ##########", "             ", "             "]
        case .song: ["    #########", "    #########", "    #       #", "    #       #", "    #       #", "    #       #", "    #       #", "    #       #", " ####    ####", "#####   #####", "#####   #####", " ###     ### ", "             "]
        case .more: ["             ", "             ", "             ", "             ", "             ", "##   ##   ## ", "##   ##   ## ", "             ", "             ", "             ", "             ", "             ", "             "]
        case .close: ["             ", " #         # ", "  #       #  ", "   #     #   ", "    #   #    ", "     # #     ", "      #      ", "     # #     ", "    #   #    ", "   #     #   ", "  #       #  ", " #         # ", "             "]
        case .trash: ["    #####    ", "   #     #   ", "#############", "             ", " ########### ", " # #  #  # # ", " # #  #  # # ", " # #  #  # # ", " # #  #  # # ", " # #  #  # # ", " # #  #  # # ", " #         # ", " ########### "]
        case .add: ["             ", "             ", "      #      ", "      #      ", "      #      ", "      #      ", "  #########  ", "      #      ", "      #      ", "      #      ", "      #      ", "             ", "             "]
        default: nil
        }
    }
}
