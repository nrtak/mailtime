import Foundation
import ActivityKit

extension Store {
    var liveSupported: Bool { Bundle.main.object(forInfoDictionaryKey:"NSSupportsLiveActivities") as? Bool == true }
    func syncActivities() {
        guard liveSupported else { return }
        let previous = liveTask
        liveTask = Task { @MainActor in
            await previous?.value
            await self.updateActivities()
        }
    }
    private func updateActivities() async {
        let now = Date()
        let allowed = ActivityAuthorizationInfo().areActivitiesEnabled && (data.showLive ?? true)
        let items = data.sessions.filter {
            allowed && $0.started && !$0.done(now) && $0.deadline == nil && !$0.waiting(now)
        }
        let existing = Activity<RunAttributes>.activities
        for activity in existing where !items.contains(where: { $0.id == activity.attributes.sessionID }) {
            await activity.end(nil,dismissalPolicy:.immediate)
        }
        var unavailable = false
        for item in items {
            let elapsed = item.elapsed(now)
            let zero = now.addingTimeInterval(-elapsed)
            let end = zero.addingTimeInterval(item.stopwatch ? 86400*365:item.total)
            let fixed = display(item.stopwatch ? floor(elapsed):item.total-elapsed)
            let detail = item.stopwatch ? "Lap \(item.splits.count+1)":item.count > 1 ? "Routine · total left":"Timer"
            let state = RunAttributes.ContentState(name:String(item.name.prefix(64)),stopwatch:item.stopwatch,
                running:item.active,start:zero,end:end,fixed:fixed,detail:detail)
            let content = ActivityContent(state:state,staleDate:item.active && !item.stopwatch ? end:nil)
            if let activity = existing.first(where:{ $0.attributes.sessionID == item.id }) {
                await activity.update(content)
            } else if item.active {
                do {
                    _ = try Activity.request(attributes:RunAttributes(sessionID:item.id),content:content,pushType:nil)
                } catch { unavailable = true }
            }
        }
        liveWarning = unavailable ? "iOS couldn’t show every active session on the Lock Screen.":nil
    }
}
