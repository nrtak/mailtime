import SwiftUI

struct Timers: View {
    @EnvironmentObject var store: Store
    @Binding var sheet: Sheet?
    @Binding var folder: String
    @Binding var focused: UUID?

    var body: some View {
        let all = store.data.sessions.filter { !$0.stopwatch }
            .sorted { $0.favorite == true && $1.favorite != true }
        let folders = Set(all.map(\.folder)).subtracting(["All",""]).sorted()
        let list = all.filter { folder == "All" || !folders.contains(folder) || $0.folder == folder }
        VStack(spacing:10) {
            if let current = list.first(where: { $0.id == focused }) ?? list.first {
                TimerHero(timer:current)
                if current.started && !current.waiting(Date()) { SaveButton(session:current,sheet:$sheet).id(current.id) }
            }
            QuickEntryField { entry in
                folder = "All"
                focused = store.startQuick(entry.seconds,name:entry.name)
            }
            TimelinePanel()
            QuickBar { seconds in
                folder = "All"
                focused = store.startQuick(seconds)
            }
            HStack(spacing:8) {
                Text(folders.contains(folder) ? folder:"My timers").lineLimit(1).font(.title2.bold()).tracking(-0.6)
                Spacer()
                Menu {
                    Button("Start or Finish Together",systemImage:"clock.badge.checkmark") { sheet = .together }
                    if !folders.isEmpty {
                        Picker("Folder",selection:$folder) {
                            ForEach(["All"] + folders,id:\.self) { name in Text(name).tag(name) }
                        }
                    }
                } label: { Image(systemName:"ellipsis.circle").frame(width:44,height:44) }.accessibilityLabel("Timer groups and folders")
                Button {
                    var timer = Session("",[Phase("Timer",300)])
                    if folders.contains(folder) { timer.folder = folder }
                    sheet = .session(timer)
                } label: {
                    Label("New timer",systemImage:"plus").font(.subheadline.bold()).frame(minHeight:44)
                }.foregroundStyle(sea)
            }.padding(.top,6)
            if let first = list.first {
                VStack(spacing:0) {
                    ForEach(list) { timer in
                        if timer.id != first.id { Divider() }
                        TimerRow(timer:timer,selected:timer.id == (list.first(where:{$0.id == focused}) ?? first).id,
                                 select:{ focused = timer.id }, edit:{ sheet = .session($0) })
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius:18))
                .overlay(RoundedRectangle(cornerRadius:18).stroke(ruleColor))
            }
        }
    }
}

private struct QuickBar:View {
    let run:(Int)->Void
    var body:some View {
        HStack(spacing:6) {
            ForEach([1,5,10,15],id:\.self) { n in
                Button { run(n*60) } label: {
                    Text("\(n)m").frame(maxWidth:.infinity,minHeight:44).background(milk,in:Capsule())
                }.accessibilityLabel("Start \(n) minute timer")
            }
        }.font(.subheadline.bold()).foregroundStyle(sea)
    }
}

private extension Store {
    func makeQuick(_ seconds:Int) -> Session {
        let title = seconds%60 == 0 ? "\(seconds/60) min":"Quick · "+display(Double(seconds))
        return Session(title,[Phase("Quick",seconds)])
    }
}
extension Store {
    @discardableResult func startQuick(_ seconds:Int, name:String = "") -> UUID {
        var t = makeQuick(seconds)
        if !name.isEmpty { t.name = name }
        let now = Date()
        if let old = data.sessions.first(where:{ $0.quick == true && $0.favorite != true && $0.name == t.name && $0.steps.first?.seconds == seconds && !$0.started }) {
            t = old
        }
        t.quick = true
        t.toggle(now)
        save(t)
        return t.id
    }
}

private extension Session {
    var dismissOnFinish: Bool { deadline != nil || (quick == true && favorite != true) }
}

