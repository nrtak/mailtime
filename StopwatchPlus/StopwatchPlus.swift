import SwiftUI
import UIKit
import AlarmKit

struct Look {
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


var heroSurface:Color { Look.adaptive(0x302E2B,0x272827) }
var milk:Color { Look.adaptive(0xF6F8FA,0x1D2227) }
var paper:Color { Look.adaptive(0xFFFFFF,0x101111) }
var ink:Color { Look.adaptive(0x2A2826,0xFAFAF9) }
var dim:Color { Look.adaptive(0x635F5B,0xC7C5C2) }
var ruleColor:Color { ink.opacity(0.13) }
struct CalicoColors {
    let name:String
    let light:Int
    let dark:Int
    let text:Color
    let button:Color
    var accent:Color { Look.adaptive(light,dark) }
    private var isSky:Bool { name == Self.skyBlue.name }
    var switchTint:Color {
        if isSky { return Look.adaptive(0x2486BB,0x2784B6) }
        return name == "Black/White" ? Look.adaptive(light,0x777B7D):accent
    }
    var sliderTint:Color { isSky ? Look.adaptive(0x1179AD,0x7ACEFF):text }
    func highlight(_ opacity:Double) -> Color {
        isSky ? Look.adaptive(0xDCEFFC,0x183549):accent.opacity(opacity)
    }
    var label:Color {
        if isSky { return Look.rgb(0x12293A) }
        if name == "Yellow" { return Look.rgb(0x211B0B) }
        if name == "Black/White" { return Look.adaptive(0xFFFFFF,0x191B1B) }
        return .white
    }
    static let skyBlue = CalicoColors(name:"Sky Blue",light:0x43B3ED,dark:0x7ACEFF,
        text:Look.adaptive(0x075E8C,0x90D8FF),button:Look.adaptive(0x92D8FF,0x82D1FF))
    static let options:[CalicoColors] = [
        CalicoColors(name:"Black/White",light:0x232525,dark:0xF7F7F5,text:Look.adaptive(0x222423,0xFFFFFF),button:Look.adaptive(0x232525,0xF7F7F5)),
        CalicoColors(name:"Green",light:0x08BFBC,dark:0x4BD7CE,text:Look.adaptive(0x006B69,0x78E9DF),button:Look.adaptive(0x006461,0x006F6B)),
        CalicoColors(name:"Red",light:0xE03943,dark:0xFF7176,text:Look.adaptive(0xAE202C,0xFF989C),button:Look.adaptive(0xAD2032,0xB32638)),
        CalicoColors(name:"Yellow",light:0xF3BE1F,dark:0xFFE36E,text:Look.adaptive(0x805A00,0xFFE175),button:Look.adaptive(0xF3BE1F,0xFFE36E)),
        CalicoColors(name:"Orange",light:0xF27B21,dark:0xFFA45E,text:Look.adaptive(0xA03D00,0xFFB87F),button:Look.adaptive(0xA23F04,0xAD4708)),
        CalicoColors(name:"Blue",light:0x245FD5,dark:0x739DFF,text:Look.adaptive(0x194FBD,0x9BBEFF),button:Look.adaptive(0x194FB5,0x285BBF)),
        CalicoColors(name:"Pink",light:0xE54F95,dark:0xFF8FC4,text:Look.adaptive(0xAC205F,0xFFA7D1),button:Look.adaptive(0xA91C5A,0xAE286A)),
        skyBlue,
    ]
    static func named(_ name:String?) -> CalicoColors {
        guard let name, name != "Light Blue" else { return skyBlue }
        return options.first { $0.name == name } ?? skyBlue
    }
}

private struct CalicoColorKey:EnvironmentKey {
    static let defaultValue = CalicoColors.skyBlue
}
extension EnvironmentValues {
    var calicoColors:CalicoColors {
        get { self[CalicoColorKey.self] }
        set { self[CalicoColorKey.self] = newValue }
    }
}

struct AccentChooser:View {
    @EnvironmentObject var store:Store
    @Environment(\.calicoColors) private var colors
    var body:some View {
        VStack(alignment:.leading,spacing:4) {
            HStack {
                Text("Color").font(.subheadline.bold())
                Spacer()
                Text(colors.name).font(.subheadline).foregroundStyle(dim)
            }
            HStack(spacing:0) {
                ForEach(CalicoColors.options,id:\.name) { choice in
                    let selected = choice.name == colors.name
                    Button {
                        store.data.accentName = choice.name
                        store.persist()
                    } label: {
                        ZStack {
                            Circle().fill(choice.accent).padding(4)
                            if selected {
                                Circle().strokeBorder(ink,lineWidth:2)
                                Image(systemName:"checkmark").font(.caption.bold())
                                    .foregroundStyle(paper).frame(width:17,height:17).background(ink,in:Circle())
                            }
                        }.aspectRatio(1,contentMode:.fit).frame(maxWidth:42)
                            .frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(choice.name)
                        .accessibilityAddTraits(selected ? .isSelected:[])
                }
            }
        }
    }
}

extension View {
    @ViewBuilder func crystal() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(),in: Capsule())
        } else {
            self.background(.ultraThinMaterial,in:Capsule()).overlay(Capsule().stroke(.white.opacity(0.13)))
        }
    }
    func panel(vertical:CGFloat = 17) -> some View {
        padding(.horizontal,17).padding(.vertical,vertical).background(milk,in:RoundedRectangle(cornerRadius:24))
            .overlay(RoundedRectangle(cornerRadius:24).strokeBorder(ruleColor))
    }
    func digits(_ size: CGFloat, minimum:CGFloat = 0.45) -> some View {
        font(.system(size:size,weight:.medium,design:.rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(minimum)
    }
}

struct RoundIcon: View {
    let symbol:String
    var body:some View { Image(systemName:symbol).font(.system(size:18,weight:.medium)).frame(width:44,height:44).crystal() }
}
struct SessionButtonStyle: ButtonStyle {
    @Environment(\.calicoColors) private var colors
    @Environment(\.colorScheme) private var scheme
    var radius: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return configuration.label
            .fontWeight(.bold)
            .foregroundStyle(colors.label)
            .background(colors.button, in: shape)
            .scaleEffect(configuration.isPressed ? 0.97:1)
            .overlay(shape.strokeBorder(scheme == .dark ? colors.accent.opacity(0.72) : Color.clear, lineWidth: 1))
            .contentShape(shape)
    }
}
struct Action: View {
    let title:String
    let symbol:String
    let primary: Bool
    let perform:()->Void
    init(_ title:String, _ symbol:String, primary:Bool = false, perform:@escaping ()->Void) {
        self.title=title; self.symbol=symbol; self.primary=primary; self.perform=perform
    }
    var body:some View {
        let content = Label(title,systemImage:symbol).font(.headline).frame(maxWidth:.infinity,minHeight:56)
        if primary {
            Button(action:perform) { content }.buttonStyle(SessionButtonStyle())
        } else {
            Button(action:perform) { content.crystal() }.buttonStyle(.plain)
        }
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
        WindowGroup { let colors = CalicoColors.named(store.data.accentName)
            Dashboard().environmentObject(store).environment(\.calicoColors,colors)
                .preferredColorScheme(store.data.appearance.scheme).tint(colors.text) }
    }
}

