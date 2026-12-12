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
        var s = minutes == 0 ? Session("Quick stopwatch"):Session("\(minutes) min",[Phase("Timer",minutes*60)])
        if let previous = store.data.sessions.first(where:{ $0.name == s.name && !$0.started && $0.steps.map(\.seconds) == s.steps.map(\.seconds) && $0.rounds == 1 }) {
            s = previous
        }
        s.toggle(Date())
        store.save(s)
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
    }
}
struct BeginWatch:AppIntent {
    static var title:LocalizedStringResource = "Start stopwatch"
    @MainActor func perform() async throws -> some IntentResult {
        _ = try await QuickRun(0).perform()
        return .result()
    }
}
#endif

