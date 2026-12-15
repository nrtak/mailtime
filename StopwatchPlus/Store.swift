import SwiftUI
import UserNotifications
import AVFoundation
import UIKit
import WatchConnectivity

final class Alerts: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Alerts()
    private let voice = AVSpeechSynthesizer()
    private let center = UNUserNotificationCenter.current()
    private var generation = 0
    private var task: Task<Void,Never>?
    @MainActor private var refillAt:Date?
    @MainActor func needsRefill(_ now:Date) -> Bool {
        guard let refillAt, refillAt <= now else { return false }
        self.refillAt = nil
        return true
    }
    @MainActor func finishScheduling() async {
        while true {
            let token = generation
            await task?.value
            if token == generation { return }
        }
    }
    @MainActor func refresh(_ sessions:[Session], ask:Bool, status:@escaping (String?)->Void) {
        generation += 1
        let token = generation
        refillAt = nil
        // An in-flight add can finish after cancellation. Wait before taking the next snapshot.
        let prior = task
        task = Task {
            await prior?.value
            guard generation == token else { return }
            if ask {
                _ = try? await center.requestAuthorization(options:[.alert,.sound])
            }
            let permission = await center.notificationSettings()
            let pending = await center.pendingNotificationRequests()
            guard token == generation else { return }
            let existing = Dictionary(uniqueKeysWithValues:pending.filter {
                $0.identifier.hasPrefix("tick.")
            }.map { ($0.identifier,$0.content) })
            var milestones: [(Session,String,Date)] = []
            var extra: [(Session,String,Date)] = []
            let now = Date()
            for s in sessions {
                var cues = s.cues(now,limit:61)
                if let final = cues.popLast() { milestones.append((s,final.0,final.1)) }
                for cue in cues {
                    if s.waiting(now) && cue.1 == s.anchor {
                        milestones.append((s,cue.0,cue.1))
                    } else {
                        extra.append((s,cue.0,cue.1))
                    }
                }
            }
            let allowed = permission.authorizationStatus == .authorized || permission.authorizationStatus == .provisional
            guard !milestones.isEmpty && allowed else {
                if !existing.isEmpty { center.removePendingNotificationRequests(withIdentifiers:Array(existing.keys)) }
                status(milestones.isEmpty ? nil:"Timer alerts are off. Enable notifications in Settings.")
                return
            }
            let queue = milestones.sorted { $0.2 < $1.2 } + extra.sorted { $0.2 < $1.2 }
            func identifier(_ item:(Session,String,Date)) -> String {
                let millis = Int64((item.2.timeIntervalSince1970 * 1000).rounded())
                return "tick.\(item.0.id).\(millis)"
            }
            let selected = queue.prefix(60)
            let wanted = Set(selected.map(identifier))
            let stale = existing.keys.filter { !wanted.contains($0) }
            if !stale.isEmpty { center.removePendingNotificationRequests(withIdentifiers:stale) }
            if queue.count > 60 { refillAt = selected.map { $0.2 }.min()?.addingTimeInterval(0.25) }
            status(queue.count > 60 ? "Only 60 alerts scheduled. Reopen Calico Clock to load later steps." : nil)
            for item in selected {
                guard token == generation else { return }
                let (s,line,date) = item
                let key = identifier(item)
                let c = UNMutableNotificationContent()
                c.title = s.name
                c.body = line
                if let buzz = s.buzz { c.userInfo["buzz"] = buzz }
                if s.talk { c.userInfo["speak"] = true }
                if s.tone != .silent {
                    let file = s.soundFile ?? (s.tone.rawValue+".wav")
                    c.userInfo["soundFile"] = file
                    c.sound = UNNotificationSound(named:UNNotificationSoundName(rawValue:file))
                }
                if let old = existing[key], old.title == c.title, old.body == c.body,
                   NSDictionary(dictionary:old.userInfo).isEqual(to:c.userInfo) { continue }
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval:max(0.1,date.timeIntervalSinceNow),repeats:false)
                let request = UNNotificationRequest(identifier:key,content:c,trigger:trigger)
                do { try await center.add(request) } catch {
                    if generation == token { status("Some timer alerts could not be scheduled.") }
                }
            }
        }
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        let c = notification.request.content
        if let style = c.userInfo["buzz"] as? String {
            DispatchQueue.main.async {
                guard Store.shared.data.haptics else { return }
                UIImpactFeedbackGenerator(style:style == "Strong" ? .heavy:.light).impactOccurred()
                if style == "Double" {
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.22) {
                        UIImpactFeedbackGenerator(style:.medium).impactOccurred()
                    }
                }
            }
        }
        if c.userInfo["speak"] as? Bool == true {
            let text = c.title + ". " + c.body
            DispatchQueue.main.async { self.voice.speak(AVSpeechUtterance(string:text)) }
            completionHandler([.banner])
        } else { completionHandler([.banner,.sound]) }
    }
}

