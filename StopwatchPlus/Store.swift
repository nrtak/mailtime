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
    @MainActor func finishScheduling() async { await task?.value }
    @MainActor func refresh(_ sessions:[Session], ask:Bool, status:@escaping (String?)->Void) {
        generation += 1
        let token = generation
        task?.cancel()
        task = Task {
            if ask {
                _ = try? await center.requestAuthorization(options:[.alert,.sound])
            }
            let permission = await center.notificationSettings()
            let pending = await center.pendingNotificationRequests()
            guard token == generation else { return }
            center.removePendingNotificationRequests(withIdentifiers:pending.map(\.identifier).filter { $0.hasPrefix("tick.") })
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
            if milestones.isEmpty { status(nil); return }
            guard permission.authorizationStatus == .authorized || permission.authorizationStatus == .provisional else {
                status("Timer alerts are off. Enable notifications in Settings.")
                return
            }
            let queue = milestones.sorted { $0.2 < $1.2 } + extra.sorted { $0.2 < $1.2 }
            status(queue.count > 60 ? "Only 60 alerts scheduled. Reopen Calico Clock to load later steps." : nil)
            for (n,item) in queue.prefix(60).enumerated() {
                guard token == generation else { return }
                let (s,line,date) = item
                let c = UNMutableNotificationContent()
                c.title = s.name
                c.body = line
                if let buzz = s.buzz { c.userInfo["buzz"] = buzz }
                if s.talk { c.userInfo["speak"] = true }
                if s.tone != .silent {
                    c.sound = UNNotificationSound(named:UNNotificationSoundName(rawValue:s.soundFile ?? (s.tone.rawValue+".wav")))
                }
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval:max(0.1,date.timeIntervalSinceNow),repeats:false)
                let request = UNNotificationRequest(identifier:"tick.\(s.id).\(n)",content:c,trigger:trigger)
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
    @Published var alarmMessage: String?
    @Published var alertMessage: String?
    @Published var storageError = false
    @Published var undoState: (Session,UUID?)?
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
        let waiting = Set(data.sessions.filter { $0.waiting(Date()) }.map(\.id))
        if waitingIDs != waiting { waitingIDs = waiting; syncActivities() }
        if data.sessions.contains(where:{ !$0.recorded && $0.started && $0.done(Date()) }) {
            data.reconcile(Date())
            syncActivities()
            persist()
        }
    }
    func save(_ s: Session) {
        if let i = data.sessions.firstIndex(where:{$0.id == s.id}) { data.sessions[i] = s }
        else { data.sessions.append(s) }
        if undoState?.0.id == s.id { undoState = nil }
        pulse()
        persist()
        syncActivities()
        if !s.stopwatch { refresh(ask:s.active && !s.done(Date())) }
    }
    func change(_ s: Session, _ edit:(inout Session)->Void) {
        guard var fresh = data.sessions.first(where:{$0.id == s.id}) else { return }
        edit(&fresh)
        save(fresh)
    }
    func reset(_ session: Session, delete:Bool = false, restart:Bool = false) {
        guard let i = data.sessions.firstIndex(where:{$0.id == session.id}) else { return }
        let s = data.sessions[i]
        let before = data.history.first?.id
        data.archive(s,at:Date())
        let record = data.history.first?.id
        undoState = (s,before == record ? nil:record)
        if delete || s.deadline != nil || (s.quick == true && s.favorite != true && !restart) { data.sessions.remove(at:i) }
        else {
            data.sessions[i].reset()
            if restart { data.sessions[i].toggle(Date()) }
        }
        pulse()
        persist()
        syncActivities()
        if !s.stopwatch { refresh(ask:restart) }
    }
    func restore() {
        guard let (s,id) = undoState else { return }
        if let id { data.history.removeAll { $0.id == id } }
        undoState = nil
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
            if command == "repeat" {
                if store.repeatTimer() == nil {
                    replyHandler(["warning":"No completed timer yet."])
                    return
                }
                await Alerts.shared.finishScheduling()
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
            replyHandler(["rows":rows,"warning":store.alertMessage ?? ""])
        }
    }
}
