import SwiftUI
import ActivityKit
import UIKit
import AVFoundation
import UniformTypeIdentifiers

struct Editor: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var store:Store
    @State private var deleting = false
    @State var draft: Session
    var commit:(Session)->Void

    private var exists:Bool { store.data.sessions.contains { $0.id == draft.id } }
    private var valid:Bool {
        if draft.stopwatch { return !name.isEmpty }
        return draft.steps.allSatisfy { (1...8553600).contains($0.seconds) }
    }
    private var name:String { draft.name.trimmingCharacters(in:.whitespacesAndNewlines) }
    private func finish(start:Bool) {
        guard valid else { return }
        var value = draft
        value.name = name.isEmpty ? display(value.total)+" timer":name
        value.quick = nil
        if start { value.toggle(Date()) }
        commit(value)
        dismiss()
    }
    private var sound:Binding<String> {
        Binding(get:{ draft.soundFile != nil && draft.tone != .silent ? "Custom":draft.tone.rawValue },
                set:{ choice in
                    if let tone = Tone(rawValue:choice) {
                        draft.soundFile = nil
                        draft.tone = tone
                    }
                })
    }
    var body:some View {
        NavigationStack {
            Form {
                if draft.stopwatch {
                    TextField("Name",text:$draft.name)
                } else {
                    Section("Duration") {
                        ForEach($draft.steps) { $step in
                            VStack(alignment:.leading,spacing:6) {
                                if draft.count > 1 { Text(step.name).font(.subheadline.bold()) }
                                HStack(spacing:10) {
                                    DurationPart(seconds:$step.seconds,unit:3600,limit:2376,label:"Hours")
                                    DurationPart(seconds:$step.seconds,unit:60,limit:59,label:"Minutes")
                                    DurationPart(seconds:$step.seconds,unit:1,limit:59,label:"Seconds")
                                }
                            }
                        }
                        if draft.count > 1 {
                            Text("\(draft.rounds) rounds · "+display(draft.total)+" total").font(.subheadline)
                        }
                    }
                    Section {
                        TextField("Name (optional)",text:$draft.name)
                        VStack(alignment:.leading) {
                            Text("Sound").font(.subheadline.bold())
                            ToneChoices(selection:sound)
                        }
                    }
                    Section {
                        Button { finish(start:true) } label: {
                            Label("Start timer",systemImage:"play.fill").frame(maxWidth:.infinity,minHeight:52)
                        }.buttonStyle(SessionButtonStyle()).disabled(!valid).opacity(valid ? 1:0.5)
                    }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                    if exists {
                        Button("Delete timer",role:.destructive) { deleting = true }
                            .confirmationDialog("Delete timer?",isPresented:$deleting) {
                                Button("Delete timer",role:.destructive) { store.reset(draft,delete:true); dismiss() }
                            }
                    }
                }
            }
            .navigationTitle(draft.stopwatch ? "Stopwatch":exists ? "Edit timer":"New timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) { Button("Save") { finish(start:false) }.disabled(!valid) }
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
                .font(.title2.weight(.semibold)).monospacedDigit().multilineTextAlignment(.center).textFieldStyle(.roundedBorder)
        }
    }
}

struct CounterEditor:View {
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    @State var draft:Tally
    @State private var confirmingDelete = false
    private var exists:Bool { store.data.counters.contains { $0.id == draft.id } }
    var body:some View {
        NavigationStack {
            Form {
                TextField("Name",text:$draft.name)
                Stepper("Count by   \(draft.step)",value:$draft.step,in:1...1000)
                LabeledContent("Goal (optional)") {
                    TextField("None",text:Binding(get:{draft.goal == 0 ? "":String(draft.goal)},set:{ text in
                        if text.isEmpty { draft.goal = 0 }
                        else if let value = Int(text), (0...999999999).contains(value) { draft.goal = value }
                    }))
                        .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                }
                if exists {
                    Button("Delete counter",role:.destructive) { confirmingDelete = true }
                        .confirmationDialog("Delete this counter?",isPresented:$confirmingDelete) {
                            Button("Delete counter",role:.destructive) {
                                guard let index = store.data.counters.firstIndex(where:{ $0.id == draft.id }) else { return }
                                let original = store.data.counters.remove(at:index)
                                store.rememberDeletion("Counter deleted",.counter(original,index))
                                store.persist()
                                dismiss()
                            }
                        }
                }
            }.navigationTitle(exists ? "Edit counter":"New counter").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Save") {
                        draft.name = draft.name.trimmingCharacters(in:.whitespacesAndNewlines)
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
                Text("Save recent history is separate from Saved sessions. Clearing this list keeps your saved copies.").font(.footnote).foregroundStyle(dim)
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
            }.navigationTitle("History").safeAreaInset(edge:.bottom) { DeletionBar() }
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Clear",role:.destructive) { clear = true } }
                ToolbarItem(placement:.confirmationAction) { Button("Done") { dismiss() } }
            }.confirmationDialog("Delete all history?",isPresented:$clear) {
                Button("Delete history",role:.destructive) { store.deleteRecords(history:Set(store.data.history.map(\.id))) }
            }
        }
    }
}

