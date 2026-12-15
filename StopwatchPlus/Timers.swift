import SwiftUI

struct Timers: View {
    @EnvironmentObject var store: Store
    @State private var openTimer:UUID?

    var body: some View {
        let list = store.data.sessions.filter { !$0.stopwatch }
        VStack(spacing:10) {
            if list.isEmpty {
                EmptyToolList(symbol:"timer",title:"No timers",hint:"Tap Add to set a duration and sound.")
            }
            ForEach(list) { timer in
                TimerRow(timer:timer,openTimer:$openTimer).id(timer.id)
                    .movableCard(.timers,timer.id.uuidString)
            }
        }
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
        t.tone = data.quickTone ?? .chime
        t.toggle(now)
        save(t)
        return t.id
    }
}

private extension Session {
    var dismissOnFinish: Bool { deadline != nil || (quick == true && favorite != true) }
}

struct ToneArtwork:View {
    let name:String
    var size:CGFloat = 28
    var body:some View {
        Image(name == "System" ? "WakeSystem":"Tone"+name)
            .renderingMode(.original).resizable().scaledToFit()
            .frame(width:size,height:size)
            .clipShape(RoundedRectangle(cornerRadius:size*0.27,style:.continuous))
            .accessibilityHidden(true)
    }
}

struct ToneChoices:View {
    @Environment(\.calicoColors) private var colors
    @Binding var selection:String
    var choices:[String] = Tone.allCases.map(\.rawValue)
    var columns:Int? = nil
    var body:some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6),count:columns ?? choices.count),spacing:8) {
            ForEach(choices,id:\.self) { item in
                Button { selection = item } label: {
                    VStack(spacing:4) {
                        ToneArtwork(name:item,size:36)
                        Text(item).font(.caption.weight(.medium)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.72)
                    }.frame(maxWidth:.infinity).padding(.vertical,8)
                        .background(paper,in:RoundedRectangle(cornerRadius:14))
                        .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(selection == item ? colors.text:ruleColor,lineWidth:selection == item ? 2:1))
                }.buttonStyle(.plain).accessibilityAddTraits(selection == item ? .isSelected:[])
            }
        }
    }
}

