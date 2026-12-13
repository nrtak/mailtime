import SwiftUI
import UIKit
import AVFoundation
import UniformTypeIdentifiers

struct Editor: View {
    @Environment(\.dismiss) var dismiss
    @State var draft: Session
    var commit:(Session)->Void
    @State private var routine = false
    @State private var chooseAudio = false
    @State private var audioError = false
    @State private var event = false
    @State private var target = Date().addingTimeInterval(3600)
    private func finish(start:Bool) {
        let now = Date()
        var value = draft
        if event {
            guard target > now else { return }
            value.anchor = now; value.deadline = target; value.overtime = true
            value.rounds = 1; value.steps = [Phase("Event",1)]
        }
        if value.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
            value.name = event ? "Event":display(value.total)+" timer"
        }
        value.quick = nil
        if start { value.toggle(now) }
        commit(value)
        dismiss()
    }
    var valid:Bool {
        (!draft.stopwatch || !draft.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty) &&
        (draft.stopwatch || (event ? target > Date() : draft.steps.allSatisfy { $0.seconds > 0 && $0.seconds <= 8553600 && !$0.name.isEmpty }))
    }
    var body:some View {
        NavigationStack {
            Form {
                if draft.stopwatch {
                    TextField("Name",text:$draft.name)
                } else {
                    Picker("Mode",selection:$event) {
                        Text("Countdown").tag(false)
                        Text("Date & time").tag(true)
                    }.pickerStyle(.segmented)
                    if event {
                        DatePicker("Target",selection:$target,in:Date()...)
                        Text("Starts on save and counts up after the event.").font(.footnote)
                    } else {
                        if !routine && draft.count == 1 {
                            Section {
                                HStack {
                                    DurationPart(seconds:$draft.steps[0].seconds,unit:3600,limit:2376,label:"Hours")
                                    DurationPart(seconds:$draft.steps[0].seconds,unit:60,limit:59,label:"Min")
                                    DurationPart(seconds:$draft.steps[0].seconds,unit:1,limit:59,label:"Sec")
                                }
                                Button("Intervals & repeats",systemImage:"repeat") { routine = true }
                            }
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
                                Toggle("Time budget",isOn:Binding(get:{ draft.budget == true },set:{ draft.budget = $0 })).tint(dialAccent)
                                if draft.budget == true { Text("Tap Done early to divide spare time evenly among all remaining steps, including breaks.").font(.caption) }
                            }
                            Text("Total   "+display(draft.total)).monospacedDigit()
                            if draft.count == 1 { Button("Simple countdown") { routine = false } }
                        }
                        }
                    }
                    Section {
                        TextField("Name (optional)",text:$draft.name)
                        if !event {
                            Button { finish(start:true) } label: {
                                Label("Start timer",systemImage:"play.fill").frame(maxWidth:.infinity,minHeight:44).bold()
                            }.disabled(!valid)
                        }
                    }
                    Section {
                        DisclosureGroup("Timer options") {
                        TextField("Folder (optional)",text:$draft.folder)
                        HStack {
                            ForEach(palette.indices,id:\.self) { i in
                                Button { draft.tint = i } label: {
                                    Circle().fill(palette[i]).frame(width:34,height:34).overlay {
                                        if i == draft.tint { Image(systemName:"checkmark").foregroundStyle(i == 0 || Look.current.dark ? Color.black:Color.white) }
                                    }.frame(maxWidth:.infinity)
                                }.buttonStyle(.borderless).accessibilityLabel(["Calico turquoise","Graphite","Violet","Blue","Pink"][i])
                            }
                        }

                            if !event { Toggle("Count up after finishing",isOn:$draft.overtime).tint(dialAccent) }
                        }
                        DisclosureGroup("Sound & alerts") {
                        Picker("Sound",selection:$draft.tone) {
                            ForEach(Tone.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                        }
                        if draft.tone != .silent {
                            if draft.soundFile != nil {
                                Button("Remove custom sound") { draft.soundFile = nil }
                            } else {
                                Button("Choose custom sound…") { chooseAudio = true }
                            }
                        }
                        Picker("Vibration while open",selection:Binding(get:{draft.buzz ?? "Off"},set:{draft.buzz = $0 == "Off" ? nil:$0})) {
                            ForEach(["Off","Light","Strong","Double"],id:\.self) { Text($0) }
                        }
                        Toggle("Halfway reminder",isOn:$draft.halfway).tint(dialAccent)
                        Toggle("Speak alerts while open",isOn:$draft.talk).tint(dialAccent)
                        }
                    }
                }
            }
            .fileImporter(isPresented:$chooseAudio,allowedContentTypes:[.wav]) { result in
                guard case .success(let source) = result else { return }
                do { draft.soundFile = try AlertFiles.install(source) }
                catch { audioError = true }
            }
            .alert("Choose a PCM WAV under 30 seconds and 8 MB.",isPresented:$audioError) { Button("OK") {} }
            .navigationTitle(draft.stopwatch ? "Stopwatch":"Timer").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button(event ? "Start":"Save") { finish(start:false) }.disabled(!valid)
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
                DisclosureGroup("Step & goal") {
                Stepper("Step   \(draft.step)",value:$draft.step,in:1...1000)
                LabeledContent("Goal") { TextField("0",value:$draft.goal,format:.number).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                Text("Set a goal of 0 for open-ended counting.").font(.footnote)
                }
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
    @AppStorage("clock.openingTab") private var openingTab = Page.clock.rawValue
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ClockAppearanceSettings().listRowInsets(EdgeInsets(top:10,leading:12,bottom:8,trailing:12))
                    Toggle("24-hour clock",isOn:$store.data.use24).tint(dialAccent)
                    OpeningTabPicker(choice:$openingTab)
                }
                Section("Appearance") {
                    Picker("Theme",selection:Binding(get:{store.data.theme ?? "Classic"},set:{store.data.theme = $0; store.persist()})) {
                        ForEach(Look.names,id:\.self) { Text($0) }
                    }
                    if store.data.theme == "OLED" {
                        Picker("Accent",selection:Binding(get:{store.data.accent ?? 0},set:{store.data.accent = $0; store.persist()})) {
                            ForEach(Look.accents.indices,id:\.self) { i in Text(["Calico turquoise","Ivory","Sky","Gold","Lilac"][i]).tag(i) }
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
                })).tint(dialAccent)
                Text("Show session names and controls on the Lock Screen and Dynamic Island.").font(.footnote).foregroundStyle(dim)
                }
                Toggle("Confirm before turning off repeats",isOn:Binding(get:{store.data.confirmOff == true},set:{store.data.confirmOff = $0; store.persist()})).tint(dialAccent)
                Toggle("Keep screen awake",isOn:$store.data.stayAwake).tint(dialAccent)
                Toggle("Haptics",isOn:$store.data.haptics).tint(dialAccent)
                Toggle("Automatic history",isOn:$store.data.remember).tint(dialAccent)
                Button("Open iOS settings") {
                    if let url = URL(string:UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                }
                SyncSettings()
                Text("Calico Clock · Up to 300 automatic history entries stay on this device.").font(.footnote)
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
    static func sunrise() throws -> String {
        let name = "Sunrise.wav"
        let url = try folder().appendingPathComponent(name)
        if FileManager.default.fileExists(atPath:url.path) { return name }
        let rate = 16000
        let n = rate*18
        var bytes = Data("RIFF".utf8)
        func word<T:FixedWidthInteger>(_ value:T) {
            var little = value.littleEndian
            withUnsafeBytes(of:&little) { bytes.append(contentsOf:$0) }
        }
        word(UInt32(36+n*2))
        bytes.append(Data("WAVEfmt ".utf8))
        word(UInt32(16)); word(UInt16(1)); word(UInt16(1))
        word(UInt32(rate)); word(UInt32(rate*2)); word(UInt16(2)); word(UInt16(16))
        bytes.append(Data("data".utf8)); word(UInt32(n*2))
        let notes = [523.25,659.25,783.99,659.25]
        for i in 0..<n {
            let time = Double(i)/Double(rate)
            let local = time.truncatingRemainder(dividingBy:0.75)
            let envelope = min(1,local*30,(0.75-local)*25)*exp(-3*local)
            let carrier = sin(2*Double.pi*notes[Int(time/0.75)%4]*local)
            word(Int16((3000+time*1400)*envelope*carrier))
        }
        try bytes.write(to:url,options:.atomic)
        return name
    }
}
