import AlarmKit
import AVFoundation
import SwiftUI
import UIKit

struct Wake: Identifiable, Codable {
    var id = UUID()
    var name = "Alarm"
    var hour = 7
    var minute = 0
    var weekdays: Set<Int> = []
    var enabled = true
    var snooze:Int?
    var sleepMinutes:Int?
    var sound:Tone?
    func next(_ now:Date, calendar:Calendar = .current) -> Date? {
        guard enabled else { return nil }
        var date = now
        for _ in 0..<8 {
            guard let t = calendar.nextDate(after:date,matching:DateComponents(hour:hour,minute:minute,second:0),matchingPolicy:.nextTime) else { return nil }
            if weekdays.isEmpty || weekdays.contains((calendar.component(.weekday,from:t)+5)%7) { return t }
            date = t
        }
        return nil
    }

    static let days: [Locale.Weekday] = [.monday,.tuesday,.wednesday,.thursday,.friday,.saturday,.sunday]
    static let labels = ["Mon","Tue","Wed","Thu","Fri","Sat","Sun"]
    var schedule: Alarm.Schedule {
        let time = Alarm.Schedule.Relative.Time(hour:hour,minute:minute)
        let days = Self.days.indices.filter { weekdays.contains($0) }.map { Self.days[$0] }
        return .relative(.init(time:time,repeats:days.isEmpty ? .never:.weekly(days)))
    }
    var summary: String {
        if weekdays.isEmpty { return "Once" }
        if weekdays.count == 7 { return "Every day" }
        if weekdays == Set(0...4) { return "Weekdays" }
        return Self.labels.indices.filter { weekdays.contains($0) }.map { Self.labels[$0] }.joined(separator:", ")
    }
    var date: Date {
        Calendar.current.date(from:DateComponents(year:2001,month:1,day:15,hour:hour,minute:minute)) ?? Date()
    }
}

enum WakeSound:String,Codable,CaseIterable {
    case ocean = "Ocean Waves", beach = "Beach", jungle = "Jungle Dawn", rain = "Soft Rain", birds = "Forest Birds", system = "System"
    var filename:String? {
        guard self != .system else { return nil }
        return rawValue.replacingOccurrences(of:" ",with:"") + ".wav"
    }
}

private struct WakePlayer:View {
    let file:String
    @State private var player:AVAudioPlayer?
    @State private var failed = false
    @Environment(\.scenePhase) private var phase

    private func stop() {
        player?.stop()
        player = nil
    }
    var body:some View {
        Button {
            if player != nil { stop(); return }
            do {
                guard let url = Bundle.main.url(forResource:file,withExtension:nil) else { throw CocoaError(.fileNoSuchFile) }
                let audio = try AVAudioPlayer(contentsOf:url)
                guard audio.play() else { throw CocoaError(.fileReadUnknown) }
                player = audio
            } catch { failed = true }
        } label: {
            Image(systemName:player == nil ? "play.fill":"stop.fill")
                .frame(width:44,height:44).foregroundStyle(sea)
                .background(dialAccent.opacity(0.14),in:Circle())
        }.accessibilityLabel(player == nil ? "Preview wake-up sound":"Stop preview")
            .task(id:player != nil) {
                guard let audio = player else { return }
                while !Task.isCancelled && audio.isPlaying {
                    do { try await Task.sleep(for:.milliseconds(200)) } catch { return }
                }
                if audio === player { stop() }
            }
            .onChange(of:phase) { _,value in if value != .active { stop() } }
            .onDisappear { stop() }
            .alert("Unable to preview this sound",isPresented:$failed) { Button("OK") {} }
    }
}


struct SleepPlan:Codable {
    var sound:WakeSound = .ocean
    var filename:String? { sound.filename }

    var wake = Wake(name:"Wake up",enabled:false)
}

extension Ledger {
    var allAlarms:[Wake] { (alarms ?? []) + (sleepPlan.map { [$0.wake] } ?? []) }
}

private struct SleepCard:View {
    @EnvironmentObject var store:Store
    @State private var initial = SleepPlan()
    private var plan:SleepPlan { store.data.sleepPlan ?? initial }