struct RingConfirmation:Identifiable {
    let id = UUID()
    let source:UUID
    let page:Page
    let date:Date
    let title:String

    func message(at now:Date, use24:Bool, calendar:Calendar = .current) -> String {
        let day:String
        if calendar.isDate(date,inSameDayAs:now) {
            day = "today"
        } else if let tomorrow = calendar.date(byAdding:.day,value:1,to:now),
                  calendar.isDate(date,inSameDayAs:tomorrow) {
            day = "tomorrow"
        } else {
            let formatter = DateFormatter()
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.setLocalizedDateFormatFromTemplate("EEE MMM d")
            day = formatter.string(from:date)
        }
        let time = clockText(date,calendar.timeZone,use24,seconds:page == .timers)
        return "\(title) \(day) at \(time)"
    }
}

@MainActor final class Store: ObservableObject {
    static let shared = Store()
    var liveTask: Task<Void,Never>?
    @Published var liveWarning:String?
    private var waitingIDs = Set<UUID>()
    @Published var syncStatus = ""
    @Published var syncing = false
    var queuedSync = false
    @Published var expanded:DisplayTarget?
    @Published var data = Ledger()
    @Published var alarmBusy = false
    @Published var confirmation:RingConfirmation?
    func confirmTime(_ notice:RingConfirmation) {
        let interval = min(4,notice.date.timeIntervalSinceNow)
        guard interval > 0 else { return }
        confirmation = notice
        Task { @MainActor [weak self] in
            try? await Task.sleep(for:.seconds(interval))
            if self?.confirmation?.id == notice.id { self?.confirmation = nil }
        }
    }
    private func confirmTimer(_ timer:Session,previous:Session?) {
        guard !timer.stopwatch else { return }
        let now = Date()
        guard let end = timer.finishTime(at:now), !timer.waiting(now) else {
            if confirmation?.source == timer.id { confirmation = nil }
            return
        }
        guard previous?.finishTime(at:now) != end else { return }
        confirmTime(RingConfirmation(source:timer.id,page:.timers,date:end,title:"Timer ends"))
    }
    @Published var alarmMessage: String?
    @Published var alertMessage: String?
    @Published var storageError = false
    @Published var deletions:[Deletion] = []
    @Published var undoState: [Page:(Session,UUID?)] = [:]
    private let file = URL.applicationSupportDirectory.appending(path:"stopwatch-plus.json")
    private var blocked = false
    init() {
        WatchLink.shared.start()
        UNUserNotificationCenter.current().delegate = Alerts.shared
        if FileManager.default.fileExists(atPath:file.path) {
            do {
                data = try JSONDecoder().decode(Ledger.self,from:Data(contentsOf:file))
                let watches = data.sessions.filter { $0.stopwatch }
                if watches.count != 1 || watches.first?.name != "Stopwatch" {
                    data.consolidateWatches(at:Date())
                    persist()
                }
            }
            catch { blocked = true; storageError = true }
        }
    }
    func pulse() {
        if data.haptics { UIImpactFeedbackGenerator(style:.light).impactOccurred() }
    }
    func persist() {
        guard !blocked else { return }
        do {
            try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
            try JSONEncoder().encode(data).write(to:file,options:.atomic)
            storageError = false
        } catch { storageError = true }
    }
    func refresh(ask:Bool = false) {
        Alerts.shared.refresh(data.sessions,ask:ask) { [weak self] in self?.alertMessage = $0 }
    }
    func reconcile() {
        if Alerts.shared.needsRefill(Date()) { refresh() }
        let waiting = Set(data.sessions.filter { $0.waiting(Date()) }.map(\.id))
        if waitingIDs != waiting { waitingIDs = waiting; syncActivities() }
        if data.sessions.contains(where:{ !$0.recorded && $0.started && $0.done(Date()) }) {
            data.reconcile(Date())
            syncActivities()
            persist()
        }
    }
    func save(_ s: Session) {
        let previous = data.sessions.first(where:{$0.id == s.id})
        if let i = data.sessions.firstIndex(where:{$0.id == s.id}) { data.sessions[i] = s }
        else { data.sessions.append(s) }
        let page:Page = s.stopwatch ? .watch:.timers
        if undoState[page]?.0.id == s.id { undoState[page] = nil }
        pulse()
        persist()
        syncActivities()
        if !s.stopwatch { refresh(ask:s.active && !s.done(Date())) }
        confirmTimer(s,previous:previous)
    }
    func change(_ s: Session, _ edit:(inout Session)->Void) {
        guard var fresh = data.sessions.first(where:{$0.id == s.id}) else { return }
        edit(&fresh)
        save(fresh)
    }
    func reset(_ session: Session, delete:Bool = false, restart:Bool = false) {
        guard let i = data.sessions.firstIndex(where:{$0.id == session.id}) else { return }
        let s = data.sessions[i]
        let record = data.archive(s,at:Date())
        let page:Page = s.stopwatch ? .watch:.timers
        if delete {
            rememberDeletion("Timer deleted",.timer(s,i,record))
            if undoState[page]?.0.id == s.id { undoState[page] = nil }
        } else { undoState[page] = (s,record) }
        if delete || s.deadline != nil || (s.quick == true && s.favorite != true && !restart) { data.sessions.remove(at:i) }
        else {
            data.sessions[i].reset()
            if restart { data.sessions[i].toggle(Date()) }
        }
        pulse()
        persist()
        syncActivities()
        if !s.stopwatch { refresh(ask:restart) }
        if confirmation?.source == s.id { confirmation = nil }
        if restart, let restarted = data.sessions.first(where:{$0.id == s.id}) {
            confirmTimer(restarted,previous:s)
        }
    }
    func restore(_ page:Page) {
        guard let (s,id) = undoState.removeValue(forKey:page) else { return }
        if let id { data.history.removeAll { $0.id == id } }
        save(s)
    }
}


