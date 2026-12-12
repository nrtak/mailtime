import SwiftUI
import UIKit

struct Editor: View {
    @Environment(\.dismiss) var dismiss
    @State var draft: Session
    var commit:(Session)->Void
    @State private var event = false
    @State private var target = Date().addingTimeInterval(3600)
    var valid:Bool {
        !draft.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
        (draft.stopwatch || (event ? target > Date() : draft.steps.allSatisfy { $0.seconds > 0 && $0.seconds <= 8553600 && !$0.name.isEmpty }))
    }
    var body:some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name",text:$draft.name)
                    if !draft.stopwatch {
                        TextField("Folder (optional)",text:$draft.folder)
                        HStack {
                            ForEach(palette.indices,id:\.self) { i in
                                Button { draft.tint = i } label: {
                                    Circle().fill(palette[i]).frame(width:34,height:34).overlay {
                                        if i == draft.tint { Image(systemName:"checkmark").foregroundStyle(i == 0 ? ink:Color.white) }
                                    }.frame(maxWidth:.infinity)
                                }.buttonStyle(.borderless).accessibilityLabel(["Orange","Green","Violet","Blue","Pink"][i])
                            }
                        }
                    }
                }
                if !draft.stopwatch {
                    Picker("Mode",selection:$event) {
                        Text("Duration / routine").tag(false)
                        Text("Date & time").tag(true)
                    }.pickerStyle(.segmented)
                    if event {
                        DatePicker("Target",selection:$target,in:Date()...)
                        Text("Starts on save and counts up after the event.").font(.footnote)
                    } else {
                        Section("Templates") {
                            HStack {
                                Button("Pomodoro") { draft.steps = [Phase("Focus",1500),Phase("Break",300)]; draft.rounds = 4 }
                                Spacer()
                                Button("Tabata") { draft.steps = [Phase("Work",20),Phase("Rest",10)]; draft.rounds = 8 }
                                Spacer()
                                Button("EMOM") { draft.steps = [Phase("Move",60)]; draft.rounds = 10 }
                            }.buttonStyle(.borderless)
                        }
                        Section("Steps in order") {
                            ForEach($draft.steps) { $step in
                                VStack {
                                    TextField("Step name",text:$step.name)
                                    HStack {
                                        DurationPart(seconds:$step.seconds,unit:3600,limit:2376,label:"Hours")
                                        DurationPart(seconds:$step.seconds,unit:60,limit:59,label:"Min")
                                        DurationPart(seconds:$step.seconds,unit:1,limit:59,label:"Sec")
                                    }
                                }
                            }.onDelete { indices in
                                if indices.count < draft.steps.count { draft.steps.remove(atOffsets:indices) }
                            }.onMove { draft.steps.move(fromOffsets:$0,toOffset:$1) }
                            HStack {
                                Button("Add step",systemImage:"plus") { draft.steps.append(Phase("Step \(draft.steps.count+1)",60)) }
                                    .disabled(draft.steps.count >= 32)
                                Spacer()
                                if draft.steps.count > 1 { EditButton() }
                            }.buttonStyle(.borderless)
                            Stepper("Rounds   \(draft.rounds)",value:$draft.rounds,in:1...64)
                            if draft.rounds > 1 {
                                Stepper("Break between rounds · "+display(Double(draft.rest ?? 0)),value:Binding(get:{draft.rest ?? 0},set:{draft.rest = $0}),in:0...3600,step:5)
                            }
                            if draft.count > 1 {
                                Toggle("Time budget",isOn:Binding(get:{ draft.budget == true },set:{ draft.budget = $0 }))
                                if draft.budget == true { Text("Tap Done early to divide spare time evenly among all remaining steps, including breaks.").font(.caption) }
                            }
                            Text("Total   "+display(draft.total)).monospacedDigit()
                            Toggle("Count up after finishing",isOn:$draft.overtime)
                        }
                    }
                    Section {
                        Picker("Sound",selection:$draft.tone) {
                            ForEach(Tone.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                        }
                        Toggle("Halfway reminder",isOn:$draft.halfway)
                        Toggle("Speak alerts while open",isOn:$draft.talk)
                    } footer: {
                        Text("Allow notifications for sound and speech. Silent mode and Focus can mute alerts.")
                    }
                }
            }
            .navigationTitle(draft.stopwatch ? "Stopwatch":"Timer").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Save") {
                        if event {
                            guard target > Date() else { return }
                            draft.anchor = Date(); draft.deadline = target; draft.overtime = true
                            draft.rounds = 1; draft.steps = [Phase("Event",1)]
                        }
                        commit(draft)
                        dismiss()
                    }.disabled(!valid)
                }
            }
        }
    }
}
struct DurationPart:View {
    @Binding var seconds:Int
    let unit:Int
    let limit:Int
    let label:String
    var body:some View {
        let value = Binding<Int>(get:{ unit == 3600 ? seconds/unit:(seconds/unit)%60 },set:{ v in
            let old = unit == 3600 ? seconds/unit:(seconds/unit)%60
            seconds += (max(0,min(v,limit))-old)*unit
        })
        VStack {
            Text(label).font(.caption).foregroundStyle(dim)
            TextField(label,value:value,format:.number.grouping(.never)).keyboardType(.numberPad)
                .multilineTextAlignment(.center).textFieldStyle(.roundedBorder)
        }
    }
}