    private func save(_ change:(inout SleepPlan)->Void) {
        guard !store.alarmBusy else { return }
        var updated = plan
        change(&updated)
        let old = plan.wake
        if old.enabled != updated.wake.enabled ||
            (old.enabled && (plan.filename != updated.filename || old.hour != updated.wake.hour || old.minute != updated.wake.minute)) {
            Task { _ = await store.applyAlarm(updated.wake,sleep:updated) }
        } else {
            store.data.sleepPlan = updated
            store.persist()
        }
    }

    private var soundOptions:some View {
        HStack(spacing:6) {
            Text("Wake-up sound").font(.subheadline).layoutPriority(1)
            Spacer(minLength:0)
            Picker("Wake-up sound",selection:Binding(get:{plan.sound},set:{ sound in
                save { $0.sound = sound }
            })) {
                ForEach(WakeSound.allCases,id:\.self) { sound in
                    Text(sound.rawValue).tag(sound)
                }
            }.labelsHidden().pickerStyle(.menu).tint(sea).font(.subheadline.weight(.semibold))
            if let file = plan.filename { WakePlayer(file:file).id(file) }
        }.frame(minHeight:44)
    }

    @State private var editing = false
    @State private var selectedTime = Date()

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Button {
                    selectedTime = plan.wake.date
                    editing = true
                } label: {
                    VStack(alignment:.leading,spacing:4) {
                        Text(clockText(plan.wake.date,.current,store.data.use24)).digits(37)
                        Text("Sleep").font(.headline)
                        if plan.wake.enabled {
                            TimelineView(.periodic(from:.now,by:30)) { tick in
                                if let date = plan.wake.next(tick.date) {
                                    let minutes = max(1,Int(ceil(date.timeIntervalSince(tick.date)/60)))
                                    let hours = minutes >= 60 ? String(minutes/60)+"h ":""
                                    Text("Rings in "+hours+String(minutes%60)+"m")
                                }
                            }.font(.caption).foregroundStyle(dim)
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                }.accessibilityHint("Change wake-up time")
                Toggle("Sleep alarm",isOn:Binding(get:{plan.wake.enabled},set:{on in
                    save { $0.wake.enabled = on }
                })).labelsHidden().toggleStyle(.switch).tint(dialAccent)
                    .accessibilityHint("Rings once, then turns off")
            }
            Divider()
            soundOptions
        }.panel().disabled(store.alarmBusy)
            .sheet(isPresented:$editing) {
                NavigationStack {
                    DatePicker("Wake-up time",selection:$selectedTime,displayedComponents:.hourAndMinute)
                        .datePickerStyle(.wheel).labelsHidden()
                        .navigationTitle("Wake-up time").navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement:.cancellationAction) {
                                Button("Cancel") { editing = false }
                            }
                            ToolbarItem(placement:.confirmationAction) {
                                Button("Done") {
                                    let time = Calendar.current.dateComponents([.hour,.minute],from:selectedTime)
                                    save {
                                        $0.wake.hour = time.hour ?? 7
                                        $0.wake.minute = time.minute ?? 0
                                    }
                                    editing = false
                                }
                            }
                        }
                }.presentationDetents([.height(320)])
            }
    }
}


private struct WakeMetadata: AlarmMetadata { }

extension Store {
    func synchronizeAlarms() {
        let stored = data.alarms ?? []
        guard !alarmBusy, !stored.isEmpty || data.sleepPlan?.wake.enabled == true else { return }
        let manager = AlarmManager.shared
        guard manager.authorizationState == .authorized else {
            alarmMessage = "Alarms need permission. Check Calico Clock in iOS Settings."
            return
        }
        do {
            let ids = Set(try manager.alarms.map(\.id))
            var updated = stored
            for i in updated.indices { updated[i].enabled = ids.contains(updated[i].id) }
            if var plan = data.sleepPlan, plan.wake.enabled != ids.contains(plan.wake.id) {
                plan.wake.enabled = ids.contains(plan.wake.id)
                data.sleepPlan = plan
                persist()
            }
            if updated.map(\.enabled) != stored.map(\.enabled) {
                data.alarms = updated
                persist()
            }
            alarmMessage = nil
        } catch { alarmMessage = "Unable to check alarm status. Try again." }
    }