private struct TimerRow:View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.dashboardHeight) private var availableHeight
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store:Store
    let timer:Session
    @Binding var openTimer:UUID?
    private enum Field { case name, sound, duration }
    @State private var draft:Field?
    private var field:Field? {
        get { openTimer == timer.id ? draft:nil }
        nonmutating set {
            draft = newValue
            if newValue != nil { openTimer = timer.id }
            else if openTimer == timer.id { openTimer = nil }
        }
    }
    @State private var name = ""
    @State private var steps:[Phase] = []
    @State private var deleting = false
    @FocusState private var nameFocused:Bool
    private var sound:String {
        timer.soundFile != nil && timer.tone != .silent ? "Custom":timer.tone.rawValue
    }
    private var trimmed:String { name.trimmingCharacters(in:.whitespacesAndNewlines) }
    private var valid:Bool {
        !steps.isEmpty && steps.allSatisfy { (1...8553600).contains($0.seconds) }
    }
    private func saveName() {
        guard !trimmed.isEmpty else { return }
        let newName = trimmed
        store.change(timer) { $0.name = newName }
        field = nil
    }
    private var editName:some View {
        HStack(spacing:8) {
            TextField("Timer name",text:$name).textFieldStyle(.roundedBorder)
                .focused($nameFocused).submitLabel(.done).onSubmit(saveName)
                .onAppear { nameFocused = true }
            Button("Cancel") { field = nil }.frame(minHeight:44)
            Button("Done",action:saveName).foregroundStyle(colors.text).disabled(trimmed.isEmpty).frame(minHeight:44)
        }
    }
    private var titleButton:some View {
        Button {
            name = timer.name
            field = .name
        } label: {
            Text(timer.name).font(.headline).lineLimit(2).minimumScaleFactor(0.85)
                .multilineTextAlignment(.leading).frame(minWidth:44,minHeight:44,alignment:.leading)
                .contentShape(Rectangle())
        }.accessibilityHint("Edit timer name")
    }
    private var soundButton:some View {
        Button { field = field == .sound ? nil:.sound } label: {
            HStack(spacing:5) {
                Image(systemName:timer.tone == .silent ? "speaker.slash":"speaker.wave.2")
                    .font(.caption.weight(.semibold)).accessibilityHidden(true)
                Text(sound).font(.footnote.weight(.medium)).lineLimit(1)
                Image(systemName:field == .sound ? "chevron.up":"chevron.down")
                    .font(.system(size:9,weight:.bold)).accessibilityHidden(true)
            }.foregroundStyle(colors.text)
                .frame(minWidth:90,minHeight:44).contentShape(Rectangle())
        }.fixedSize(horizontal:true,vertical:false)
            .accessibilityLabel("Timer sound for "+timer.name)
            .accessibilityValue(sound + (field == .sound ? ", expanded":", collapsed"))
    }
    private var durationControls:some View {
        VStack(spacing:10) {
            ForEach($steps) { $step in
                if timer.count > 1 { Text(step.name).font(.subheadline) }
                HStack(spacing:8) {
                    DurationPart(seconds:$step.seconds,unit:3600,limit:2376,label:"Hours")
                    DurationPart(seconds:$step.seconds,unit:60,limit:59,label:"Minutes")
                    DurationPart(seconds:$step.seconds,unit:1,limit:59,label:"Seconds")
                }
            }
            if timer.count > 1 { Text("\(timer.rounds) rounds").font(.caption).foregroundStyle(dim) }
            HStack {
                Button("Delete",role:.destructive) { deleting = true }.frame(minHeight:44)
                Spacer()
                Button("Cancel") { field = nil }.frame(minHeight:44)
                Button("Done") {
                    let revised = steps
                    store.change(timer) { current in
                        guard !current.started else { return }
                        current.steps = revised
                        current.quick = nil
                    }
                    field = nil
                }.foregroundStyle(colors.text).disabled(!valid).frame(minWidth:54,minHeight:44)
            }
        }
    }
    private var resetButton:some View {
        Button(timer.dismissOnFinish ? "Dismiss":"Reset") {
            field = nil
            store.reset(timer)
        }.foregroundStyle(colors.text).frame(minWidth:52,minHeight:44)
    }
    @ViewBuilder private func durationButton(_ value:Double, overtime:Bool) -> some View {
        let time = Text((overtime ? "+":"")+display(value)).digits(37,minimum:0.32)
            .foregroundStyle(timer.active ? colors.text:ink)
            .frame(maxWidth:.infinity,minHeight:44,alignment:.leading).contentShape(Rectangle())
        if timer.started || field == .name { time }
        else {
            Button {
                steps = timer.steps
                field = .duration
            } label: { time }
                .accessibilityHint("Edit duration")
        }
    }
    @ViewBuilder private func primaryAction(_ title:String, waiting:Bool, done:Bool) -> some View {
        if waiting || (timer.deadline != nil && !done) {
            Button("Cancel") { store.reset(timer) }.frame(minHeight:44)
        } else {
            Button {
                if field == .name { saveName() }
                field = nil
                if done { store.reset(timer,restart:!timer.dismissOnFinish) }
                else { store.change(timer) { $0.toggle(Date()) } }
            } label: {
                HStack(spacing:6) {
                    if title != "Dismiss" {
                        Image(systemName:title == "Pause" ? "pause.fill":"play.fill")
                            .font(.caption.bold()).accessibilityHidden(true)
                    }
                    Text(title).lineLimit(1)
                }.padding(.horizontal,13).frame(minWidth:90,minHeight:44).fixedSize(horizontal:true,vertical:false)
            }.buttonStyle(SessionButtonStyle(radius:14))
                .disabled(field == .name && trimmed.isEmpty)
        }
    }
    private func controls(_ now:Date) -> some View {
        let pos = timer.position(now)
        let done = timer.done(now) || pos.index >= timer.count
        let waiting = timer.waiting(now)
        let overtime = done && timer.overtime
        let value = overtime ? floor(timer.elapsed(now)-timer.total) : (timer.started ? pos.left:timer.total)
        let title = done ? (timer.dismissOnFinish ? "Dismiss":"Restart"):timer.active ? "Pause":timer.started ? "Resume":"Start"
        return VStack(alignment:.leading,spacing:4) {
            if typeSize >= .xxLarge {
                if field != .name { titleButton }
                durationButton(value,overtime:overtime)
                ViewThatFits(in:.horizontal) {
                    HStack {
                        if field != .name { soundButton }
                        Spacer(minLength:12)
                        primaryAction(title,waiting:waiting,done:done)
                    }
                    VStack(alignment:.leading,spacing:4) {
                        if field != .name { soundButton }
                        primaryAction(title,waiting:waiting,done:done)
                    }
                }
            } else {
                Grid(alignment:.leading,horizontalSpacing:12,verticalSpacing:0) {
                    if field != .name {
                        GridRow {
                            titleButton
                            soundButton
                        }
                    }
                    GridRow {
                        durationButton(value,overtime:overtime)
                        primaryAction(title,waiting:waiting,done:done)
                            .gridColumnAlignment(.center)
                    }
                }
            }
            if timer.started && !done && !waiting {
                ProgressView(value:timer.progress(at:now)).tint(colors.accent)
                    .accessibilityLabel("Timer progress").padding(.vertical,3)
            }
            if waiting, let start = timer.anchor {
                Text("Starts in "+display(start.timeIntervalSince(now))).font(.caption)
            } else if done {
                Text("Finished").font(.caption)
            } else if let end = timer.deadline {
                Text(end.formatted(date:.abbreviated,time:.shortened)).font(.caption)
            } else if timer.count > 1 {
                let summary = timer.steps.map { display(Double($0.seconds)) }.joined(separator:" / ")
                let state = timer.active ? "" : "Paused · "
                Text(timer.started ? state+"\(timer.phase(pos.index).name) · Round \(pos.index/timer.strideCount+1) of \(timer.rounds)" : "\(timer.rounds) rounds · "+summary)
                    .font(.caption).foregroundStyle(dim)
            } else if timer.started {
                HStack {
                    if let end = timer.finishTime(at:now) {
                        let day = Calendar.current.isDate(end,inSameDayAs:now) ? "" : end.formatted(date:.abbreviated,time:.omitted)+" · "
                        Text("Ends "+day+clockText(end,.current,store.data.use24)).font(.caption).foregroundStyle(dim)
                    } else { Text("Paused").font(.caption).foregroundStyle(dim) }
                    Spacer()
                    resetButton
                }
            }
            if timer.started && timer.deadline == nil && !waiting && (done || timer.count > 1) && !(done && timer.dismissOnFinish) {
                HStack {
                    resetButton
                    Spacer()
                    if timer.count > 1 && !done {
                        Button("Skip phase") { store.change(timer) { $0.adjust(0,at:Date(),skip:true) } }.frame(minHeight:44)
                    }
                }
            }
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            if field == .name { editName }
            if field == .duration && !timer.started {
                Text(timer.name).font(.headline).lineLimit(2)
                durationControls
            } else {
                TimelineView(.periodic(from:.now,by:1)) { tick in controls(tick.date) }
            }
            if field == .sound {
                Divider()
                ToneChoices(selection:Binding(get:{sound},set:{ choice in
                    if let tone = Tone(rawValue:choice) {
                        store.change(timer) { $0.soundFile = nil; $0.tone = tone }
                    }
                    field = nil
                }),columns:typeSize >= .xxLarge ? 2:nil)
            }
        }.font(.subheadline.weight(.semibold)).buttonStyle(.plain).tint(colors.text)
            .padding(.bottom,field == .name || field == .duration ? 0:7)
            .panel(vertical:field == .name || field == .duration ? 12:(availableHeight < 650 ? 3:6))
            .onDisappear { if field == .sound { field = nil } }
            .onChange(of:timer.started) { _,started in if started && draft == .duration { field = nil } }
            .contextMenu {
                Button("Full screen") { store.expanded = DisplayTarget(session:timer.id) }
                if !timer.started { Button("Delete timer",role:.destructive) { deleting = true } }
            }
            .confirmationDialog("Delete timer?",isPresented:$deleting) {
                Button("Delete timer",role:.destructive) {
                    guard let current = store.data.sessions.first(where:{ $0.id == timer.id }), !current.started else { return }
                    store.reset(current,delete:true)
                }
            }
    }
}

extension Store {
    @discardableResult func repeatTimer() -> UUID? {
        reconcile()
        guard var timer = data.lastTimer, timer.deadline == nil, !timer.stopwatch else { return nil }
        timer.reset()
        timer.id = UUID()
        timer.quick = true
        timer.favorite = nil
        timer.toggle(Date())
        save(timer)
        return timer.id
    }
}


