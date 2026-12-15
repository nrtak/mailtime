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
    var sound:WakeSound?
    var alarmSound:WakeSound { sound ?? .system }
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
    static func countdown(to date:Date, from now:Date) -> String {
        let minutes = max(1,Int(ceil(date.timeIntervalSince(now)/60)))
        let hours = minutes/60
        if hours == 0 { return "\(minutes)m" }
        if minutes%60 == 0 { return "\(hours)h" }
        return "\(hours)h \(minutes%60)m"
    }
    var summary: String {
        if weekdays == [5,6] { return "Weekends" }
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
    case system = "System", classic = "Classic", chime = "Chime"
    case pulse = "Pulse", bell = "Bell", sunrise = "Sunrise"
    var filename:String? { self == .system ? nil:"Alarm" + rawValue + ".wav" }

    init(from decoder:Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = WakeSound(rawValue:value) ?? .system
    }
}

private struct WakePlayer:View {
    @Environment(\.calicoColors) private var colors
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
                .frame(width:44,height:44).foregroundStyle(colors.text)
                .background(colors.accent.opacity(0.14),in:Circle())
        }.accessibilityLabel(player == nil ? "Preview alarm sound":"Stop preview")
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


private struct AlarmSounds:View {
    let title:String
    @Binding var sound:WakeSound
    var body:some View {
        VStack(spacing:6) {
            HStack(spacing:8) {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer(minLength:0)
                if let file = sound.filename { WakePlayer(file:file).id(file) }
            }.frame(minHeight:44)
            ToneChoices(selection:Binding(get:{ sound.rawValue },set:{ name in
                if let choice = WakeSound(rawValue:name), choice != sound { sound = choice }
            }),choices:WakeSound.allCases.map(\.rawValue),columns:3)
        }.buttonStyle(.plain)
    }
}

struct SleepPlan:Codable {
    var sound:WakeSound = .system
    var filename:String? { sound.filename }
    var wake = Wake(name:"Wake up",enabled:false)
    var needsSoundUpdate:Bool?

    init() {}

    private enum CodingKeys:String,CodingKey { case sound, wake, needsSoundUpdate }
    init(from decoder:Decoder) throws {
        let values = try decoder.container(keyedBy:CodingKeys.self)
        wake = try values.decode(Wake.self,forKey:.wake)
        let raw = try values.decodeIfPresent(String.self,forKey:.sound)
        let selected = raw.flatMap { WakeSound(rawValue:$0) }
        sound = selected ?? .system
        let pending = try values.decodeIfPresent(Bool.self,forKey:.needsSoundUpdate)
        needsSoundUpdate = wake.enabled && (selected == nil || pending == true) ? true:nil
    }
}

extension Ledger {
    var allAlarms:[Wake] { (alarms ?? []) + (sleepPlan.map { [$0.wake] } ?? []) }
}

private struct SleepCard:View {
    @Environment(\.calicoColors) private var colors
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

