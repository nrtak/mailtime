

import WatchConnectivity
import SwiftUI

@main struct PlusCompanion:App {
    @StateObject private var link = Phone()
    @Environment(\.scenePhase) var phase
    var body:some Scene {
        WindowGroup {
            NavigationStack {
                List {
                    if !link.message.isEmpty { Text(link.message).font(.caption) }
                    ForEach(link.rows) { item in
                        VStack(alignment:.leading) {
                            Text(item.name).lineLimit(1)
                            TimelineView(.periodic(from:.now,by:1)) { time in
                                let delta = item.running ? max(0,time.date.timeIntervalSince(item.stamp)):0
                                let n = max(0,Int(item.watch ? floor(item.seconds + delta):ceil(item.seconds - delta)))
                                let hours = n >= 3600 ? String(format:"%02d:",n/3600) : ""
                                let readout = hours + String(format:"%02d:%02d",(n/60)%60,n%60)
                                VStack(alignment:.leading) {
                                    Text(readout).monospacedDigit().font(.title3).lineLimit(1).minimumScaleFactor(0.7)
                                    if !item.watch && n == 0 {
                                        Text("Finished").font(.caption)
                                    } else {
                                        HStack {
                                            Button { link.send(item.running ? "pause":"resume",item.id) } label: {
                                                Image(systemName:item.running ? "pause.fill":"play.fill")
                                            }.accessibilityLabel(item.running ? "Pause":"Resume")
                                            if !item.watch || item.running {
                                                Button(item.watch ? "Lap":"+1m") { link.send(item.watch ? "lap":"minute",item.id) }
                                                    .accessibilityLabel(item.watch ? "Record lap":"Add one minute")
                                            }
                                        }.buttonStyle(.bordered)
                                    }
                                }
                            }
                        }
                    }
                    Button { link.send("quick",minutes:0) } label: {
                        Label("Start stopwatch",systemImage:"play.fill").labelStyle(.titleAndIcon)
                            .foregroundStyle(Color(red:18/255,green:41/255,blue:58/255))
                    }.buttonStyle(.borderedProminent).tint(Color(red:130/255,green:209/255,blue:1))
                    HStack {
                        ForEach([1,3,5],id:\.self) { n in Button("\(n)m") { link.send("quick",minutes:n) } }
                    }.buttonStyle(.bordered)
                    HStack {
                        ForEach([10,15],id:\.self) { n in Button("\(n)m") { link.send("quick",minutes:n) } }
                    }.buttonStyle(.bordered)
                    Button("Repeat last timer") { link.send("repeat") }
                    Button("Refresh") { link.send("refresh") }
                }.disabled(link.busy).navigationTitle("Calico Clock")
            }.task(id:phase) {
                guard phase == .active else { return }
                link.send("refresh")
            }
        }
    }
}

struct Run:Identifiable {
    let id:String
    let name:String
    let running:Bool
    let watch:Bool
    let seconds:Double
    let stamp:Date
    init?(_ row:[String:Any]) {
        guard let id = row["id"] as? String, let name = row["name"] as? String,
              let running = row["running"] as? Bool, let watch = row["watch"] as? Bool,
              let seconds = row["seconds"] as? Double, let stamp = row["stamp"] as? Date else { return nil }
        self.id = id; self.name = name; self.running = running
        self.watch = watch; self.seconds = seconds; self.stamp = stamp
    }
}

final class Phone:NSObject,ObservableObject,WCSessionDelegate {
    @Published var message = "Connecting to iPhone…"
    @Published var rows:[Run] = []
    @Published var busy = false
    override init() {
        super.init()
        WCSession.default.delegate = self
        WCSession.default.activate()
    }
    func session(_ session:WCSession,activationDidCompleteWith activationState:WCSessionActivationState,error:Error?) {
        DispatchQueue.main.async { self.send("refresh") }
    }
    func sessionReachabilityDidChange(_ session:WCSession) {
        DispatchQueue.main.async { self.send("refresh") }
    }
    func send(_ command:String,_ id:String = "",minutes:Int = 0) {
        guard !busy else { return }
        let channel = WCSession.default
        guard channel.activationState == .activated, channel.isReachable else {
            message = "Reconnect iPhone to control sessions."
            return
        }
        busy = true
        channel.sendMessage(["command":command,"id":id,"minutes":minutes]) { reply in
            DispatchQueue.main.async {
                self.rows = (reply["rows"] as? [[String:Any]] ?? []).compactMap(Run.init)
                self.message = reply["warning"] as? String ?? ""
                self.busy = false
            }
        } errorHandler:{ _ in
            DispatchQueue.main.async { self.message = "Refresh to verify the current session."; self.busy = false }
        }
    }
}