extension EnvironmentValues {
    @Entry var dashboardHeight:CGFloat = 700
}

struct Dashboard: View {
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) var scene
    @State var page: Page = .clock
    @State var sheet: Sheet?
    @State var folder = "All"
    @State private var focusTimer: UUID?
    var body:some View {
        TabView(selection:$page) {
            ForEach(Page.allCases) { tab in
                screen(tab).tag(tab).tabItem { Label(tab.rawValue,systemImage:tab.icon) }
            }
        }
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
            await store.updateLegacyWakeSound()
            store.syncActivities()
            store.reconcile()
            store.syncSaved()
            store.refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for:.seconds(1))
                if !Task.isCancelled { store.reconcile() }
            }
        }
        .onChange(of:store.data.stayAwake) { _,val in
            UIApplication.shared.isIdleTimerDisabled = (val || store.expanded != nil) && scene == .active
        }
    }
    func screen(_ tab:Page) -> some View {
        ZStack {
            paper.ignoresSafeArea()
            GeometryReader { viewport in
                Group {
                    if tab == .clock {
                        ClockComparisonLayout { time, scrollHeight in
                            dashboardContent(tab, height: viewport.size.height, clock: time, scrollHeight: scrollHeight)
                        }
                    } else {
                        dashboardContent(tab, height: viewport.size.height)
                    }
                }
                .environment(\.dashboardHeight, viewport.size.height)
            }
        }.foregroundStyle(ink).buttonStyle(.plain)
    }
    private var settingsButton:some View {
        Button { sheet = .settings } label: { RoundIcon(symbol:"gearshape") }
            .accessibilityLabel("Settings")
    }
    private func dashboardContent(_ tab:Page, height:CGFloat, clock:ClockComparison? = nil, scrollHeight:CGFloat = 0) -> some View {
        let short = height < 600
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing:short ? 7:10) {
                    if !short {
                        HStack(spacing:10) {
                            Brand()
                            Spacer()
                            settingsButton
                        }
                    }
                    HStack {
                        Text(tab.rawValue).font(.system(size:short ? 29:36,weight:.bold)).tracking(-1.5).minimumScaleFactor(0.65).lineLimit(1)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        if tab == .timers || tab == .alarms || tab == .count {
                            Button {
                                if tab == .alarms { sheet = .alarm(Wake()) }
                                else if tab == .count { sheet = .counter(Tally("")) }
                                else { sheet = .session(Session("",[Phase("Timer",300)])) }
                            } label: {
                                AddToolLabel(title:"Add")
                            }.accessibilityLabel(tab == .alarms ? "Add alarm":tab == .count ? "Add counter":"Add timer")
                                .foregroundStyle(colors.text)
                        } else if tab == .clock {
                            Button { sheet = .city } label: { AddToolLabel(title:"Add city") }
                        }
                        if short { settingsButton }
                    }
                    if let warning = store.liveWarning { Text(warning).font(.footnote).foregroundStyle(dim) }
                    if store.storageError { Text("Couldn’t access saved data. Changes may not persist.").foregroundStyle(.red) }
                    if let msg = store.alertMessage, tab == .timers { Text(msg).foregroundStyle(.red).font(.footnote) }
                    if let undo = store.undoState[tab] {
                        HStack {
                            Text(undo.0.stopwatch ? display(undo.0.bank,fractions:true):undo.0.name).lineLimit(1)
                            Spacer()
                            Button(undo.0.stopwatch ? "Undo reset":"Undo") { store.restore(tab) }
                                .foregroundStyle(colors.text).frame(minHeight:44)
                            Button { store.undoState[tab] = nil } label: { Image(systemName:"xmark").frame(width:44,height:44) }.accessibilityLabel("Dismiss undo")
                        }.panel(vertical:4)
                    }
                    switch tab {
                    case .watch: Watches(sheet:$sheet)
                    case .timers: Timers()
                    case .alarms: Alarms(sheet:$sheet)
                    case .clock:
                        if let clock { Clocks(comparison: clock, scrollHeight: scrollHeight) }
                    case .count: Counters(sheet:$sheet)
                    }
                    if tab == .watch || tab == .timers || tab == .count {
                        RecentSessions(tab:tab) {
                            withAnimation { proxy.scrollTo("recent",anchor:.top) }
                        }.id("recent")
                    }
                }.frame(maxWidth:610).padding(.horizontal,19).padding(.vertical,short ? 7:10)
                    .frame(maxWidth:.infinity).id("top")
            }
            .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge:.bottom,spacing:0) {
            if let notice = store.confirmation, notice.page == tab, page == tab {
                TimelineView(.periodic(from:.now,by:1)) { tick in
                    if tick.date < notice.date {
                        Label(notice.message(at:tick.date,use24:store.data.use24),
                              systemImage:tab == .timers ? "timer":"alarm")
                            .font(.subheadline.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(colors.text).multilineTextAlignment(.center)
                            .padding(.horizontal,14).padding(.vertical,10)
                            .background(colors.highlight(0.14),in:RoundedRectangle(cornerRadius:14))
                            .padding(.horizontal,12).padding(.bottom,6)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
            .safeAreaInset(edge:.bottom,spacing:0) {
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
            .safeAreaInset(edge:.bottom,spacing:0) { DeletionBar() }
            .onChange(of:page) { _,next in
                guard next == tab else { return }
                if tab == .timers, let id = focusTimer { proxy.scrollTo(id,anchor:.center); focusTimer = nil }
                else { proxy.scrollTo("top",anchor:.top) }
            }
            .onChange(of:focusTimer) { _,id in
                if tab == .timers, page == .timers, let id {
                    proxy.scrollTo(id,anchor:.center)
                    focusTimer = nil
                }
            }
        }
    }
}

struct Dial:View {
    @Environment(\.calicoColors) private var colors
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
                let color: Color = !clock && t <= hand ? colors.accent : ink.opacity(major ? 0.88:i%3 == 0 ? 0.48:0.22)
                if clock && markers == "Dots" {
                    if major { dot(point(t,r-4),3,color) }
                } else if !clock || (markers != "None" && (markers != "Hours" || major)) {
                    line(point(t,r-(major ? 16:i%3 == 0 ? 10:5)),point(t,r),color,major ? 2.4:1.25)
                }
                if major && numerals != "None" && (!clock || i%45 == 0 || numbered || numerals == "All" || numerals == "Roman") {
                    let n = clock ? (i == 0 ? 12:i/15) : (i == 0 ? 60:i/3)
                    let title = clock && numerals == "Roman" ? ["XII","I","II","III","IV","V","VI","VII","VIII","IX","X","XI"][i/15]:String(n)
                    let minor = !clock && i%45 != 0
                    let size = min(minor ? CGFloat(11):13, r * (minor ? 0.092:0.13))
                    let label = Text(title).font(.system(size:size,weight:minor ? .medium:.semibold,design:.rounded))
                        .foregroundColor(!clock && !minor ? ink:dim)
                    ctx.draw(label,at:point(t,max(r*0.62,r-32)))
                }
            }
            if clock {
                let factor:CGFloat = (hands == "Slim" ? 0.5:hands == "Bold" ? 1.5:1)*min(1,r/80)
                line(mid,point(seconds/720,r*0.45),ink,7*factor)
                line(mid,point(seconds/60,r*0.67),accent ?? ink,4*factor)
                line(point(hand,-20),point(hand,r-18),accent ?? colors.accent,2)
                dot(mid,6,accent ?? colors.accent)
            } else {
                if let best { dot(point(best,r-22),4,ink) }
                line(point(hand,r-17),point(hand,r+2),colors.accent,3)
                dot(point(hand,r),8,colors.accent.opacity(0.25))
                dot(point(hand,r),5,colors.accent)
            }
        }.aspectRatio(1,contentMode:.fit).accessibilityHidden(true)
    }
}

