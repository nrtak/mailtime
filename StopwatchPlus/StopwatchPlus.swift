import SwiftUI
import UIKit
import AlarmKit

let sea = Color(red:0.12,green:0.34,blue:0.28)
let orange = Color(red:1.0,green:0.54,blue:0.35)
let pine = Color(red:0.12,green:0.19,blue:0.17)
let palette: [Color] = [orange,sea,Color(red:0.36,green:0.29,blue:0.56),Color.blue,Color.pink]
let ink = Color(red:0.12,green:0.15,blue:0.14)
let dim = Color(red:0.34,green:0.39,blue:0.37)
let milk = Color(red:0.96,green:0.965,blue:0.95)
let ruleColor = Color.black.opacity(0.13)

extension View {
    @ViewBuilder func crystal() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(),in: Capsule())
        } else {
            self.background(.ultraThinMaterial,in:Capsule()).overlay(Capsule().stroke(.white.opacity(0.13)))
        }
    }
    func panel() -> some View {
        padding(17).background(milk,in:RoundedRectangle(cornerRadius:24))
            .overlay(RoundedRectangle(cornerRadius:24).stroke(ruleColor))
    }
    func digits(_ size: CGFloat) -> some View {
        font(.system(size:size,weight:.medium,design:.rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.45)
    }
}

struct RoundIcon: View {
    let symbol:String
    var body:some View { Image(systemName:symbol).font(.system(size:18,weight:.medium)).frame(width:44,height:44).crystal() }
}
struct Action: View {
    let title:String
    let symbol:String
    var color: Color?
    let perform:()->Void
    init(_ title:String, _ symbol:String,_ color:Color? = nil, perform:@escaping ()->Void) {
        self.title=title; self.symbol=symbol; self.color=color; self.perform=perform
    }
    var body:some View {
        Button(action:perform) {
            let content = Label(title,systemImage:symbol).font(.headline).frame(maxWidth:.infinity,minHeight:56)
            if let color { content.foregroundStyle(ink).background(color,in:RoundedRectangle(cornerRadius:16)) }
            else { content.crystal() }
        }.buttonStyle(.plain)
    }
}
enum Page: String, CaseIterable, Identifiable {
    case timers = "Timers", watch = "Stopwatch", count = "Counters", alarms = "Alarms", clock = "Clock"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .alarms: return "alarm"
        case .clock: return "clock"
        case .watch: return "stopwatch"
        case .timers: return "timer"
        case .count: return "number"
        }
    }
}
enum Sheet: Identifiable {
    case settings, together, history, saved, save(Record), alarm(Wake), city, session(Session), counter(Tally)
    var id: String { String(describing:self) }
}

@main struct StopwatchPlusApp: App {
    @StateObject private var store = Store.shared
    var body: some Scene {
        WindowGroup { Dashboard().environmentObject(store).preferredColorScheme(.light).tint(sea) }
    }
}

struct Dashboard: View {
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) var scene
    @State var page = Page.timers
    @State var selected: UUID?
    @State var sheet: Sheet?
    @State var folder = "All"
    @State private var focusTimer: UUID?
    var body:some View {
        TabView(selection:$page) {
            ForEach(Page.allCases) { tab in
                screen(tab).tag(tab).tabItem { Label(tab.rawValue,systemImage:tab.icon) }
            }
        }
        .sheet(item:$sheet) { item in
            switch item {
            case .history: History()
            case .together: FinishTogether()
            case .alarm(let alarm): AlarmEditor(draft:alarm)
            case .save(let record): SaveEditor(draft:record)
            case .saved: SavedList()
            case .settings: Preferences()
            case .city: CityPicker()
            case .session(let s): Editor(draft:s) { new in
                store.save(new)
                if new.stopwatch { selected = new.id } else { folder = "All"; focusTimer = new.id }
            }
            case .counter(let t): CounterEditor(draft:t)
            }
        }
        .task {
            for await _ in AlarmManager.shared.alarmUpdates {
                if Task.isCancelled { break }
                store.synchronizeAlarms()
            }
        }
        .task(id:scene) {
            UIApplication.shared.isIdleTimerDisabled = scene == .active && store.data.stayAwake
            guard scene == .active else { return }
            store.synchronizeAlarms()
            store.syncActivities()
            store.reconcile()
            store.refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for:.seconds(1))
                if !Task.isCancelled { store.reconcile() }
            }
        }
        .onChange(of:store.data.stayAwake) { _,val in UIApplication.shared.isIdleTimerDisabled = val && scene == .active }
    }
    func screen(_ tab:Page) -> some View {
        ZStack {
            Color.white.ignoresSafeArea()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing:20) {
                        HStack(spacing:10) {
                            Brand()
                            Spacer()
                            Button { sheet = .saved } label: { RoundIcon(symbol:"bookmark") }
                                .accessibilityLabel("Saved sessions")
                            Menu {
                                Button("Saved sessions",systemImage:"bookmark") { sheet = .saved }
                                Button("History",systemImage:"clock.arrow.circlepath") { sheet = .history }
                                Button("Settings & alerts",systemImage:"gearshape") { sheet = .settings }
                            } label: { RoundIcon(symbol:"bell") }.accessibilityLabel("History, settings and alerts")
                        }.id("top")
                        HStack {
                            Text(tab.rawValue).font(.system(size:40,weight:.bold)).tracking(-1.5).minimumScaleFactor(0.65).lineLimit(1)
                            Spacer()
                            if tab != .timers {
                                Button {
                                    switch tab {
                                    case .alarms: sheet = .alarm(Wake())
                                    case .watch: sheet = .session(Session(""))
                                    case .count: sheet = .counter(Tally(""))
                                    case .clock: sheet = .city
                                    case .timers: break
                                    }
                                } label: { RoundIcon(symbol:"plus") }.accessibilityLabel("Add")
                            }
                        }
                        if let warning = store.liveWarning { Text(warning).font(.footnote).foregroundStyle(dim) }
                        if store.storageError { Text("Couldn’t access saved data. Changes may not persist.").foregroundStyle(.orange) }
                        if let msg = store.alertMessage, tab == .timers { Text(msg).foregroundStyle(.orange).font(.footnote) }
                        if let undo = store.undoState {
                            HStack {
                                Text(undo.0.name).lineLimit(1)
                                Spacer()
                                Button("Undo") { store.restore() }.foregroundStyle(sea)
                                Button { store.undoState = nil } label: { Image(systemName:"xmark").padding(8) }.accessibilityLabel("Dismiss")
                            }.panel()
                        }
                        switch tab {
                        case .watch: Watches(selected:$selected,sheet:$sheet)
                        case .timers: Timers(sheet:$sheet,folder:$folder,focused:$focusTimer)
                        case .alarms: Alarms(sheet:$sheet)
                        case .clock: Clocks()
                        case .count: Counters(sheet:$sheet)
                        }
                    }.frame(maxWidth:610).padding(.horizontal,19).padding(.vertical,16).frame(maxWidth:.infinity)
                }
                .safeAreaInset(edge:.bottom) {
                    let active = store.data.sessions.filter { $0.active && !$0.recorded && ($0.stopwatch ? tab != .watch : tab != .timers) }
                    if !active.isEmpty {
                        ScrollView(.horizontal,showsIndicators:false) {
                            HStack {
                                ForEach(active) { s in
                                    Button {
                                        if s.stopwatch { selected = s.id; page = .watch }
                                        else { folder = "All"; focusTimer = s.id; page = .timers }
                                    } label: {
                                        TimelineView(.periodic(from:.now,by:1)) { tick in
                                            let v = s.elapsed(tick.date)
                                            Label(s.name+"  "+display(s.waiting(tick.date) ? (s.anchor ?? tick.date).timeIntervalSince(tick.date):s.stopwatch ? floor(v):s.total-v),systemImage:s.stopwatch ? "stopwatch":"timer")
                                                .font(.subheadline.bold()).monospacedDigit().padding(.horizontal,16).frame(height:44).crystal()
                                        }
                                    }
                                }
                            }.padding(.horizontal,18).padding(.vertical,6)
                        }
                    }
                }
                .onChange(of:page) { _,next in
                    guard next == tab else { return }
                    proxy.scrollTo("top",anchor:.top)
                }
            }
        }.foregroundStyle(ink).buttonStyle(.plain)
    }
}

