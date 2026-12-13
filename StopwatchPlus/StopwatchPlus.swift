import SwiftUI
import UIKit
import AlarmKit

struct Look {
    static let turquoise = 0x08BFBC
    static let tealText = 0x006B69
    static func adaptive(_ light:Int,_ dark:Int) -> Color {
        Color(uiColor:UIColor { traits in
            let n = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red:CGFloat(n>>16)/255,green:CGFloat((n>>8)&255)/255,blue:CGFloat(n&255)/255,alpha:1)
        })
    }
    static func rgb(_ n:Int) -> Color {
        return Color(red:Double(n>>16)/255,green:Double((n>>8)&255)/255,blue:Double(n&255)/255)
    }
}
enum AppTheme:String,CaseIterable {
    case light = "Light", dark = "Dark", system = "System"
    var scheme:ColorScheme? {
        switch self {
        case .light: return .light
        case .dark: return .dark
        case .system: return nil
        }
    }
}
extension Ledger {
    var appearance:AppTheme {
        if let theme, let selected = AppTheme(rawValue:theme) { return selected }
        if clockLighting == "Dark" { return .dark }
        if clockLighting == "Light" { return .light }
        switch theme {
        case "OLED","Midnight": return .dark
        case "Classic","Monochrome","Matcha","Arctic": return .light
        default: return .system
        }
    }
}
var sea:Color { Look.adaptive(Look.tealText,Look.turquoise) }
var actionFill:Color { brandFill }
var heroSurface:Color { Look.adaptive(0x302E2B,0x272827) }
var milk:Color { Look.adaptive(0xF8F7F5,0x202121) }
var paper:Color { Look.adaptive(0xFFFFFF,0x101111) }
var ink:Color { Look.adaptive(0x2A2826,0xFAFAF9) }
var dim:Color { Look.adaptive(0x635F5B,0xC7C5C2) }
var ruleColor:Color { ink.opacity(0.13) }
var brandFill:Color { Look.rgb(Look.turquoise) }
var brandText:Color { sea }
var dialAccent:Color { brandFill }
var palette:[Color] {
    [brandFill,Look.adaptive(0x555350,0xD4D0CA),Look.adaptive(0x70519F,0xC9ACFF),
     Look.adaptive(0x316793,0x95D1FF),Look.adaptive(0xA53D6A,0xFFADCD)]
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
    case settings, together, history, saved, save(Record), alarm(Wake), city, session(Session), counter(Tally)
    var id: String { String(describing:self) }
}

@main struct StopwatchPlusApp: App {
    @StateObject private var store = Store.shared
    var body: some Scene {
        WindowGroup { Dashboard().environmentObject(store).preferredColorScheme(store.data.appearance.scheme).tint(sea) }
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
        .fullScreenCover(item:$store.expanded) { target in
            if target.session == nil { ClockStage(bedside:target.bedside) }
            else { BigFace(target:target) }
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
                if !new.stopwatch { folder = "All"; focusTimer = new.id }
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
                            if tab != .alarms {
                                Button { sheet = .saved } label: { RoundIcon(symbol:"bookmark") }
                                    .accessibilityLabel("Saved sessions")
                            }
                            Button { sheet = .settings } label: { RoundIcon(symbol:"gearshape") }
                                .accessibilityLabel("Settings")
                        }.id("top")
                        HStack {
                            Text(tab.rawValue).font(.system(size:40,weight:.bold)).tracking(-1.5).minimumScaleFactor(0.65).lineLimit(1)
                            Spacer()
                            if tab == .timers {
                                Button("New timer") { sheet = .session(Session("",[Phase("Timer",300)])) }
                                    .font(.subheadline.bold()).foregroundStyle(sea).frame(minHeight:44)
                            } else if tab == .clock {
                                Button("Add city") { sheet = .city }.font(.subheadline.bold()).foregroundStyle(sea).frame(minHeight:44)
                            } else if tab == .count {
                                Button {
                                    switch tab {
                                    case .alarms: sheet = .alarm(Wake())
                                    case .watch: break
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
                        case .watch: Watches(sheet:$sheet)
                        case .timers: Timers(sheet:$sheet,focused:focusTimer)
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
                                        if s.stopwatch { page = .watch }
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
    var numerals:String? = nil
    var markers:String? = nil
    var hands:String? = nil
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
                if clock && markers == "Dots" {
                    if major { dot(point(t,r-4),3,color) }
                } else if !clock || (markers != "None" && (markers != "Hours" || major)) {
                    line(point(t,r-(major ? 16:i%3 == 0 ? 10:5)),point(t,r),color,major ? 2.4:1.25)
                }
                if major && numerals != "None" && (i%45 == 0 || (clock && (numbered || numerals == "All" || numerals == "Roman"))) {
                    let n = clock ? (i == 0 ? 12:i/15) : (i == 0 ? 60:i/3)
                    let title = clock && numerals == "Roman" ? ["XII","I","II","III","IV","V","VI","VII","VIII","IX","X","XI"][i/15]:String(n)
                    ctx.draw(Text(title).font(.system(size:min(13,r*0.13),weight:.semibold,design:.rounded)).foregroundColor(dim),at:point(t,max(r*0.62,r-32)))
                }
            }
            if clock {
                let factor:CGFloat = (hands == "Slim" ? 0.5:hands == "Bold" ? 1.5:1)*min(1,r/80)
                line(mid,point(seconds/720,r*0.45),ink,7*factor)
                line(mid,point(seconds/60,r*0.67),accent ?? ink,4*factor)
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
    var bedside = false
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
                            Dial(seconds:session == nil ? dialSeconds(now):time,clock:session == nil,numbered:session == nil && store.data.clockStyle == ClockLayout.numbered.rawValue,accent:session == nil ? brandFill:nil)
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