struct Preferences: View {
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    private func openSettings() {
        if let url = URL(string:UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
    private var widgetSound:some View {
        let selected = store.data.quickTone ?? .chime
        return Menu {
            Picker("Widget timer sound",selection:Binding(get:{store.data.quickTone ?? .chime},set:{
                store.data.quickTone = $0
                store.persist()
            })) {
                ForEach(Tone.allCases,id:\.self) { tone in Text(tone.rawValue).tag(tone) }
            }.pickerStyle(.inline)
        } label: {
            HStack(spacing:8) {
                Text("Widget timer sound").foregroundStyle(ink).multilineTextAlignment(.leading)
                Spacer(minLength:0)
                ToneArtwork(name:selected.rawValue,size:24).fixedSize()
                Text(selected.rawValue).foregroundStyle(colors.text).layoutPriority(1)
                Image(systemName:"chevron.up.chevron.down").font(.caption.weight(.semibold))
                    .foregroundStyle(colors.text).accessibilityHidden(true)
            }.frame(minHeight:44).contentShape(Rectangle())
        }.buttonStyle(.plain)
            .accessibilityLabel("Widget timer sound").accessibilityValue(selected.rawValue)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ClockAppearanceSettings().listRowInsets(EdgeInsets(top:10,leading:12,bottom:8,trailing:12))
                }
                Section("Timers and stopwatch") {
                    Picker("Full-screen style",selection:Binding(get:{store.data.face ?? "Digital"},set:{store.data.face = $0; store.persist()})) {
                        ForEach(["Digital","Analog","Circular","Minimal"],id:\.self) { Text($0) }
                    }
                    widgetSound
                    if store.liveSupported {
                        Toggle(isOn:Binding(get:{store.data.showLive ?? true},set:{ enabled in
                            store.data.showLive = enabled
                            store.persist()
                            store.syncActivities()
                        })) {
                            VStack(alignment:.leading,spacing:3) {
                                Text("Live Activities")
                                Text("Lock Screen and Dynamic Island").font(.caption).foregroundStyle(dim)
                            }
                        }.tint(colors.switchTint)
                        if store.data.showLive != false && !ActivityAuthorizationInfo().areActivitiesEnabled {
                            Button("Allow Live Activities in iOS Settings",action:openSettings)
                        }
                    }
                }
                Section("General") {
                    Toggle(isOn:Binding(get:{store.data.confirmOff == true},set:{store.data.confirmOff = $0; store.persist()})) {
                        VStack(alignment:.leading,spacing:3) {
                            Text("Confirm alarm changes")
                            Text("When turning off repeating alarms").font(.caption).foregroundStyle(dim)
                        }
                    }.tint(colors.switchTint).accessibilityLabel("Ask before turning off repeating alarms")
                    Toggle("Keep screen awake",isOn:$store.data.stayAwake).tint(colors.switchTint)
                        .onChange(of:store.data.stayAwake) { _,_ in store.persist() }
                    Toggle("Haptics",isOn:$store.data.haptics).tint(colors.switchTint)
                        .onChange(of:store.data.haptics) { _,_ in store.persist() }
                    if !store.liveSupported || store.data.showLive == false || ActivityAuthorizationInfo().areActivitiesEnabled {
                        Button("Open iOS Settings",action:openSettings)
                    }
                }
                SyncSettings()
            }.navigationTitle("Settings").navigationBarTitleDisplayMode(.inline).onDisappear { store.persist() }
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}


enum AlertFiles {
    static func folder() throws -> URL {
        let folder = URL.libraryDirectory.appendingPathComponent("Sounds")
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
        return folder
    }
    static func install(_ source:URL) throws -> String {
        guard source.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
        defer { source.stopAccessingSecurityScopedResource() }
        let file = try AVAudioFile(forReading:source)
        guard file.length > 0, Double(file.length)/file.fileFormat.sampleRate < 30,
              file.fileFormat.streamDescription.pointee.mFormatID == kAudioFormatLinearPCM,
              (try source.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max) < 8_000_000
        else { throw CocoaError(.fileReadCorruptFile) }
        let name = UUID().uuidString+".wav"
        try FileManager.default.copyItem(at:source,to:folder().appendingPathComponent(name))
        return name
    }
}