    func applyAlarm(_ item:Wake, delete:Bool = false, sleep:SleepPlan? = nil) async -> Bool {
        guard !alarmBusy else { return false }
        guard !storageError else { alarmMessage = "Cannot save alarms while device storage is unavailable."; return false }
        alarmBusy = true
        defer { alarmBusy = false }
        let manager = AlarmManager.shared
        do {
            if !delete && item.enabled {
                let authorization = try await manager.requestAuthorization()
                guard authorization == .authorized else {
                    alarmMessage = "Allow alarms for Calico Clock in iOS Settings to turn this alarm on."
                    return false
                }
                let title: LocalizedStringResource = "\(item.name)"
                let delay = item.snooze ?? 0
                let alert = delay == 0 ? AlarmPresentation.Alert(title:title):
                    AlarmPresentation.Alert(title:title,secondaryButton:AlarmButton(text:"Snooze",textColor:.white,systemImageName:"zzz"),secondaryButtonBehavior:.countdown)
                let attributes = AlarmAttributes(presentation:AlarmPresentation(alert:alert),
                                                 metadata:WakeMetadata(),tintColor:actionFill)
                let filename:String?
                if let sleep {
                    filename = sleep.filename
                    if let filename, Bundle.main.url(forResource:filename,withExtension:nil) == nil {
                        alarmMessage = "This wake-up sound is missing. Choose System or another sound."
                        return false
                    }
                } else {
                    filename = item.sound.map { $0.rawValue+".wav" }
                }
                let config = AlarmManager.AlarmConfiguration<WakeMetadata>(
                    countdownDuration:delay > 0 ? .init(preAlert:nil,postAlert:Double(delay*60)):nil,
                    schedule:item.schedule,attributes:attributes,
                    sound:filename.map { .named($0) } ?? .default)
                _ = try await manager.schedule(id:item.id,configuration:config)
            } else if manager.authorizationState == .authorized {
                if try manager.alarms.contains(where:{$0.id == item.id}) {
                    try manager.cancel(id:item.id)
                }
            }
            if let sleep {
                data.sleepPlan = sleep
            } else {
                var rows = data.alarms ?? []
                rows.removeAll { $0.id == item.id }
                if !delete { rows.append(item) }
                data.alarms = rows.sorted { $0.hour*60+$0.minute < $1.hour*60+$1.minute }
            }
            persist()
            alarmMessage = nil
            pulse()
            return true
        } catch {
            alarmMessage = "The alarm change could not be confirmed. Check permissions and try again."
            return false
        }
    }
}

