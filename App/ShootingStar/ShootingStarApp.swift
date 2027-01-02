import SwiftUI

@main
struct ShootingStarApp: App {
    @State private var app: Result<AppModel, Error>

    init() {
        StartupLog.begin()
        StartupLog.enter(.fonts); Fonts.register()
        let model = Result { try Demo.model() ?? AppModel() }
        if case .failure(let e) = model { StartupLog.note("FAILED: \(e)") }
        _app = State(initialValue: model)
        StartupLog.enter(.screen)
    }

    var body: some SwiftUI.Scene {
        WindowGroup {
            switch app {
            case .success(let m): RootView().environment(m).task { await m.launch(); await Demo.prepare(m) }.task { await StartupLog.watch() }
            case .failure(let e):
                // The library is untouched on disk; say so plainly instead of starting empty.
                ContentUnavailableView("The library can’t be opened", systemImage: "externaldrive.badge.exclamationmark", description: Text("\(e.localizedDescription)\n\nYour music is still on this iPhone. Free some space, then open the app again."))
            }
        }
    }
}