struct CounterEditor:View {
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    @State var draft:Tally
    var body:some View {
        NavigationStack {
            Form {
                TextField("Name",text:$draft.name)
                Stepper("Step   \(draft.step)",value:$draft.step,in:1...1000)
                LabeledContent("Goal") { TextField("0",value:$draft.goal,format:.number).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                Text("Set a goal of 0 for open-ended counting.").font(.footnote)
            }.navigationTitle("Counter")
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Save") {
                        if let i = store.data.counters.firstIndex(where:{$0.id == draft.id}) { store.data.counters[i] = draft }
                        else { store.data.counters.append(draft) }
                        store.persist(); dismiss()
                    }.disabled(draft.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || !(0...999999999).contains(draft.goal))
                }
            }
        }
    }
}

struct History: View {
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    @State var clear = false
    var body: some View {
        NavigationStack {
            List {
                Text("Automatic history is separate from Saved sessions. Clearing this list keeps your saved copies.").font(.footnote).foregroundStyle(dim)
                if store.data.history.isEmpty { Text("Completed timers and reset stopwatches appear here when history is on.") }
                ForEach(store.data.history.sorted { $0.date > $1.date }) { r in
                    VStack(alignment:.leading,spacing:8) {
                        HStack { Text(r.name).bold(); Spacer(); Text(display(r.duration,fractions:!r.splits.isEmpty || r.action == "Stopwatch")).digits(19) }
                        Button("Save a copy",systemImage:"bookmark") {
                            store.data.keep(r)
                            store.persist()
                            store.pulse()
                        }.buttonStyle(.borderless)
                        Text(r.action+" · "+r.date.formatted()).font(.caption).foregroundStyle(dim)
                        if !r.splits.isEmpty {
                            DisclosureGroup("Laps (\(r.splits.count))") {
                                Text(report(r.name,r.splits)).font(.footnote).monospacedDigit().textSelection(.enabled)
                                ShareLink(item:report(r.name,r.splits))
                            }
                        }
                    }
                }
            }.navigationTitle("History")
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Clear",role:.destructive) { clear = true } }
                ToolbarItem(placement:.confirmationAction) { Button("Done") { dismiss() } }
            }.confirmationDialog("Delete all history?",isPresented:$clear) {
                Button("Delete history",role:.destructive) { store.data.history = []; store.persist() }
            }
        }
    }
}

struct Preferences: View {
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme",selection:Binding(get:{store.data.theme ?? "Classic"},set:{store.data.theme = $0; store.persist()})) {
                        ForEach(Look.names,id:\.self) { Text($0) }
                    }
                    if store.data.theme == "OLED" {
                        Picker("Accent",selection:Binding(get:{store.data.accent ?? 0},set:{store.data.accent = $0; store.persist()})) {
                            ForEach(Look.accents.indices,id:\.self) { i in Text(["Coral","Mint","Sky","Gold","Lilac"][i]).tag(i) }
                        }
                    }
                    Picker("Full screen",selection:Binding(get:{store.data.face ?? "Digital"},set:{store.data.face = $0; store.persist()})) {
                        ForEach(["Digital","Analog","Circular","Minimal"],id:\.self) { Text($0) }
                    }
                }
                Section("Preferences") {
                if store.liveSupported {
                Toggle("Live Activities",isOn:Binding(get:{store.data.showLive ?? true},set:{ enabled in
                    store.data.showLive = enabled
                    store.persist()
                    store.syncActivities()
                }))
                Text("Show session names and controls on the Lock Screen and Dynamic Island.").font(.footnote).foregroundStyle(dim)
                }
                Toggle("Confirm before turning off repeats",isOn:Binding(get:{store.data.confirmOff == true},set:{store.data.confirmOff = $0; store.persist()}))
                Toggle("24-hour clock",isOn:$store.data.use24)
                Toggle("Keep screen awake",isOn:$store.data.stayAwake)
                Toggle("Haptics",isOn:$store.data.haptics)
                Toggle("Automatic history",isOn:$store.data.remember)
                Button("Open iOS settings") {
                    if let url = URL(string:UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                }
                Text("Stopwatch Plus 0.2.1 · Your sessions and up to 300 recent runs are stored on this device.").font(.footnote)
            }.navigationTitle("Settings").onDisappear { store.persist() }
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}