struct Alarms: View {
    @EnvironmentObject var store:Store
    @Binding var sheet:Sheet?
    @State private var pending:Wake?
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            SleepCard()
            if let error = store.alarmMessage {
                Text(error).font(.subheadline)
                Button("Open iOS Settings") {
                    if let url = URL(string:UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }.foregroundStyle(sea)
            }
            HStack {
                Text("My Alarms").font(.title3.bold())
                Spacer()
                Button { sheet = .alarm(Wake()) } label: {
                    Label("Add alarm",systemImage:"plus").font(.subheadline.bold())
                        .frame(minHeight:44)
                }.foregroundStyle(sea)
            }
            ForEach(store.data.alarms ?? []) { alarm in
                HStack {
                    Button { sheet = .alarm(alarm) } label: {
                        VStack(alignment:.leading,spacing:4) {
                            Text(clockText(alarm.date,.current,store.data.use24)).digits(37)
                            Text(alarm.name).font(.headline).lineLimit(1)
                            TimelineView(.periodic(from:.now,by:30)) { tick in
                                if let next = alarm.next(tick.date) {
                                    let minutes = max(1,Int(ceil(next.timeIntervalSince(tick.date)/60)))
                                    Text(alarm.summary+" · In "+String(minutes/60)+"h "+String(minutes%60)+"m")
                                } else { Text(alarm.summary) }
                            }.font(.caption).foregroundStyle(dim)
                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }
                    Toggle(alarm.name,isOn:Binding(get:{alarm.enabled},set:{ new in
                        var copy = alarm
                        copy.enabled = new
                        if !new && !alarm.weekdays.isEmpty && store.data.confirmOff == true { pending = copy }
                        else { Task { _ = await store.applyAlarm(copy) } }
                    })).labelsHidden().toggleStyle(.switch).tint(dialAccent)
                }.panel().disabled(store.alarmBusy)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
            .confirmationDialog("Turn off repeating alarm?",isPresented:Binding(get:{pending != nil},set:{if !$0 { pending = nil }}),presenting:pending) { item in
                Button("Turn off "+item.name,role:.destructive) { Task { _ = await store.applyAlarm(item) } }
            }
    }
}

struct AlarmEditor:View {
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    @State var draft:Wake
    @State private var confirm = false
    @State private var disable = false
    var time: Binding<Date> {
        Binding(get:{ draft.date },set:{ value in
            draft.hour = Calendar.current.component(.hour,from:value)
            draft.minute = Calendar.current.component(.minute,from:value)
        })
    }
    var body:some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Time",selection:time,displayedComponents:.hourAndMinute).datePickerStyle(.wheel).labelsHidden()
                    TextField("Alarm label",text:$draft.name)
                    if store.data.alarms?.contains(where:{$0.id == draft.id}) == true { Toggle("Enabled",isOn:$draft.enabled).tint(dialAccent) }
                }
                Section {
                    DisclosureGroup("Repeat · "+draft.summary) {
                    HStack {
                        Button("Once") { draft.weekdays = [] }
                        Spacer()
                        Button("Weekdays") { draft.weekdays = Set(0...4) }
                        Spacer()
                        Button("Daily") { draft.weekdays = Set(0...6) }
                    }.buttonStyle(.borderless)
                    ForEach(Wake.labels.indices,id:\.self) { i in
                        Toggle(Wake.labels[i],isOn:Binding(get:{ draft.weekdays.contains(i) },set:{ on in
                            if on { draft.weekdays.insert(i) } else { draft.weekdays.remove(i) }
                        })).tint(dialAccent)
                    }
                    }
                    DisclosureGroup("Sound and snooze") {
                    Picker("Sound",selection:$draft.sound) {
                        Text("System").tag(Optional<Tone>.none)
                        ForEach([Tone.bell,.pulse,.chime],id:\.self) { tone in Text(tone.rawValue).tag(Optional(tone)) }
                    }
                    Stepper((draft.snooze ?? 0) == 0 ? "Snooze off":"Snooze · \(draft.snooze ?? 0) min",
                            value:Binding(get:{draft.snooze ?? 0},set:{draft.snooze = $0}),in:0...30)
                }
                }
                if store.data.alarms?.contains(where:{$0.id == draft.id}) == true {
                    Button("Delete alarm",role:.destructive) { confirm = true }
                }
                if let error = store.alarmMessage { Text(error).foregroundStyle(.red) }
            }
            .disabled(store.alarmBusy)
            .interactiveDismissDisabled(store.alarmBusy)
            .navigationTitle("Alarm").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() }.disabled(store.alarmBusy) }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Save") {
                        if store.data.confirmOff == true && !draft.enabled &&
                            store.data.alarms?.contains(where:{ $0.id == draft.id && $0.enabled && !$0.weekdays.isEmpty }) == true {
                            disable = true
                        } else { submit(false) }
                    }.disabled(store.alarmBusy || draft.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }
            .confirmationDialog("Turn off repeating alarm?",isPresented:$disable) {
                Button("Turn off",role:.destructive) { submit(false) }
            }
            .confirmationDialog("Delete this alarm?",isPresented:$confirm) {
                Button("Delete alarm",role:.destructive) { submit(true) }
            }
        }
    }
    func submit(_ delete:Bool) {
        Task { if await store.applyAlarm(draft,delete:delete) { dismiss() } }
    }
}