final class WatchLink:NSObject,WCSessionDelegate {
    static let shared = WatchLink()
    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }
    func session(_ session:WCSession,activationDidCompleteWith activationState:WCSessionActivationState,error:Error?) {}
    func sessionDidBecomeInactive(_ session:WCSession) {}
    func sessionDidDeactivate(_ session:WCSession) { session.activate() }
    func session(_ session:WCSession,didReceiveMessage message:[String:Any],replyHandler:@escaping ([String:Any])->Void) {
        Task { @MainActor in
            let store = Store.shared
            let command = message["command"] as? String
            var warning:String?
            if command == "repeat" {
                if store.repeatTimer() == nil { warning = "No completed timer yet." }
                else { await Alerts.shared.finishScheduling() }
            } else if command == "quick", let n = message["minutes"] as? Int, [0,1,3,5,10,15].contains(n) {
                _ = try? await QuickRun(n).perform()
            } else if let id = message["id"] as? String, let action = command, ["resume","pause","lap","minute"].contains(action),
                      let uuid = UUID(uuidString:id) {
                _ = try? await SessionControl(uuid,action).perform()
            }
            let now = Date()
            let active = store.data.sessions.filter { $0.started && !$0.done(now) && !$0.waiting(now) && $0.deadline == nil }
            let rows:[[String:Any]] = active.prefix(32).map { s in
                ["id":s.id.uuidString,"name":String(s.name.prefix(40)),"running":s.active,"watch":s.stopwatch,
                 "seconds":s.stopwatch ? s.elapsed(now):s.total-s.elapsed(now),"stamp":now]
            }
            replyHandler(["rows":rows,"warning":warning ?? store.alertMessage ?? ""])
        }
    }
}


struct Deletion:Identifiable {
    let id = UUID()
    let label:String
    let item:Item
    enum Item {
        case city(String,Int)
        case alarm(Wake,Int,Date?)
        case timer(Session,Int,UUID?)
        case counter(Tally,Int)
        case groups([(Int,TimerGroup)])
        case records([Record],[Record])
    }
}