private struct AddToolLabel:View {
    @Environment(\.calicoColors) private var colors
    let title:String
    var body:some View {
        HStack(spacing:5) {
            Image(systemName:"plus").accessibilityHidden(true)
            Text(title).lineLimit(1)
        }.font(.subheadline.bold()).foregroundStyle(colors.text)
            .padding(.horizontal,13).frame(minHeight:36)
        .background(colors.highlight(0.13),in:RoundedRectangle(cornerRadius:13,style:.continuous))
            .frame(minHeight:44).contentShape(Rectangle())
    }
}

struct EmptyToolList:View {
    @Environment(\.calicoColors) private var colors
    let symbol:String
    let title:String
    let hint:String
    var body:some View {
        VStack(spacing:7) {
            Image(systemName:symbol).font(.title).foregroundStyle(colors.text).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(hint).font(.subheadline).foregroundStyle(dim).multilineTextAlignment(.center)
        }.frame(maxWidth:.infinity).panel()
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
    @Environment(\.calicoColors) private var colors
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
                            Dial(seconds:session == nil ? dialSeconds(now):time,clock:session == nil,numbered:session == nil && store.data.clockStyle == ClockLayout.numbered.rawValue,accent:session == nil ? colors.accent:nil)
                        } else if face == "Circular" {
                            let fraction = total > 0 ? min(1,elapsed/total):(session == nil ? now.timeIntervalSince1970:elapsed).truncatingRemainder(dividingBy:60)/60
                            ZStack {
                                Circle().stroke(ruleColor,lineWidth:12)
                                Circle().trim(from:0,to:CGFloat(fraction)).stroke(colors.accent,style:StrokeStyle(lineWidth:12,lineCap:.round)).rotationEffect(.degrees(-90))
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
                        Action(s.active ? "Pause":s.started ? "Resume":"Start",s.active ? "pause.fill":"play.fill",primary:true) { store.change(s) { $0.toggle(Date()) } }
                    }.frame(maxWidth:480)
                }
            }.padding(.horizontal,18).padding(.vertical,4)
        }.foregroundStyle(ink).background(paper.ignoresSafeArea()).interactiveDismissDisabled(locked)
            .statusBarHidden(face == "Minimal" || locked)
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = store.data.stayAwake }
    }
}

