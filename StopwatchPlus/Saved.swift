import SwiftUI
import UIKit
import Charts
import UniformTypeIdentifiers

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
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store:Store
    @State private var saved = false
    let session:Session
    @Binding var sheet:Sheet?
    var body:some View {
        HStack(spacing:0) {
            Button {
                let original = store.data.saved
                store.data.keep(session.snapshot(at:Date()))
                store.persist()
                if store.storageError { store.data.saved = original; return }
                store.syncSaved()
                store.pulse()
                saved = true
            } label: {
                Label(saved ? "Saved" : "Save session",systemImage:saved ? "checkmark":"bookmark")
                    .frame(minWidth:128,minHeight:44).contentShape(Rectangle())
            }.disabled(saved)
            Divider().frame(height:20)
            Button {
                sheet = .save(session.snapshot(at:Date()))
            } label: {
                Text("Save with notes").frame(minWidth:118,minHeight:44).contentShape(Rectangle())
            }.accessibilityLabel("Save with notes")
        }.task(id:saved) {
            guard saved else { return }
            try? await Task.sleep(for:.seconds(2))
            if !Task.isCancelled { saved = false }
        }.id(session.id)
        .font(.subheadline.weight(.semibold)).foregroundStyle(colors.text)
        .padding(.horizontal,6)
        .background(milk,in:RoundedRectangle(cornerRadius:16))
        .overlay(RoundedRectangle(cornerRadius:16).stroke(ruleColor))
        .frame(maxWidth:.infinity)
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
                Text("Find this copy in Recent history. Saving keeps the session running or paused as it is.")
                    .font(.footnote).foregroundStyle(dim)
                if failed { Text("Couldn’t write the record. Check available storage.").foregroundStyle(.red) }
            }
            .navigationTitle("Save with notes").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("Save") {
                        draft.name = draft.name.trimmingCharacters(in:.whitespacesAndNewlines)
                        draft.notes = notes.trimmingCharacters(in:.whitespacesAndNewlines)
                        let original = store.data.saved
                        store.data.keep(draft)
                        store.persist()
                        if store.storageError { store.data.saved = original; failed = true }
                        else { store.syncSaved(); store.pulse(); dismiss() }
                    }.disabled(draft.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct SavedList:View {
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    @State private var history = false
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
            .safeAreaInset(edge:.bottom) { DeletionBar() }
            .navigationTitle("Saved sessions")
            .sheet(isPresented:$history) { History() }
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("History") { history = true } } }
            .toolbar { Button("Done") { dismiss() } }
            .confirmationDialog("Delete saved session?",isPresented:Binding(get:{deletion != nil},set:{ if !$0 {deletion = nil} }),presenting:deletion) { item in
                Button("Delete "+item.name,role:.destructive) {
                    store.deleteRecords(saved:[item.id])
                }
            }
        }
    }
}


