import AlarmKit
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
    var gradual:Bool?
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

private struct WakeMetadata: AlarmMetadata { }

extension Store {
    func synchronizeAlarms() {
        guard !alarmBusy, let stored = data.alarms, !stored.isEmpty else { return }
        let manager = AlarmManager.shared
        guard manager.authorizationState == .authorized else {
            alarmMessage = "Alarms need permission. Check Calico Clock in iOS Settings."
            return
        }
        do {
            let ids = Set(try manager.alarms.map(\.id))
            var updated = stored
            for i in updated.indices { updated[i].enabled = ids.contains(updated[i].id) }
            if updated.map(\.enabled) != stored.map(\.enabled) {
                data.alarms = updated
                persist()
            }
            alarmMessage = nil
        } catch { alarmMessage = "Unable to check alarm status. Try again." }
    }

    func applyAlarm(_ item:Wake, delete:Bool = false) async -> Bool {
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
                let filename = item.gradual == true ? try AlertFiles.sunrise():item.sound.map { $0.rawValue+".wav" }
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
            var rows = data.alarms ?? []
            rows.removeAll { $0.id == item.id }
            if !delete { rows.append(item) }
            data.alarms = rows.sorted { $0.hour*60+$0.minute < $1.hour*60+$1.minute }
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
            NextWake()
            if let error = store.alarmMessage {
                Text(error).font(.subheadline)
                Button("Open iOS Settings") {
                    if let url = URL(string:UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }.foregroundStyle(sea)
            }
            if (store.data.alarms ?? []).isEmpty {
                VStack(spacing:16) {
                    Image(systemName:"alarm").font(.system(size:42)).foregroundStyle(actionFill)
                    Text("No alarms").font(.title2.bold())
                    Text("Wake up once or repeat on selected days.").font(.subheadline).foregroundStyle(.white.opacity(0.85))
                    Action("Add alarm","plus",actionFill) { sheet = .alarm(Wake()) }
                }.multilineTextAlignment(.center).foregroundStyle(.white).padding(22)
                    .background(heroSurface,in:RoundedRectangle(cornerRadius:25))
            }
            ForEach(store.data.alarms ?? []) { alarm in
                HStack {
                    Button { sheet = .alarm(alarm) } label: {
                        VStack(alignment:.leading,spacing:4) {
                            Text(clockText(alarm.date,.current,store.data.use24)).digits(37)
                            Text(alarm.name).font(.headline).lineLimit(1)
                            Text(alarm.summary).font(.caption).foregroundStyle(dim)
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
                    DisclosureGroup("Sound, snooze & sleep") {
                    Toggle("Gradual wake melody",isOn:Binding(get:{draft.gradual == true},set:{draft.gradual = $0})).tint(dialAccent)
                    if draft.gradual != true {
                    Picker("Sound",selection:$draft.sound) {
                        Text("System").tag(Optional<Tone>.none)
                        ForEach([Tone.bell,.pulse,.chime],id:\.self) { tone in Text(tone.rawValue).tag(Optional(tone)) }
                    }
                    }
                    Stepper((draft.snooze ?? 0) == 0 ? "Snooze off":"Snooze · \(draft.snooze ?? 0) min",
                            value:Binding(get:{draft.snooze ?? 0},set:{draft.snooze = $0}),in:0...30)
                    Stepper("Sleep goal · "+display(Double((draft.sleepMinutes ?? 480)*60)),
                            value:Binding(get:{draft.sleepMinutes ?? 480},set:{draft.sleepMinutes = $0}),in:60...840,step:15)
                    if let time = draft.next(Date()) {
                        LabeledContent("Bedtime",value:time.addingTimeInterval(-Double((draft.sleepMinutes ?? 480)*60)).formatted())
                    }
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


struct NextWake:View {
    @EnvironmentObject var store:Store
    var body:some View {
        TimelineView(.periodic(from:.now,by:1)) { tick in
            let alarms = store.data.alarms ?? []
            let dates = alarms.compactMap { alarm in alarm.next(tick.date).map { ($0,alarm) } }
            if let (next,alarm) = dates.min(by:{ $0.0 < $1.0 }) {
                VStack(alignment:.leading,spacing:8) {
                    Label("NEXT · "+alarm.name,systemImage:"alarm.fill").font(.caption.bold()).foregroundStyle(actionFill)
                    Text(display(next.timeIntervalSince(tick.date))).digits(48)
                    Text(next.formatted())
                    let bed = next.addingTimeInterval(-Double((alarm.sleepMinutes ?? 480)*60))
                    Text(bed > tick.date ? "Bedtime · "+bed.formatted():"Start sleeping now for up to "+display(next.timeIntervalSince(tick.date)))
                        .font(.subheadline)
                }.padding(20).frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(.white)
                    .background(heroSurface,in:RoundedRectangle(cornerRadius:24))
            }
        }
    }
}
