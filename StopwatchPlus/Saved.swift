import SwiftUI
import UIKit
import Charts

extension Session {
    func snapshot(at now:Date) -> Record {
        let finished = done(now)
        let time = finished && !overtime ? total:elapsed(now)
        let label = stopwatch ? "Stopwatch":finished ? "Completed timer":"Timer"
        var entry = Record(name:name,date:now,duration:time,action:label,splits:splits)
        if !stopwatch {
            entry.plan = total
            if count > 1 {
                let p = position(now)
                entry.detail = p.index >= count ? "\(count) steps complete" :
                    "\(phase(p.index).name) · Round \(p.index/strideCount+1) of \(rounds)"
            }
        }
        return entry
    }
}

extension Record {
    var exportText:String {
        var lines = [name, date.formatted(), action+" · "+display(duration,fractions:true)]
        if let plan { lines.append("Planned · "+display(plan)) }
        if let detail { lines.append(detail) }
        if !splits.isEmpty { lines.append(report("Laps",splits)) }
        if let tags, !tags.isEmpty { lines.append(tags) }
        if let notes, !notes.isEmpty { lines.append(notes) }
        return lines.joined(separator:"\n")
    }
}

struct SaveButton:View {
    let session:Session
    @Binding var sheet:Sheet?
    var body:some View {
        HStack {
            Button("Save session",systemImage:"bookmark") {
                sheet = .save(session.snapshot(at:Date()))
            }
            Spacer()
            Button("Saved",systemImage:"bookmark.fill") { sheet = .saved }
        }.font(.subheadline.weight(.semibold)).foregroundStyle(sea).frame(minHeight:36)
    }
}

