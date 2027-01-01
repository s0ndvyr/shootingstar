import SwiftUI

@main
struct ShootingStarApp: App {
    @State private var app: Result<AppModel, Error>

    init() {
        Fonts.register()
        _app = State(initialValue: Result { try Demo.model() ?? AppModel() })
    }

    var body: some SwiftUI.Scene {
        WindowGroup {
            switch app {
            case .success(let m): RootView().environment(m).task { await m.launch(); await Demo.prepare(m) }
            case .failure(let e):
                // The library is untouched on disk; say so plainly instead of starting empty.
                ContentUnavailableView("The library can’t be opened", systemImage: "externaldrive.badge.exclamationmark", description: Text("\(e.localizedDescription)\n\nYour music is still on this iPhone. Free some space, then open the app again."))
            }
        }
    }
}