private struct TimerHero: View {
    @EnvironmentObject var store:Store
    let timer: Session
    var body:some View {
        TimelineView(.periodic(from:.now,by:0.25)) { tick in
            let now = tick.date
            let pos = timer.position(now)
            let done = timer.done(now) || pos.index >= timer.count
            let event = timer.deadline != nil
            let routine = timer.count > 1
            let overtime = done && timer.overtime
            let shown = overtime ? floor(timer.elapsed(now)-timer.total) : (timer.started ? pos.left:timer.total)
            let waiting = timer.waiting(now)
            let status = waiting ? "SCHEDULED":done ? "FINISHED":timer.active ? "RUNNING":timer.started ? "PAUSED":"READY"
            VStack(alignment:.leading,spacing:18) {
                HStack(spacing:7) {
                    Circle().fill(actionFill).frame(width:8,height:8)
                    Text(event ? "EVENT":routine ? "INTERVALS":"COUNTDOWN")
                    Spacer()
                    Expand(id:timer.id)
                    Text(status).opacity(0.8)
                }.font(.caption.bold()).tracking(0.9).foregroundStyle(.white.opacity(0.91))
                HStack(spacing:8) {
                    VStack(alignment:.leading,spacing:6) {
                        Text(timer.name).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        Text((overtime ? "+":"")+display(shown)).digits(56).tracking(-2.4)
                        if waiting, let start = timer.anchor {
                            Text("Starts in "+display(start.timeIntervalSince(now))).font(.caption).monospacedDigit()
                        } else if let end = timer.deadline {
                            Text(end.formatted(date:.abbreviated,time:.shortened)).font(.caption)
                        } else if routine && timer.started && !done {
                            Text("\(timer.phase(pos.index).name) · \(pos.index/timer.strideCount+1) of \(timer.rounds) · \(display(timer.total-timer.elapsed(now))) left")
                                .font(.caption).foregroundStyle(.white.opacity(0.84))
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    let span = timer.started && !done ? timer.length(pos.index) : timer.total
                    CountdownDial(remaining:done ? 0 : shown, secondsScale:span <= 60)
                        .frame(width:90,height:90)
                }.foregroundStyle(.white)
                if waiting {
                    Button("Cancel scheduled start") { store.reset(timer) }.foregroundStyle(.white).frame(minHeight:42)
                } else if !event || done {
                    HStack(spacing:10) {
                        let title = done ? (timer.dismissOnFinish ? "Dismiss":"Restart"):timer.active ? "Pause":timer.started ? "Resume":"Start"
                        Button {
                            if done { store.reset(timer,restart:!timer.dismissOnFinish) }
                            else { store.change(timer) { $0.toggle(Date()) } }
                        } label: {
                            Label(title,systemImage:done ? (timer.dismissOnFinish ? "checkmark":"arrow.clockwise"):timer.active ? "pause.fill":"play.fill")
                                .font(.headline).foregroundStyle(Color.black).frame(maxWidth:.infinity,minHeight:48)
                                .background(actionFill,in:RoundedRectangle(cornerRadius:15))
                        }
                        if !event && timer.started && !(done && timer.dismissOnFinish) {
                            Button { store.reset(timer) } label: {
                                Image(systemName:"arrow.counterclockwise").foregroundStyle(.white)
                                    .frame(width:48,height:48).background(.white.opacity(0.11),in:RoundedRectangle(cornerRadius:15))
                            }.accessibilityLabel("Reset").disabled(!timer.started)
                        }
                    }
                }
                if timer.started && !event && !done && !waiting {
                    HStack {
                        Button("−15s") { store.change(timer) { $0.adjust(-15,at:Date()) } }
                        Spacer()
                        Button("+1m") { store.change(timer) { $0.adjust(60,at:Date()) } }
                        if routine {
                            Spacer()
                            Button(timer.budget == true ? "Done":"Skip") { store.change(timer) { $0.adjust(0,at:Date(),skip:true) } }
                        }

                    }.foregroundStyle(.white).font(.subheadline.bold()).frame(minHeight:34)
                }
            }.padding(19).background(heroSurface,in:RoundedRectangle(cornerRadius:25))
        }
    }
}

private struct CountdownDial: View {
    let remaining: Double
    let secondsScale: Bool

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(center.x, center.y) - 2
            func point(_ units: Double, _ distance: CGFloat) -> CGPoint {
                let angle = units * Double.pi / 30 - Double.pi / 2
                return CGPoint(x: center.x + CGFloat(cos(angle)) * distance,
                               y: center.y + CGFloat(sin(angle)) * distance)
            }
            for tick in 0..<60 {
                let major = tick.isMultiple(of: 5)
                var mark = Path()
                mark.move(to: point(Double(tick), radius - (major ? 6 : 2)))
                mark.addLine(to: point(Double(tick), radius))
                context.stroke(mark, with: .color(.white.opacity(major ? 0.8 : 0.32)), lineWidth: major ? 1.5 : 1)
            }
            for unit in [0, 15, 30, 45] {
                let label = Text(String(unit)).font(.system(size: 9, weight: .semibold)).foregroundColor(.white)
                context.draw(label, at: point(Double(unit), radius - 12))
            }
            let unitLabel = Text(secondsScale ? "SEC" : "MIN").font(.system(size: 7, weight: .bold)).foregroundColor(.white.opacity(0.7))
            context.draw(unitLabel, at: CGPoint(x: center.x, y: center.y + radius * 0.4))
            let units = ceil(max(0, remaining)) / (secondsScale ? 1 : 60)
            var hand = Path()
            hand.move(to: point(units, -4))
            hand.addLine(to: point(units, radius - 7))
            context.stroke(hand, with: .color(actionFill), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)), with: .color(actionFill))
        }.accessibilityHidden(true)
    }
}