struct SaveEditor:View {
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    @State var draft:Record
    @State private var notes = ""
    @State private var failed = false
    var body:some View {
        NavigationStack {
            Form {
                Section("Session") {
                    TextField("Session name",text:$draft.name)
                    LabeledContent("Recorded",value:draft.date.formatted())
                    LabeledContent("Elapsed",value:display(draft.duration,fractions:true))
                    if let plan = draft.plan { LabeledContent("Planned",value:display(plan)) }
                    if let text = draft.detail { Text(text) }
                    if !draft.splits.isEmpty { LabeledContent("Laps",value:String(draft.splits.count)) }
                }
                Section("Tags") { TextField("Work, training, project",text:Binding(get:{draft.tags ?? ""},set:{draft.tags = $0})) }
                Section("Notes") { TextField("Optional notes",text:$notes,axis:.vertical).lineLimit(2...7) }
                Text("This copy stays in Saved sessions until you delete it. Saving leaves your timer or stopwatch unchanged.")
                    .font(.footnote).foregroundStyle(dim)
                if failed { Text("Couldn’t write the record. Check available storage.").foregroundStyle(.red) }
            }
            .navigationTitle("Save session").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Save") {
                        draft.notes = notes
                        let original = store.data.saved
                        store.data.keep(draft)
                        store.persist()
                        if store.storageError { store.data.saved = original; failed = true }
                        else { store.pulse(); dismiss() }
                    }.disabled(draft.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct SavedList:View {
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    @State private var deletion:Record?
    @State private var search = ""
    var shown:[Record] {
        (store.data.saved ?? []).filter {
            search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
            || ($0.tags ?? "").localizedCaseInsensitiveContains(search)
            || ($0.notes ?? "").localizedCaseInsensitiveContains(search)
        }
    }
    var body:some View {
        NavigationStack {
            List {
                if !shown.isEmpty {
                    NavigationLink { Insights(records:shown) } label: { Label("Compare & export",systemImage:"chart.bar") }
                }
                if shown.isEmpty {
                    Text(search.isEmpty ? "Choose Save session on a running, paused or finished session. Clearing automatic history leaves your saved records here.":"No matches.")
                }
                ForEach(shown) { entry in
                    DisclosureGroup {
                        Text(entry.exportText).monospacedDigit().textSelection(.enabled)
                        HStack {
                            ShareLink(item:entry.exportText)
                            Spacer()
                            Button("Delete",role:.destructive) { deletion = entry }
                        }.buttonStyle(.borderless)
                    } label: {
                        VStack(alignment:.leading,spacing:6) {
                            Text(entry.name).font(.headline)
                            Text(entry.action+" · "+display(entry.duration,fractions:true)).monospacedDigit()
                            Text(entry.date.formatted()).font(.caption).foregroundStyle(dim)
                        }
                    }
                }
            }
            .searchable(text:$search,prompt:"Names, tags and notes")
            .navigationTitle("Saved sessions")
            .toolbar { Button("Done") { dismiss() } }
            .confirmationDialog("Delete saved session?",isPresented:Binding(get:{deletion != nil},set:{ if !$0 {deletion = nil} }),presenting:deletion) { item in
                Button("Delete "+item.name,role:.destructive) {
                    store.data.saved?.removeAll { $0.id == item.id }
                    store.persist()
                }
            }
        }
    }
}


struct Insights:View {
    let records:[Record]
    @State private var filter = false
    @State private var date = Date()
    @State private var name = ""
    @State private var first:UUID?
    @State private var second:UUID?
    @State private var file:URL?
    @State private var failed = false
    var rows:[Record] {
        records.filter { (name.isEmpty || $0.name == name) && (!filter || Calendar.current.isDate($0.date,inSameDayAs:date)) }
            .sorted { $0.date > $1.date }
    }
    var body:some View {
        let items = rows
        List {
            Section {
                Picker("Session",selection:$name) {
                    Text("All matches").tag("")
                    ForEach(Set(records.map(\.name)).sorted(),id:\.self) { Text($0).tag($0) }
                }
                Toggle("Choose a day",isOn:$filter)
                if filter { DatePicker("Day",selection:$date,displayedComponents:.date).datePickerStyle(.graphical) }
            }
            if let best = items.map(\.duration).min() {
                Section("\(items.count) records") {
                    LabeledContent("Fastest",value:display(best,fractions:true))
                    LabeledContent("Average",value:display(items.reduce(0){$0+$1.duration}/Double(items.count),fractions:true))
                    Chart(Array(items.prefix(20).reversed())) { r in
                        BarMark(x:.value("Session",r.id.uuidString),y:.value("Seconds",r.duration)).foregroundStyle(sea)
                            .accessibilityLabel(r.name+" "+r.date.formatted())
                    }.chartXAxis(.hidden).frame(height:135)
                    Text("Most recent 20 · seconds · newest on right").font(.caption)
                }
                if items.count > 1 {
                    Section("Compare") {
                        let a = items.first(where:{$0.id == first}) ?? items[0]
                        let b = items.first(where:{$0.id == second}) ?? items[1]
                        HStack(alignment:.top) {
                            column(a,$first,items)
                            Divider()
                            column(b,$second,items)
                        }.buttonStyle(.borderless)
                        Text(a.id == b.id ? "Choose two different records":"Difference · "+display(abs(a.duration-b.duration),fractions:true))
                    }
                }
                Section("Export filtered records") {
                    Button("Prepare CSV") { export(items,pdf:false) }
                    Button("Prepare PDF") { export(items,pdf:true) }
                    if let file { ShareLink(item:file) { Label("Share "+file.pathExtension.uppercased(),systemImage:"square.and.arrow.up") } }
                }
                Section("Sessions") {
                    ForEach(items) { r in DisclosureGroup(r.name+" · "+r.date.formatted()) { Text(r.exportText) } }
                }
            } else { Text("No sessions on this day.") }
        }.navigationTitle("Insights").onChange(of:items.map(\.id)) { _,_ in file = nil }
            .alert("Could not prepare export",isPresented:$failed) { Button("OK") {} }
    }
    func column(_ r:Record,_ selection:Binding<UUID?>,_ items:[Record]) -> some View {
        VStack(alignment:.leading,spacing:6) {
            Menu {
                ForEach(items) { item in
                    Button(item.name+" · "+item.date.formatted()+" · "+display(item.duration,fractions:true)) { selection.wrappedValue = item.id }
                }
            } label: { Label(r.name,systemImage:"chevron.down") }
            Text(r.date.formatted()).font(.caption)
            Text(display(r.duration,fractions:true)).bold().monospacedDigit()
            Text("\(r.splits.count) laps")
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    func export(_ items:[Record],pdf:Bool) {
        file = nil
        do {
            let path = FileManager.default.temporaryDirectory.appendingPathComponent("Stopwatch-\(UUID().uuidString)."+(pdf ? "pdf":"csv"))
            if pdf {
                let renderer = UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:612,height:792))
                try renderer.writePDF(to:path) { ctx in
                    var y:CGFloat = 800
                    for item in items {
                        for line in item.exportText.components(separatedBy:"\n") {
                            var tail = line[...]
                            repeat {
                                if y > 738 {
                                    ctx.beginPage()
                                    ("Stopwatch Plus   /   Saved sessions" as NSString).draw(at:CGPoint(x:38,y:34),withAttributes:[.font:UIFont.boldSystemFont(ofSize:17)])
                                    y = 72
                                }
                                let part = String(tail.prefix(44))
                                (part as NSString).draw(at:CGPoint(x:38,y:y),withAttributes:[.font:UIFont.monospacedSystemFont(ofSize:11,weight:.regular)])
                                tail = tail.dropFirst(part.count)
                                y += 16
                            } while !tail.isEmpty
                        }
                        y += 12
                    }
                }
            } else {
                try Record.csv(items).write(to:path,atomically:true,encoding:.utf8)
            }
            file = path
        } catch { failed = true }
    }
}

extension Record {
    static func csv(_ rows:[Record]) -> String {
        func quote(_ text:String) -> String {
            let unsafe = text.trimmingCharacters(in:.whitespacesAndNewlines).first.map { "=+-@".contains($0) } ?? false
            return "\"" + (unsafe ? "'":"") + text.replacingOccurrences(of:"\"",with:"\"\"") + "\""
        }
        var result = "Name,Date,Type,Seconds,Tags,Notes,Laps,Details\r\n"
        for r in rows {
            let fields = [r.name,r.date.ISO8601Format(),r.action,String(r.duration),r.tags ?? "",r.notes ?? "",String(r.splits.count),r.exportText]
            result += fields.map(quote).joined(separator:",")+"\r\n"
        }
        return result
    }
}

