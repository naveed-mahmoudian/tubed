import AppKit
import SwiftUI

@main
struct TubedApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var tools: ToolManager
    @State private var queue: DownloadQueue
    @State private var composer: Composer

    init() {
        Prefs.registerDefaults()
        let tools = ToolManager()
        let queue = DownloadQueue(tools: tools)
        tools.onIdle = { [weak queue] in queue?.pump() }
        tools.downloadsActive = { [weak queue] in queue?.hasActive ?? false }
        _tools = State(initialValue: tools)
        _queue = State(initialValue: queue)
        _composer = State(initialValue: Composer(tools: tools))
        AppDelegate.queue = queue
    }

    var body: some Scene {
        Window("Tubed", id: "main") {
            MainView()
                .environment(tools)
                .environment(queue)
                .environment(composer)
                .task {
                    Notifier.requestAuthorization()
                    await tools.autoUpdateIfDue()
                }
        }
        .defaultSize(width: 540, height: 700)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }

        Settings {
            SettingsView()
                .environment(tools)
                .environment(queue)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    @MainActor static var queue: DownloadQueue?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        MainActor.assumeIsolated { !(Self.queue?.hasActive ?? false) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated {
            guard let queue = Self.queue, queue.hasActive else { return .terminateNow }
            let alert = NSAlert()
            alert.messageText = "Downloads are still in progress"
            alert.informativeText = "Quitting will cancel them."
            alert.addButton(withTitle: "Quit")
            alert.addButton(withTitle: "Keep Downloading")
            guard alert.runModal() == .alertFirstButtonReturn else { return .terminateCancel }
            // Child processes outlive the app unless stopped explicitly.
            for item in queue.items where item.state.isActive { item.process?.terminate() }
            return .terminateNow
        }
    }
}