private enum CardDrag {
    static let session = UUID().uuidString
}

extension View {
    func movableCard(_ group:Page, _ id:String) -> some View {
        modifier(CardOrder(group:group,id:id))
    }
}

private struct CardOrder:ViewModifier {
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject private var store:Store
    @State private var targeted = false
    let group:Page
    let id:String
    private var prefix:String { CardDrag.session + "/" + group.rawValue + "/" }
    private var keys:[String] {
        switch group {
        case .clock: return store.data.cities
        case .timers: return store.data.sessions.filter { !$0.stopwatch }.map { $0.id.uuidString }
        case .alarms: return (store.data.alarms ?? []).map { $0.id.uuidString }
        case .count: return store.data.counters.map { $0.id.uuidString }
        case .watch: return []
        }
    }
    private func move(_ source:String, to target:String) -> Bool {
        let order = keys
        guard source != target, let from = order.firstIndex(of:source), let to = order.firstIndex(of:target) else { return false }
        let destination = to > from ? to+1 : to
        let indices = IndexSet(integer:from)
        withAnimation(.easeInOut(duration:0.2)) {
            switch group {
            case .clock: store.data.cities.move(fromOffsets:indices,toOffset:destination)
            case .alarms: store.data.alarms?.move(fromOffsets:indices,toOffset:destination)
            case .count: store.data.counters.move(fromOffsets:indices,toOffset:destination)
            case .timers:
                var items = store.data.sessions
                let slots = items.indices.filter { !items[$0].stopwatch }
                var timers = slots.map { items[$0] }
                timers.move(fromOffsets:indices,toOffset:destination)
                for (slot,timer) in zip(slots,timers) { items[slot] = timer }
                store.data.sessions = items
            case .watch: break
            }
        }
        store.persist()
        return true
    }
    private func shift(_ distance:Int) {
        let order = keys
        guard let i = order.firstIndex(of:id), order.indices.contains(i+distance) else { return }
        _ = move(id,to:order[i+distance])
    }
    func body(content:Content) -> some View {
        content
            .overlay(RoundedRectangle(cornerRadius:24).strokeBorder(targeted ? colors.text:Color.clear,lineWidth:2).allowsHitTesting(false))
            .contentShape(Rectangle())
            .draggable(prefix+id)
            .dropDestination(for:String.self) { items,_ in
                guard let payload = items.first, payload.hasPrefix(prefix) else { return false }
                return move(String(payload.dropFirst(prefix.count)),to:id)
            } isTargeted: { targeted = $0 }
            .accessibilityAction(named:"Move up") { shift(-1) }
            .accessibilityAction(named:"Move down") { shift(1) }
    }
}