struct Dial:View {
    let seconds:Double
    var best: Double? = nil
    var clock = false
    var body: some View {
        Canvas { ctx,size in
            let mid = CGPoint(x:size.width/2,y:size.height/2)
            let r = min(mid.x,mid.y)-8
            func point(_ t:Double, _ radius:CGFloat) -> CGPoint {
                let angle = t * .pi / 30
                return CGPoint(x:mid.x + CGFloat(sin(angle))*radius,y:mid.y-CGFloat(cos(angle))*radius)
            }
            func line(_ p:CGPoint,_ q:CGPoint,_ color:Color,_ width:CGFloat) {
                var path = Path()
                path.move(to:p)
                path.addLine(to:q)
                ctx.stroke(path,with:.color(color),style:StrokeStyle(lineWidth:width,lineCap:.round))
            }
            func dot(_ p:CGPoint,_ radius:CGFloat,_ c:Color) {
                ctx.fill(Path(ellipseIn:CGRect(x:p.x-radius,y:p.y-radius,width:2*radius,height:2*radius)),with:.color(c))
            }
            let hand = seconds.truncatingRemainder(dividingBy:60)
            for i in 0..<180 {
                let major = i%15 == 0
                let t = Double(i)/3
                let color: Color = !clock && t <= hand ? sea : ink.opacity(major ? 0.88:i%3 == 0 ? 0.48:0.22)
                line(point(t,r-(major ? 16:i%3 == 0 ? 10:5)),point(t,r),color,major ? 2.4:1.25)
                if major && i%45 == 0 {
                    let n = clock ? (i == 0 ? 12:i/15) : (i == 0 ? 60:i/3)
                    ctx.draw(Text(String(n)).font(.system(size:13,weight:.semibold,design:.rounded)).foregroundColor(dim),at:point(t,r-32))
                }
            }
            if clock {
                line(mid,point(seconds/720,r*0.45),ink,7)
                line(mid,point(seconds/60,r*0.67),ink,4)
                line(point(hand,-20),point(hand,r-18),sea,2)
                dot(mid,6,sea)
            } else {
                if let best { dot(point(best,r-22),4,.orange) }
                line(point(hand,r-17),point(hand,r+2),sea,3)
                dot(point(hand,r),8,sea.opacity(0.25))
                dot(point(hand,r),5,sea)
            }
        }.aspectRatio(1,contentMode:.fit).accessibilityHidden(true)
    }
}

struct Brand: View {
    var body: some View {
        HStack(spacing:9) {
            HStack(alignment:.center,spacing:3) {
                Capsule().fill(ink).frame(width:4,height:11)
                Capsule().fill(pine).frame(width:4,height:18)
                Capsule().fill(Color(red:0.82,green:0.37,blue:0.20)).frame(width:4,height:13)
            }.rotationEffect(.degrees(15)).accessibilityHidden(true)
            Text("Stopwatch Plus").font(.system(size:18,weight:.bold)).tracking(-0.7)
        }
    }
}