    @State private var choosingSound = false
    @State private var editing = false
    @State private var selectedTime = Date()

    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:8) {
                Button {
                    selectedTime = plan.wake.date
                    editing = true
                } label: {
                    VStack(alignment:.leading,spacing:4) {
                        Label("Sleep",systemImage:"moon.fill").font(.headline).foregroundStyle(colors.text)
                        Text(clockText(plan.wake.date,.current,store.data.use24)).digits(37)
                        if plan.wake.enabled && AlarmManager.shared.authorizationState == .authorized {
                            TimelineView(.periodic(from:.now,by:30)) { tick in
                                if let date = plan.wake.next(tick.date) {
                                    Text("Rings in "+Wake.countdown(to:date,from:tick.date))
                                }
                            }.font(.caption).foregroundStyle(dim)
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                }.accessibilityHint("Change wake-up time")
                Button { choosingSound.toggle() } label: {
                    Image(systemName:"slider.horizontal.3").font(.title3.weight(.medium))
                        .foregroundStyle(choosingSound ? colors.text:ink)
                        .frame(width:44,height:44).contentShape(Rectangle())
                        .background(colors.accent.opacity(choosingSound ? 0.14:0),in:Circle())
                }.buttonStyle(.plain).accessibilityLabel("Wake-up sound settings")
                    .accessibilityValue(plan.sound.rawValue + (choosingSound ? ", expanded":", collapsed"))
                Toggle("Sleep alarm",isOn:Binding(get:{plan.wake.enabled},set:{on in
                    save { $0.wake.enabled = on }
                })).labelsHidden().toggleStyle(.switch).tint(colors.switchTint)
                    .accessibilityHint("Rings once, then turns off")
            }
            if choosingSound {
                Divider()
                AlarmSounds(title:"Wake-up sound",sound:Binding(get:{ plan.sound },set:{ choice in
                    save { $0.sound = choice }
                }))
            }
        }.panel(vertical:12).disabled(store.alarmBusy)
            .onDisappear { choosingSound = false }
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
    private var permissionWarning:String? {
        let enabled = data.sleepPlan?.wake.enabled == true || data.alarms?.contains(where:{ $0.enabled }) == true
        guard enabled && AlarmManager.shared.authorizationState != .authorized else { return nil }
        return "Alarms are blocked. Allow alarms for Calico Clock in iOS Settings."
    }
    func synchronizeAlarms() {
        let stored = data.alarms ?? []
        guard !alarmBusy, !stored.isEmpty || data.sleepPlan?.wake.enabled == true else { return }
        let manager = AlarmManager.shared
        guard manager.authorizationState == .authorized else {
            alarmMessage = permissionWarning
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

    // Only replace an existing pending wake-up. Never re-arm a dismissed alarm.
    func updateLegacyWakeSound() async {
        guard !alarmBusy, let plan = data.sleepPlan, plan.needsSoundUpdate == true,
              plan.wake.enabled, AlarmManager.shared.authorizationState == .authorized,
              let pending = try? AlarmManager.shared.alarms,
              pending.contains(where:{ $0.id == plan.wake.id && $0.state == .scheduled }) else { return }
        _ = await applyAlarm(plan.wake,sleep:plan,updatingSound:true)
    }

    func applyAlarm(_ item:Wake, delete:Bool = false, sleep:SleepPlan? = nil, updatingSound:Bool = false) async -> Bool {
        guard !alarmBusy else { return false }
        guard !storageError else { alarmMessage = "Cannot save alarms while device storage is unavailable."; return false }
        alarmBusy = true
        defer { alarmBusy = false }
        let manager = AlarmManager.shared
        let previous = sleep == nil ? data.alarms?.first(where:{ $0.id == item.id }):data.sleepPlan?.wake
        var nextRing:Date?
        do {
            if !delete && item.enabled {
                if !updatingSound { _ = try await manager.requestAuthorization() }
                guard manager.authorizationState == .authorized else {
                    alarmMessage = "Allow alarms for Calico Clock in iOS Settings to turn this alarm on."
                    return false
                }
                let title: LocalizedStringResource = "\(item.name)"
                let delay = item.snooze ?? 0
                let alert = delay == 0 ? AlarmPresentation.Alert(title:title):
                    AlarmPresentation.Alert(title:title,secondaryButton:AlarmButton(text:"Snooze",textColor:.white,systemImageName:"zzz"),secondaryButtonBehavior:.countdown)
                let attributes = AlarmAttributes(presentation:AlarmPresentation(alert:alert),
                                                 metadata:WakeMetadata(),tintColor:CalicoColors.named(data.accentName).accent)
                let filename = (sleep?.sound ?? item.alarmSound).filename
                if let filename, Bundle.main.url(forResource:filename,withExtension:nil) == nil {
                    alarmMessage = "This alarm sound is missing. Choose System or another sound."
                    return false
                }
                let config = AlarmManager.AlarmConfiguration<WakeMetadata>(
                    countdownDuration:delay > 0 ? .init(preAlert:nil,postAlert:Double(delay*60)):nil,
                    schedule:item.schedule,attributes:attributes,
                    sound:filename.map { .named($0) } ?? .default)
                nextRing = item.next(Date())
                _ = try await manager.schedule(id:item.id,configuration:config)
            } else if manager.authorizationState == .authorized {
                if try manager.alarms.contains(where:{$0.id == item.id}) {
                    try manager.cancel(id:item.id)
                }
            }
            if var sleep {
                sleep.needsSoundUpdate = nil
                data.sleepPlan = sleep
            } else {
                var rows = data.alarms ?? []
                if let i = rows.firstIndex(where:{ $0.id == item.id }) {
                    if delete {
                        let removed = rows.remove(at:i)
                        rememberDeletion("Alarm deleted",.alarm(removed,i,removed.next(Date())))
                    } else { rows[i] = item }
                } else if !delete {
                    rows.append(item)
                }
                data.alarms = rows
            }
            persist()
            alarmMessage = permissionWarning
            if delete || !item.enabled {
                if confirmation?.source == item.id { confirmation = nil }
            } else if !updatingSound, let nextRing,
                      previous?.enabled != true || previous?.hour != item.hour ||
                      previous?.minute != item.minute || previous?.weekdays != item.weekdays {
                confirmTime(RingConfirmation(source:item.id,page:.alarms,date:nextRing,
                    title:sleep == nil ? "Alarm rings":"Wake-up alarm rings"))
            }
            if !updatingSound { pulse() }
            return true
        } catch {
            alarmMessage = "The alarm change could not be confirmed. Check permissions and try again."
            return false
        }
    }
}

struct Alarms: View {
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store:Store
    @Binding var sheet:Sheet?
    @State private var pending:Wake?
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            SleepCard()
            if let error = store.alarmMessage {
                Text(error).font(.subheadline)
                Button("Open iOS Settings") {
                    if let url = URL(string:UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }.foregroundStyle(colors.text)
            }
            if store.data.alarms?.isEmpty == false {
                Text("My alarms").font(.subheadline.weight(.semibold)).foregroundStyle(dim)
                    .padding(.top,4).accessibilityAddTraits(.isHeader)
            } else {
                EmptyToolList(symbol:"alarm",title:"No other alarms",hint:"Tap Add to set a one-time or repeating alarm.")
            }
            ForEach(store.data.alarms ?? []) { alarm in
                HStack {
                    Button { sheet = .alarm(alarm) } label: {
                        VStack(alignment:.leading,spacing:4) {
                            Text(alarm.name).font(.headline).lineLimit(1)
                            Text(clockText(alarm.date,.current,store.data.use24)).digits(37)
                                .foregroundStyle(alarm.enabled ? ink:dim)
                            TimelineView(.periodic(from:.now,by:30)) { tick in
                                if AlarmManager.shared.authorizationState == .authorized, let next = alarm.next(tick.date) {
                                    Text(alarm.summary+" · In "+Wake.countdown(to:next,from:tick.date))
                                } else { Text(alarm.summary) }
                            }.font(.caption).foregroundStyle(dim)
                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }
                    Toggle(alarm.name,isOn:Binding(get:{alarm.enabled},set:{ new in
                        var copy = alarm
                        copy.enabled = new
                        if !new && !alarm.weekdays.isEmpty && store.data.confirmOff == true { pending = copy }
                        else { Task { _ = await store.applyAlarm(copy) } }
                    })).labelsHidden().toggleStyle(.switch).tint(colors.switchTint)
                }.panel(vertical:10).movableCard(.alarms,alarm.id.uuidString).disabled(store.alarmBusy)
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
            .confirmationDialog("Turn off repeating alarm?",isPresented:Binding(get:{pending != nil},set:{if !$0 { pending = nil }}),presenting:pending) { item in
                Button("Turn off "+item.name,role:.destructive) { Task { _ = await store.applyAlarm(item) } }
            }
    }
}

struct AlarmEditor:View {
    @Environment(\.calicoColors) private var colors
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
    private func weekdayButton(_ i:Int) -> some View {
        let selected = draft.weekdays.contains(i)
        let foreground:Color = selected ? colors.label:ink
        let background:Color = selected ? colors.button:milk
        return Button {
            if selected { draft.weekdays.remove(i) } else { draft.weekdays.insert(i) }
        } label: {
            Text(Wake.labels[i]).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.68)
                .foregroundStyle(foreground)
                .frame(maxWidth:.infinity,minHeight:44)
                .background(background,in:RoundedRectangle(cornerRadius:10))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
    }
    var body:some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Time",selection:time,displayedComponents:.hourAndMinute).datePickerStyle(.wheel).labelsHidden()
                    TextField("Alarm label",text:$draft.name)
                    if store.data.alarms?.contains(where:{$0.id == draft.id}) == true { Toggle("Enabled",isOn:$draft.enabled).tint(colors.switchTint) }
                }
                Section {
                    VStack(alignment:.leading,spacing:6) {
                        HStack {
                            Text("Repeat").font(.subheadline.bold())
                            Spacer()
                            Text(draft.summary).font(.caption).foregroundStyle(dim)
                        }
                        HStack(spacing:3) {
                            ForEach(Wake.labels.indices,id:\.self) { i in weekdayButton(i) }
                        }
                        HStack {
                            Button("Once") { draft.weekdays = [] }
                            Spacer()
                            Button("Weekdays") { draft.weekdays = Set(0...4) }
                            Spacer()
                            Button("Daily") { draft.weekdays = Set(0...6) }
                        }.buttonStyle(.borderless).font(.subheadline.weight(.medium)).frame(minHeight:36)
                    }
                }
                Section {
                    AlarmSounds(title:"Sound",sound:Binding(get:{ draft.alarmSound },
                        set:{ draft.sound = $0 == .system ? nil:$0 }))
                    Stepper((draft.snooze ?? 0) == 0 ? "Snooze off":"Snooze · \(draft.snooze ?? 0) min",
                            value:Binding(get:{draft.snooze ?? 0},set:{draft.snooze = $0}),in:0...30)
                }
                if store.data.alarms?.contains(where:{$0.id == draft.id}) == true {
                    Button("Delete alarm",role:.destructive) { confirm = true }
                }
                if let error = store.alarmMessage { Text(error).foregroundStyle(.red) }
            }
            .onChange(of:store.data.alarms?.first(where:{ $0.id == draft.id })?.enabled) { old, current in
                // A one-shot alarm can be dismissed on the Lock Screen while its editor is open.
                if old == true && current == false && draft.weekdays.isEmpty { draft.enabled = false }
            }
            .disabled(store.alarmBusy)
            .interactiveDismissDisabled(store.alarmBusy)
            .navigationTitle(store.data.alarms?.contains(where:{$0.id == draft.id}) == true ? "Edit alarm":"New alarm").navigationBarTitleDisplayMode(.inline)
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
        var alarm = draft
        alarm.name = alarm.name.trimmingCharacters(in:.whitespacesAndNewlines)
        Task { if await store.applyAlarm(alarm,delete:delete) { dismiss() } }
    }
}


