import SwiftUI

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
                    "\(steps[p.index % steps.count].name) · Round \(p.index/steps.count+1) of \(rounds)"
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
            || ($0.notes ?? "").localizedCaseInsensitiveContains(search)
        }
    }
    var body:some View {
        NavigationStack {
            List {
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
            .searchable(text:$search,prompt:"Names and notes")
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