private struct TimerRow: View {
    @EnvironmentObject var store:Store
    let timer:Session
    let selected:Bool
    let select:()->Void
    let edit:(Session)->Void
    var symbol:String {
        if timer.deadline != nil { return "calendar" }
        if timer.count > 1 { return "waveform.path.ecg" }
        if timer.folder == "Kitchen" || timer.name == "Tea steep" { return "cup.and.saucer" }
        return "viewfinder.circle"
    }
    func subtitle(_ now:Date) -> String {
        if timer.waiting(now), let start = timer.anchor { return "Starts in "+display(start.timeIntervalSince(now)) }
        if timer.done(now) { return "Finished" }
        if timer.started { return display(timer.total-timer.elapsed(now)) + (timer.active ? " · Running":" · Paused") }
        if timer.count > 1 {
            let parts = timer.steps.map { shortDuration($0.seconds) }.joined(separator:" / ")
            return "\(timer.rounds) rounds · "+parts
        }
        return shortDuration(Int(timer.total))+" · Ready"
    }
    func shortDuration(_ n:Int) -> String {
        if n%3600 == 0 { return "\(n/3600)h" }
        if n%60 == 0 { return "\(n/60)m" }
        return n < 60 ? "\(n)s":display(Double(n))
    }
    var body:some View {
        TimelineView(.periodic(from:.now,by:1)) { tick in
            let done = timer.done(tick.date)
            let event = timer.deadline != nil
            let color = palette.indices.contains(timer.tint) ? palette[timer.tint] : brandFill
            HStack(spacing:3) {
                Button(action:select) {
                    HStack(spacing:11) {
                        Image(systemName:symbol).font(.headline)
                            .foregroundStyle(timer.tint == 0 ? brandText:color)
                            .frame(width:40,height:40).background(color.opacity(0.14),in:RoundedRectangle(cornerRadius:12))
                        VStack(alignment:.leading,spacing:4) {
                            Text((timer.favorite == true ? "★ ":"")+timer.name).font(.body.bold()).lineLimit(1)
                            Text(subtitle(tick.date)).font(.caption).foregroundStyle(dim).lineLimit(1).monospacedDigit()
                        }.frame(maxWidth:.infinity,alignment:.leading)
                    }.contentShape(Rectangle())
                }
                if (!event || done) && !timer.waiting(tick.date) {
                    Button {
                        select()
                        if done { store.reset(timer,restart:!timer.dismissOnFinish) }
                        else { store.change(timer) { $0.toggle(Date()) } }
                    } label: {
                        Image(systemName:done ? (timer.dismissOnFinish ? "checkmark":"arrow.clockwise"):timer.active ? "pause.fill":"play.fill")
                            .font(.subheadline).frame(width:39,height:39).background(ink.opacity(0.05),in:Circle()).frame(width:44,height:44)
                    }.accessibilityLabel(done ? (timer.dismissOnFinish ? "Dismiss":"Restart"):timer.active ? "Pause":timer.started ? "Resume":"Start")
                }
                Menu {
                    if timer.quick == true && timer.favorite != true {
                        Button("Keep in My timers") { store.change(timer) { $0.quick = nil } }
                    }
                    Button(timer.favorite == true ? "Unpin":"Pin to top",systemImage:"star") {
                        store.change(timer) { $0.favorite = $0.favorite != true }
                    }
                    if !timer.started { Button("Edit") { edit(timer) } }
                    if !event {
                        Button("Duplicate") {
                            var copy = timer
                            copy.reset()
                            copy.quick = nil
                            copy.favorite = nil
                            copy.id = UUID()
                            copy.name += " copy"
                            edit(copy)
                        }
                    }
                    Button("Delete",role:.destructive) { store.reset(timer,delete:true) }
                } label: { Image(systemName:"ellipsis").frame(width:40,height:44) }.accessibilityLabel("Timer options")
            }.padding(.leading,12).padding(.trailing,4).padding(.vertical,12).background(selected ? milk:paper)
        }
    }
}


