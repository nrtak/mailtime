import SwiftUI
import UIKit
import AlarmKit

struct Look {
    static let names = ["Classic","Arctic","Midnight","Monochrome","Matcha","OLED"]
    static let turquoise = 0x08BFBC
    static let tealText = 0x006B69
    static let accents = [turquoise,0xEDE4D5,0x85CCFF,0xFFDA78,0xD2A6FF]
    static var current = Look(nil,nil)
    let dark:Bool
    let colors:[Int]
    init(_ name:String?,_ accent:Int?) {
        dark = name == "Midnight" || name == "OLED"
        switch name {
        case "Arctic": colors = [0x20649B,0x94D4FF,0x193D5C,0xF0F6FB,0xFFFFFF]
        case "Midnight": colors = [Self.turquoise,Self.turquoise,0x17304A,0x142338,0x091322]
        case "Monochrome": colors = [0x333333,0xEEEEEE,0x161616,0xEEEEEE,0xFFFFFF]
        case "Matcha": colors = [Self.tealText,Self.turquoise,0x353331,0xF5F0E6,0xFFFDF7]
        case "OLED":
            let c = Self.accents[min(4,max(0,accent ?? 0))]
            colors = [c,c,0x181818,0x121212,0]
        default: colors = [Self.tealText,Self.turquoise,0x302E2B,0xF8F7F5,0xFFFFFF]
        }
    }
    func color(_ i:Int) -> Color {
        Self.rgb(colors[i])
    }
    static func rgb(_ n:Int) -> Color {
        return Color(red:Double(n>>16)/255,green:Double((n>>8)&255)/255,blue:Double(n&255)/255)
    }
}
var sea:Color { Look.current.color(0) }
var actionFill:Color { Look.current.color(1) }
var heroSurface:Color { Look.current.color(2) }
var milk:Color { Look.current.color(3) }
var paper:Color { Look.current.color(4) }
var ink:Color { Look.current.dark ? .white:Look.rgb(0x2A2826) }
var dim:Color { Look.current.dark ? .white.opacity(0.72):Look.rgb(0x635F5B) }
var ruleColor:Color { ink.opacity(0.13) }
var brandFill:Color { Look.rgb(Look.turquoise) }
var brandText:Color { Look.current.dark ? brandFill : Look.rgb(Look.tealText) }
var dialAccent:Color { Look.current.colors[1] == Look.turquoise ? brandFill : sea }
var palette:[Color] {
    let values = Look.current.dark ? [Look.turquoise,0xD4D0CA,0xC9ACFF,0x95D1FF,0xFFADCD] : [Look.turquoise,0x555350,0x70519F,0x316793,0xA53D6A]
    return values.map { Look.rgb($0) }
}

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
            if let color { content.foregroundStyle(Color.black).background(color,in:RoundedRectangle(cornerRadius:16)) }
            else { content.crystal() }
        }.buttonStyle(.plain)
    }
}
enum Page: String, CaseIterable, Identifiable {
    case clock = "Clock", alarms = "Alarms", timers = "Timers", watch = "Stopwatch", count = "Counter"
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
    case quick, settings, together, history, saved, save(Record), alarm(Wake), city, session(Session), counter(Tally)
    var id: String { String(describing:self) }
}

@main struct StopwatchPlusApp: App {
    @StateObject private var store = Store.shared
    var body: some Scene {
        WindowGroup { Dashboard().environmentObject(store).preferredColorScheme(["OLED","Midnight"].contains(store.data.theme ?? "") ? .dark:.light).tint(sea) }
    }
}

struct Dashboard: View {
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) var scene
    @State var page: Page = {
        let defaults = UserDefaults.standard
        let choice = defaults.string(forKey:"clock.openingTab")
        let target = choice == "Last used" ? defaults.string(forKey:"clock.lastTab") : choice
        return Page(rawValue:target ?? "") ?? .clock
    }()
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
        .onChange(of:page,initial:true) { _,tab in UserDefaults.standard.set(tab.rawValue,forKey:"clock.lastTab") }
        .id((store.data.theme ?? "")+String(store.data.accent ?? 0))
        .fullScreenCover(item:$store.expanded) { target in BigFace(target:target) }
        .sheet(item:$sheet) { item in
            switch item {
            case .quick: QuickPanel { entry in folder = "All"; focusTimer = store.startQuick(entry.seconds,name:entry.name) }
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
            UIApplication.shared.isIdleTimerDisabled = scene == .active && (store.data.stayAwake || store.expanded != nil)
            guard scene == .active else { return }
            store.synchronizeAlarms()
            store.syncActivities()
            store.reconcile()
            store.syncSaved()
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
            paper.ignoresSafeArea()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing:12) {
                        HStack(spacing:10) {
                            Brand()
                            Spacer()
                            Button { sheet = .saved } label: { RoundIcon(symbol:"bookmark") }
                                .accessibilityLabel("Saved sessions")
                            Button { sheet = .settings } label: { RoundIcon(symbol:"gearshape") }
                                .accessibilityLabel("Settings")
                        }.id("top")
                        HStack {
                            Text(tab.rawValue).font(.system(size:40,weight:.bold)).tracking(-1.5).minimumScaleFactor(0.65).lineLimit(1)
                            Spacer()
                            if tab != .timers && !(tab == .alarms && (store.data.alarms ?? []).isEmpty) {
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
                        if store.storageError { Text("Couldn’t access saved data. Changes may not persist.").foregroundStyle(.red) }
                        if let msg = store.alertMessage, tab == .timers { Text(msg).foregroundStyle(.red).font(.footnote) }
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
                    let active = store.data.sessions.filter { $0.active && !$0.recorded && ($0.stopwatch ? tab != .watch : tab != .timers || (folder != "All" && $0.folder != folder)) }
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
    var numbered = false
    var accent: Color? = nil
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
                let color: Color = !clock && t <= hand ? dialAccent : ink.opacity(major ? 0.88:i%3 == 0 ? 0.48:0.22)
                line(point(t,r-(major ? 16:i%3 == 0 ? 10:5)),point(t,r),color,major ? 2.4:1.25)
                if major && (i%45 == 0 || (clock && numbered)) {
                    let n = clock ? (i == 0 ? 12:i/15) : (i == 0 ? 60:i/3)
                    ctx.draw(Text(String(n)).font(.system(size:13,weight:.semibold,design:.rounded)).foregroundColor(dim),at:point(t,r-32))
                }
            }
            if clock {
                line(mid,point(seconds/720,r*0.45),ink,7)
                line(mid,point(seconds/60,r*0.67),accent ?? ink,4)
                line(point(hand,-20),point(hand,r-18),accent ?? dialAccent,2)
                dot(mid,6,accent ?? dialAccent)
            } else {
                if let best { dot(point(best,r-22),4,ink) }
                line(point(hand,r-17),point(hand,r+2),dialAccent,3)
                dot(point(hand,r),8,dialAccent.opacity(0.25))
                dot(point(hand,r),5,dialAccent)
            }
        }.aspectRatio(1,contentMode:.fit).accessibilityHidden(true)
    }
}

