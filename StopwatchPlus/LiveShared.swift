import ActivityKit
import AppIntents
import Foundation

struct RunAttributes: ActivityAttributes {
    let sessionID: UUID
    struct ContentState: Codable, Hashable {
        var name: String
        var stopwatch: Bool
        var running: Bool
        var start: Date
        var end: Date
        var fixed: String
        var detail: String
    }
}

struct SessionControl: LiveActivityIntent {
    static var title: LocalizedStringResource = "Control session"
    static var isDiscoverable: Bool { false }
    @Parameter(title:"Session") var session: String
    @Parameter(title:"Action") var action: String
    init() {}
    init(_ id:UUID, _ action:String) {
        self.session = id.uuidString
        self.action = action
    }
    @MainActor func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        let store = Store.shared
        let now = Date()
        if let id = UUID(uuidString:session),
           let s = store.data.sessions.first(where:{ $0.id == id }), s.started,
           !s.done(now), !s.waiting(now), s.deadline == nil {
            switch action {
            case "pause" where s.active, "resume" where !s.active:
                store.change(s) { $0.toggle(now) }
            case "lap" where s.stopwatch && s.active:
                store.change(s) { $0.lap(now) }
            case "minute" where !s.stopwatch:
                store.change(s) { $0.adjust(60,at:now) }
            default: break
            }
            if !s.stopwatch { await Alerts.shared.finishScheduling() }
        } else { store.syncActivities() }
        await store.liveTask?.value
        #endif
        return .result()
    }
}


struct QuickRun: LiveActivityIntent {
    static var title:LocalizedStringResource = "Start a quick session"
    @Parameter(title:"Minutes (0 for stopwatch)",default:5) var minutes:Int
    init() {}
    init(_ value:Int) { minutes = value }
    @MainActor func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
        let store = Store.shared
        guard (0...1440).contains(minutes) else { throw CocoaError(.coderInvalidValue) }
        if minutes == 0 {
            if let watch = store.data.sessions.first(where:{ $0.stopwatch }), !watch.active {
                store.change(watch) { $0.toggle(Date()) }
            }
        } else { store.startQuick(minutes*60) }
        await Alerts.shared.finishScheduling()
        await store.liveTask?.value
        #endif
        return .result()
    }
}

#if !WIDGET_EXTENSION
struct QuickShortcuts:AppShortcutsProvider {
    static var appShortcuts:[AppShortcut] {
        AppShortcut(intent:QuickRun(5),phrases:["Start five minutes in \(.applicationName)"],shortTitle:"Five minutes",systemImageName:"timer")
        AppShortcut(intent:BeginWatch(),phrases:["Start a stopwatch in \(.applicationName)"],shortTitle:"Start stopwatch",systemImageName:"stopwatch")
        AppShortcut(intent:RepeatCalicoTimer(),phrases:["Repeat my timer in \(.applicationName)"],shortTitle:"Repeat timer",systemImageName:"arrow.clockwise")
    }
}
struct RepeatCalicoTimer:LiveActivityIntent {
    static var title:LocalizedStringResource = "Repeat last timer"
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = Store.shared
        guard store.repeatTimer() != nil else { return .result(dialog:"Finish a timer first.") }
        await Alerts.shared.finishScheduling()
        await store.liveTask?.value
        return .result(dialog:"Timer started.")
    }
}
struct BeginWatch:LiveActivityIntent {
    static var title:LocalizedStringResource = "Start stopwatch"
    @MainActor func perform() async throws -> some IntentResult {
        _ = try await QuickRun(0).perform()
        return .result()
    }
}
#endif
