import AppIntents
import SwiftUI

@MainActor final class RouteStore:ObservableObject {
    static let shared = RouteStore()
    @Published var route:LaunchRoute?
}
enum LaunchRoute:String,Identifiable {
    case split,dinner
    var id:String { rawValue }
}
struct NewSplitIntent:AppIntent {
    static var title:LocalizedStringResource = "Split a bill"
    static var openAppWhenRun:Bool = true
    @MainActor func perform() async throws -> some IntentResult {
        RouteStore.shared.route = .split
        return .result()
    }
}
struct DinnerIntent:AppIntent {
    static var title:LocalizedStringResource = "Itemize dinner"
    static var openAppWhenRun:Bool = true
    @MainActor func perform() async throws -> some IntentResult {
        RouteStore.shared.route = .dinner
        return .result()
    }
}
struct TallyfoxShortcuts:AppShortcutsProvider {
    static var appShortcuts:[AppShortcut] {
        AppShortcut(intent:NewSplitIntent(),phrases:["Split a bill in \(.applicationName)"],shortTitle:"Split a bill",systemImageName:"divide.circle")
        AppShortcut(intent:DinnerIntent(),phrases:["Itemize dinner in \(.applicationName)"],shortTitle:"Itemize dinner",systemImageName:"receipt")
    }
}