private struct QuickEntryField:View {
    @State private var input = ""
    @FocusState private var focused: Bool
    var autofocus = false
    let run: (QuickEntry)->Void
    func start() {
        guard let entry = QuickEntry(input) else { return }
        input = ""; focused = false; run(entry)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:5) {
            Text("Quick Timer").font(.subheadline.bold())
            HStack {
                TextField("12m or Tea 3m",text:$input).textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Timer name and duration").focused($focused).submitLabel(.go).onSubmit(start)
                Button("Start",action:start).font(.subheadline.bold()).foregroundStyle(sea)
                    .frame(minWidth:68,minHeight:44).background(dialAccent.opacity(0.1),in:Capsule())
                    .disabled(QuickEntry(input) == nil)
            }
            if !input.isEmpty && QuickEntry(input) == nil {
                Text("Try 12m, Tea 3m, or 1h 15m.").font(.caption).foregroundStyle(dim)
            }
        }.onAppear { if autofocus { focused = true } }
    }
}

struct QuickPanel:View {
    @Environment(\.dismiss) var dismiss
    let run:(QuickEntry)->Void
    var body:some View {
        NavigationStack {
            VStack {
                QuickEntryField(autofocus:true) { entry in run(entry); dismiss() }
                Spacer()
            }.padding().navigationTitle("Quick timer").toolbar { Button("Cancel") { dismiss() } }
        }
    }
}

struct TimelinePanel:View {
    @EnvironmentObject var store:Store
    @State private var failed = false
    var body:some View {
        TimelineView(.periodic(from:.now,by:1)) { tick in
            let active = store.data.sessions.filter { !$0.stopwatch && $0.active && !$0.done(tick.date) }
                .sorted { $0.finishDate < $1.finishDate }
            let scheduled = active.filter { $0.cohort != nil && $0.waiting(tick.date) }.sorted { ($0.anchor ?? .distantFuture) < ($1.anchor ?? .distantFuture) }
            let justStarted = active.filter { t in
                guard t.cohort != nil, let anchor = t.anchor else { return false }
                return (0..<15).contains(tick.date.timeIntervalSince(anchor))
            }
            if !justStarted.isEmpty {
                Text("Start "+justStarted.map(\.name).joined(separator:", ")+" now").font(.headline)
                    .frame(maxWidth:.infinity,alignment:.leading)
            }
            if let next = scheduled.first, let start = next.anchor {
                HStack {
                    Text("Next: start "+next.name).font(.subheadline.bold())
                    Spacer()
                    Text(planTime(start,relativeTo:tick.date,use24:store.data.use24)).monospacedDigit()
                }.panel()
            }
            if active.count > 1 {
                DisclosureGroup("Timeline · \(active.count)") {
                    ForEach(active) { t in
                        HStack {
                            Text(t.name)
                            Spacer()
                            VStack(alignment:.trailing,spacing:4) {
                                if let start = t.anchor, t.cohort != nil {
                                    Text("Start "+planTime(start,relativeTo:tick.date,use24:store.data.use24))
                                }
                                Text("Finish "+planTime(t.finishDate,relativeTo:tick.date,use24:store.data.use24))
                            }
                        }.font(.caption).monospacedDigit().padding(.vertical,4)
                        if let token = t.cohort, active.last(where:{$0.cohort == token})?.id == t.id,
                           active.filter({$0.cohort == token}).count > 1 {
                            Menu("Shift finish · "+active.filter({$0.cohort == token}).map(\.name).joined(separator:", ")) {
                                ForEach([-5,-1,1,5,10,15],id:\.self) { minutes in
                                    Button((minutes > 0 ? "+":"")+String(minutes)+" min") {
                                        guard store.data.shift(token,by:Double(minutes*60),now:Date()) else { failed = true; return }
                                        store.persist(); store.refresh(); store.syncActivities()
                                    }
                                }
                            }.foregroundStyle(sea).padding(.vertical,5)
                        }
                    }
                }.panel().alert("Check the group",isPresented:$failed) {
                    Button("OK") {}
                } message:{ Text("Every timer must still be running or scheduled, with enough time left for that change.") }
            }
        }
    }
}
extension Session {
    var finishDate:Date { deadline ?? (anchor ?? Date()).addingTimeInterval(total-bank) }
}