struct Insights:View {
    @Environment(\.calicoColors) private var colors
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
                Toggle("Choose a day",isOn:$filter).tint(colors.switchTint)
                if filter { DatePicker("Day",selection:$date,displayedComponents:.date).datePickerStyle(.graphical) }
            }
            if let best = items.map(\.duration).min() {
                Section("\(items.count) records") {
                    LabeledContent("Fastest",value:display(best,fractions:true))
                    LabeledContent("Average",value:display(items.reduce(0){$0+$1.duration}/Double(items.count),fractions:true))
                    Chart(Array(items.prefix(20).reversed())) { r in
                        BarMark(x:.value("Session",r.id.uuidString),y:.value("Seconds",r.duration)).foregroundStyle(colors.text)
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
            let path = FileManager.default.temporaryDirectory.appendingPathComponent("Calico-Clock-\(UUID().uuidString)."+(pdf ? "pdf":"csv"))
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
                                    ("Calico Clock   /   Saved sessions" as NSString).draw(at:CGPoint(x:38,y:34),withAttributes:[.font:UIFont.boldSystemFont(ofSize:17)])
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



struct SyncSettings:View {
    @EnvironmentObject var store:Store
    @Environment(\.calicoColors) private var colors
    @State private var choose = false
    var body:some View {
        Section {
            Toggle("Save recent history",isOn:$store.data.remember).tint(colors.switchTint)
                .onChange(of:store.data.remember) { _,_ in store.persist() }
            if store.data.syncFolder == nil {
                Button("Choose iCloud Drive folder") { choose = true }
            } else {
                Button("Sync now") { store.syncSaved() }.disabled(store.syncing)
                Button("Disconnect folder") {
                    store.data.syncFolder = nil
                    store.data.removedRecords = nil
                    store.syncStatus = ""
                    store.persist()
                }.disabled(store.syncing)
            }
            if !store.syncStatus.isEmpty { Text(store.syncStatus).font(.footnote) }
        } header:{ Text("History and sync") } footer:{
            Text("History stays here (up to 300 entries). Use the same private folder to sync saved sessions, notes and deletions. Anyone with access can read them.")
        }.fileImporter(isPresented:$choose,allowedContentTypes:[.folder]) { result in
            do {
                let url = try result.get()
                guard url.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
                defer { url.stopAccessingSecurityScopedResource() }
                store.data.syncFolder = try url.bookmarkData(options:.minimalBookmark,includingResourceValuesForKeys:nil,relativeTo:nil)
                store.persist()
                store.syncSaved()
            } catch { store.syncStatus = "Choose a writable folder." }
        }
    }
}

private struct RecordSync {
    var bookmark:Data
    var records:[Record]
    var deleted:Set<UUID>
    mutating func run() throws {
        var stale = false
        let base = try URL(resolvingBookmarkData:bookmark,options:[],relativeTo:nil,bookmarkDataIsStale:&stale)
        guard base.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
        defer { base.stopAccessingSecurityScopedResource() }
        if stale { bookmark = try base.bookmarkData(options:.minimalBookmark,includingResourceValuesForKeys:nil,relativeTo:nil) }
        // Reuse existing sync folders so previous installations keep sharing records.
        let legacy = base.appendingPathComponent("Stopwatch Plus",isDirectory:true)
        let dir = FileManager.default.fileExists(atPath:legacy.path) ? legacy:base.appendingPathComponent("Calico Clock",isDirectory:true)
        let fm = FileManager.default
        try fm.createDirectory(at:dir,withIntermediateDirectories:true)
        let paths = try fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil)
        for url in paths where url.pathExtension == "removed" {
            if let id = UUID(uuidString:url.deletingPathExtension().lastPathComponent) { deleted.insert(id) }
        }
        for id in deleted {
            let marker = dir.appendingPathComponent(id.uuidString+".removed")
            if !fm.fileExists(atPath:marker.path) { try Data().write(to:marker,options:.atomic) }
            let path = dir.appendingPathComponent(id.uuidString+".session")
            if fm.fileExists(atPath:path.path) { try fm.removeItem(at:path) }
        }
        records.removeAll { deleted.contains($0.id) }
        let local = Set(records.map(\.id))
        for i in records.indices {
            var row = records[i]
            let url = dir.appendingPathComponent(row.id.uuidString+".session")
            var problem:NSError?
            var failure:Error?
            NSFileCoordinator().coordinate(writingItemAt:url,options:[],error:&problem) { path in
                do {
                    if fm.fileExists(atPath:path.path) {
                        let remote = try JSONDecoder().decode(Record.self,from:Data(contentsOf:path))
                        guard remote.id == row.id else { throw CocoaError(.fileReadCorruptFile) }
                        row.mergeName(from:remote)
                        guard row.renamedAt != remote.renamedAt else { return }
                    }
                    try JSONEncoder().encode(row).write(to:path,options:.atomic)
                } catch { failure = error }
            }
            if let problem { throw problem }
            if let failure { throw failure }
            records[i] = row
        }
        for url in paths where url.pathExtension == "session" {
            guard let id = UUID(uuidString:url.deletingPathExtension().lastPathComponent),
                  !local.contains(id), !deleted.contains(id) else { continue }
            var problem:NSError?
            var result:Result<Record,Error>?
            NSFileCoordinator().coordinate(readingItemAt:url,options:[],error:&problem) { path in
                result = Result { try JSONDecoder().decode(Record.self,from:Data(contentsOf:path)) }
            }
            if let problem { throw problem }
            if let r = try result?.get(), r.id == id, r.duration >= 0, r.duration < 1e12 { records.append(r) }
        }
    }
}
extension Store {
    func syncSaved() {
        guard let key = data.syncFolder, !storageError else { return }
        if syncing { queuedSync = true; return }
        syncing = true
        syncStatus = "Syncing…"
        let snapshot = RecordSync(bookmark:key,records:data.saved ?? [],deleted:data.removedRecords ?? [])
        Task {
            defer {
                syncing = false
                if queuedSync { queuedSync = false; syncSaved() }
            }
            do {
                let result = try await Task.detached(priority:.utility) {
                    var work = snapshot
                    try work.run()
                    return work
                }.value
                guard data.syncFolder == key else { return }
                let removed = result.deleted.union(data.removedRecords ?? [])
                data.removedRecords = removed
                data.syncFolder = result.bookmark
                var merged = [UUID:Record]()
                for row in (data.saved ?? []) + result.records where !removed.contains(row.id) {
                    if merged[row.id] == nil { merged[row.id] = row }
                    else { merged[row.id]?.mergeName(from:row) }
                }
                data.saved = merged.values.sorted { $0.date > $1.date }
                persist()
                syncStatus = storageError ? "Could not save locally.":"Synced "+Date().formatted()
            } catch { syncStatus = "Sync incomplete. Check folder access and try again." }
        }
    }
}

struct RecentSessions:View {
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store:Store
    let tab:Page
    let reveal:() -> Void
    @State private var expanded = false
    @State private var editing:UUID?
    @State private var name = ""
    @State private var showAll = false
    private var rows:[Record] {
        var seen = Set<UUID>()
        return (store.data.history + (store.data.saved ?? [])).filter { item in
            guard seen.insert(item.id).inserted else { return false }
            switch item.action {
            case "Counter": return tab == .count
            case "Stopwatch": return tab == .watch
            default: return tab == .timers
            }
        }.sorted { $0.date > $1.date }
    }
    private var trimmed:String { name.trimmingCharacters(in:.whitespacesAndNewlines) }
    private func rename(_ id:UUID) {
        guard !trimmed.isEmpty else { return }
        if let i = store.data.history.firstIndex(where:{$0.id == id}) {
            store.data.history[i].name = trimmed
        } else if let i = store.data.saved?.firstIndex(where:{$0.id == id}) {
            store.data.saved?[i].name = trimmed
            store.data.saved?[i].renamedAt = Date()
            store.persist()
            store.syncSaved()
            editing = nil
            return
        }
        store.persist()
        editing = nil
    }
    @State private var pending:Set<UUID> = []
    @State private var clearing = false
    @State private var confirming = false
    private func requestDeletion(_ ids:Set<UUID>,all:Bool = false) {
        pending = ids
        clearing = all
        confirming = true
    }
    private var prompt:String {
        let saved = (store.data.saved ?? []).filter { pending.contains($0.id) }.count
        let base = clearing ? "Clear all \(pending.count) entries in \(tab.rawValue)?":"Delete this history entry?"
        return saved == 0 ? base : base+" This includes \(saved) saved \(saved == 1 ? "session":"sessions")."
    }
    private func deletePending() {
        store.deleteRecords(history:pending,saved:pending)
        if let id = editing, pending.contains(id) { editing = nil }
        if rows.count <= 3 { showAll = false }
        if rows.isEmpty { expanded = false }
        pending.removeAll()
    }
    private func entry(_ row:Record) -> some View {
        VStack(alignment:.leading,spacing:4) {
            HStack(alignment:.firstTextBaseline,spacing:9) {
                Text(row.name).font(.body.weight(.semibold)).lineLimit(2)
                    .frame(maxWidth:.infinity,alignment:.leading)
                Text(row.countValue.map { String($0) } ?? display(row.duration,fractions:tab == .watch))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
            }
            if let note = row.notes?.trimmingCharacters(in:.whitespacesAndNewlines), !note.isEmpty {
                Text(note).font(.subheadline).fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
            }
            HStack(spacing:8) {
                Text(row.date.formatted(date:.abbreviated,time:.omitted)+" · "+clockText(row.date,.current,store.data.use24))
                    .font(.caption).foregroundStyle(dim).frame(maxWidth:.infinity,alignment:.leading)
                Button("Rename") { name = row.name; editing = row.id }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(colors.text).frame(minHeight:44)
                    .accessibilityLabel("Rename "+row.name)
                Button(role:.destructive) { requestDeletion([row.id]) } label: {
                    Image(systemName:"trash").frame(width:44,height:44)
                }.accessibilityLabel("Delete "+row.name)
            }
        }.padding(.top,6)
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance:25).onEnded { gesture in
            let d = gesture.translation
            if d.width < -55 && -d.width > abs(d.height)*1.5 { requestDeletion([row.id]) }
        })
    }
    var body:some View {
        let recent = rows
        if !recent.isEmpty {
            VStack(alignment:.leading,spacing:4) {
                HStack(spacing:8) {
                    Button { expanded.toggle() } label: {
                        HStack(spacing:8) {
                            Text("Recent history").font(.headline)
                            Text(String(recent.count)).font(.subheadline.monospacedDigit()).foregroundStyle(dim)
                            Spacer(minLength:0)
                            Image(systemName:expanded ? "chevron.up":"chevron.down")
                                .font(.subheadline.bold()).foregroundStyle(colors.text)
                        }.frame(minHeight:44).contentShape(Rectangle())
                    }.accessibilityValue(expanded ? "Expanded":"Collapsed")
                    if expanded {
                        Button("Clear",role:.destructive) {
                            requestDeletion(Set(recent.map(\.id)),all:true)
                        }.frame(minWidth:44,minHeight:44).accessibilityLabel("Clear "+tab.rawValue+" history")
                    }
                }
                if expanded {
                    ForEach(Array(recent.prefix(showAll ? recent.count:3))) { row in
                        Divider()
                        if editing == row.id {
                            VStack(alignment:.leading,spacing:2) {
                                TextField("Session name",text:$name).textFieldStyle(.roundedBorder)
                                    .onSubmit { rename(row.id) }
                                HStack(spacing:18) {
                                    Spacer()
                                    Button("Cancel") { editing = nil }.frame(minHeight:44)
                                    Button("Save") { rename(row.id) }.disabled(trimmed.isEmpty).frame(minHeight:44)
                                }.font(.subheadline.bold()).foregroundStyle(colors.text)
                            }.padding(.top,8).tint(colors.text)
                        } else { entry(row) }
                    }
                    if recent.count > 3 {
                        Button(showAll ? "Show less":"See all") {
                            showAll.toggle()
                            if !showAll { editing = nil; reveal() }
                        }.foregroundStyle(colors.text).frame(minHeight:44)
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
                .overlay(alignment:.top) { Divider() }
                .onChange(of:expanded) { _,open in
                    if open { reveal() } else { showAll = false; editing = nil }
                }
                .alert(prompt,isPresented:$confirming) {
                    Button(clearing ? "Clear history":"Delete",role:.destructive) { deletePending() }
                    Button("Cancel",role:.cancel) { pending.removeAll() }
                }
        }
    }
}