extension Store {
    func rememberDeletion(_ label:String,_ item:Deletion.Item) {
        deletions.append(Deletion(label:label,item:item))
    }

    func deleteRecords(history:Set<UUID> = [],saved:Set<UUID> = []) {
        let automatic = data.history.filter { history.contains($0.id) }
        let kept = (data.saved ?? []).filter { saved.contains($0.id) }
        let count = automatic.count + kept.count
        guard count > 0 else { return }
        rememberDeletion(count == 1 ? "Session deleted":"\(count) sessions deleted",.records(automatic,kept))
        data.history.removeAll { history.contains($0.id) }
        if !kept.isEmpty {
            if data.syncFolder != nil {
                data.removedRecords = (data.removedRecords ?? []).union(kept.map(\.id))
            }
            data.saved?.removeAll { saved.contains($0.id) }
        }
        persist()
        if !kept.isEmpty { syncSaved() }
    }

    func undoDeletion(_ id:UUID) async {
        guard let entry = deletions.last, entry.id == id, !alarmBusy else { return }
        switch entry.item {
        case let .city(zone,index):
            if !data.cities.contains(zone) {
                let destination = min(index,data.cities.count)
                data.cities.insert(zone,at:destination)
            }
        case let .alarm(original,index,ring):
            var alarm = original
            if alarm.weekdays.isEmpty, let ring, ring <= Date() { alarm.enabled = false }
            guard await applyAlarm(alarm) else { return }
            if var list = data.alarms, let i = list.firstIndex(where:{ $0.id == alarm.id }) {
                list.remove(at:i)
                list.insert(alarm,at:min(index,list.count))
                data.alarms = list
            }
        case let .timer(timer,index,record):
            if let record { data.history.removeAll { $0.id == record } }
            if !data.sessions.contains(where:{ $0.id == timer.id }) {
                let destination = min(index,data.sessions.count)
                data.sessions.insert(timer,at:destination)
            }
            syncActivities()
            refresh()
        case let .counter(counter,index):
            if !data.counters.contains(where:{ $0.id == counter.id }) {
                let destination = min(index,data.counters.count)
                data.counters.insert(counter,at:destination)
            }
        case let .groups(removed):
            var groups = data.groups ?? []
            for (i,group) in removed where !groups.contains(where:{ $0.id == group.id }) {
                groups.insert(group,at:min(i,groups.count))
            }
            data.groups = groups
        case let .records(automatic,kept):
            let existing = Set(data.history.map(\.id))
            data.history += automatic.filter { !existing.contains($0.id) }
            data.history.sort { $0.date > $1.date }
            var saved = data.saved ?? []
            for var row in kept where !saved.contains(where:{ $0.id == row.id }) {
                // A synced deletion marker may already be on another device.
                if data.removedRecords?.contains(row.id) == true { row.id = UUID() }
                saved.append(row)
            }
            data.saved = saved.sorted { $0.date > $1.date }
        }
        persist()
        if case .records(_,let saved) = entry.item, !saved.isEmpty { syncSaved() }
        deletions.removeAll { $0.id == id }
    }
}

struct DeletionBar:View {
    @EnvironmentObject private var store:Store
    @Environment(\.calicoColors) private var colors
    var body:some View {
        if let deletion = store.deletions.last {
            HStack(spacing:12) {
                Text(deletion.label).font(.subheadline).lineLimit(2)
                Spacer(minLength:0)
                Button {
                    Task { await store.undoDeletion(deletion.id) }
                } label: {
                    Text("Undo").frame(minWidth:50,minHeight:44).contentShape(Rectangle())
                }.foregroundStyle(colors.text).font(.headline)
                Button {
                    store.deletions.removeAll { $0.id == deletion.id }
                } label: {
                    Image(systemName:"xmark").frame(width:44,height:44)
                }.foregroundStyle(dim).accessibilityLabel("Dismiss undo")
            }.disabled(store.alarmBusy).buttonStyle(.plain)
                .padding(.leading,16).padding(.trailing,3).padding(.vertical,4)
                .background(milk,in:RoundedRectangle(cornerRadius:18))
                .overlay(RoundedRectangle(cornerRadius:18).stroke(ruleColor))
                .frame(maxWidth:610).padding(.horizontal,16).padding(.vertical,5)
        }
    }
}