struct Brand: View {
    var body: some View {
        HStack(spacing:5) {
            Image("CalicoMark").resizable().scaledToFit().frame(width:36,height:36)
                .background(Color.white,in:Circle()).accessibilityHidden(true)
            Text("Calico Clock").font(.system(size:18,weight:.bold)).tracking(-0.7)
        }
    }
}


struct DisplayTarget:Identifiable {
    let id = UUID()
    let session:UUID?
}
struct Expand:View {
    @EnvironmentObject var store:Store
    let id:UUID?
    var body:some View {
        Button { store.expanded = DisplayTarget(session:id) } label: {
            Image(systemName:"arrow.up.left.and.arrow.down.right").frame(width:44,height:44)
        }.accessibilityLabel("Full screen")
    }
}

struct BigFace:View {
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    @State private var locked = false
    let target:DisplayTarget
    var body:some View {
        let session = store.data.sessions.first { $0.id == target.session }
        let face = store.data.face ?? "Digital"
        GeometryReader { geo in
            let wide = geo.size.width > geo.size.height
            VStack(spacing:6) {
                HStack {
                    if face != "Minimal" { Text(session?.name ?? "Local time").font(.headline).lineLimit(1) }
                    Spacer()
                    if locked {
                        Label("Hold to unlock",systemImage:"lock.fill").padding(12)
                            .onLongPressGesture(minimumDuration:1) { locked = false }
                            .accessibilityAction { locked = false }
                    } else {
                        Button { locked = true } label: { RoundIcon(symbol:"lock.open") }.accessibilityLabel("Lock controls")
                        Button { dismiss() } label: { RoundIcon(symbol:"xmark") }.accessibilityLabel("Close")
                    }
                }
                TimelineView(.periodic(from:.now,by:session?.stopwatch == true && session?.active == true ? 0.04:1)) { tick in
                    let now = tick.date
                    let elapsed = session?.elapsed(now) ?? 0
                    let total = session?.total ?? 0
                    let watch = session?.stopwatch == true
                    let waiting = session?.waiting(now) == true
                    let over = session?.overtime == true && elapsed > total
                    let time = waiting ? (session?.anchor ?? now).timeIntervalSince(now) : watch ? elapsed:over ? elapsed-total:max(0,total-elapsed)
                    let text = session == nil ? clockText(now,.current,store.data.use24,seconds:true):(over ? "+":"")+display(time,fractions:watch)
                    let layout = wide ? AnyLayout(HStackLayout()):AnyLayout(VStackLayout())
                    layout {
                        if face == "Analog" {
                            Dial(seconds:session == nil ? dialSeconds(now):time,clock:session == nil,numbered:session == nil && store.data.clockStyle == ClockLayout.numbered.rawValue,accent:session == nil ? ClockTint(rawValue:store.data.clockColor ?? "")?.hand : nil)
                        } else if face == "Circular" {
                            let fraction = total > 0 ? min(1,elapsed/total):(session == nil ? now.timeIntervalSince1970:elapsed).truncatingRemainder(dividingBy:60)/60
                            ZStack {
                                Circle().stroke(ruleColor,lineWidth:12)
                                Circle().trim(from:0,to:CGFloat(fraction)).stroke(dialAccent,style:StrokeStyle(lineWidth:12,lineCap:.round)).rotationEffect(.degrees(-90))
                            }.aspectRatio(1,contentMode:.fit).padding(10)
                        }
                        VStack(spacing:4) {
                            if waiting { Text("Starts in").font(.headline) }
                            Text(text).digits(geo.size.width*0.27).frame(maxWidth:.infinity)
                        }
                    }.frame(maxHeight:.infinity)
                }
                if !locked, let s = session, s.deadline == nil, !s.done(Date()), !s.waiting(Date()) {
                    HStack {
                        if s.stopwatch && s.active { Action("Lap","flag.fill") { store.change(s) { $0.lap(Date()) } } }
                        Action(s.active ? "Pause":s.started ? "Resume":"Start",s.active ? "pause.fill":"play.fill",actionFill) { store.change(s) { $0.toggle(Date()) } }
                    }.frame(maxWidth:480)
                }
            }.padding(.horizontal,18).padding(.vertical,4)
        }.foregroundStyle(ink).background(paper.ignoresSafeArea()).interactiveDismissDisabled(locked)
            .statusBarHidden(face == "Minimal" || locked)
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = store.data.stayAwake }
    }
}
