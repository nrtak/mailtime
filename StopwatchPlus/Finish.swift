import SwiftUI

extension Session {
    func waiting(_ date:Date) -> Bool { !stopwatch && deadline == nil && (anchor ?? date) > date }
}

extension Ledger {
    @discardableResult mutating func coordinate(_ ids:Set<UUID>, by end:Date, now:Date, together:Bool = false) -> Bool {
        let rows = sessions.indices.filter { ids.contains(sessions[$0].id) }
        guard ids.count >= 2, rows.count == ids.count, rows.allSatisfy({ i in
            let s = sessions[i]
            return !s.started && !s.stopwatch && s.deadline == nil && (together || end.timeIntervalSince(now) >= s.total)
        }) else { return false }
        let token = UUID()
        for i in rows {
            sessions[i].cohort = together ? nil:token
            let start = end.addingTimeInterval(-sessions[i].total)
            sessions[i].anchor = together ? now:start
        }
        return true
    }
}

func planTime(_ date:Date, relativeTo now:Date, use24:Bool) -> String {
    let time = clockText(date,.current,use24,seconds:Calendar.current.component(.second,from:date) != 0)
    return Calendar.current.isDate(date,inSameDayAs:now) ? time : date.formatted(date:.abbreviated,time:.omitted)+" "+time
}

struct FinishTogether:View {
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    @State private var ids = Set<UUID>()
    @State private var simultaneous = false
    @State private var name = ""
    @State private var custom = false
    @State private var end = Date().addingTimeInterval(3600)
    @State private var failed = false
    var ready:[Session] { store.data.sessions.filter { !$0.stopwatch && !$0.started && $0.deadline == nil } }
    var longest:Double { ready.filter { ids.contains($0.id) }.map(\.total).max() ?? 0 }
    var body:some View {
        NavigationStack {
            Form {
                if let groups = store.data.groups, !groups.isEmpty {
                    Section("Saved groups") {
                        ForEach(groups) { group in
                            Button(group.name) {
                                ids = group.members.intersection(Set(ready.map(\.id)))
                                simultaneous = group.simultaneous
                                failed = ids != group.members
                            }.disabled(!group.members.isSubset(of:Set(ready.map(\.id))))
                        }.onDelete { indices in
                            let removed = indices.map { ($0,groups[$0]) }
                            store.rememberDeletion("Timer group deleted",.groups(removed))
                            store.data.groups?.remove(atOffsets:indices)
                            store.persist()
                        }
                        Text("A group is available when all its timers are ready.").font(.caption)
                    }
                }
                Section {
                    Picker("Mode",selection:$simultaneous) {
                        Text("Finish Together").tag(false)
                        Text("Start Together").tag(true)
                    }.pickerStyle(.segmented)
                    if !simultaneous {
                    Picker("Finish",selection:$custom) {
                        Text("Earliest finish").tag(false)
                        Text("Choose time").tag(true)
                    }.pickerStyle(.segmented)
                    if custom { DatePicker("Finish together at",selection:$end,in:Date()...) }
                    else if !ids.isEmpty { Text("Finishes in "+display(longest)).monospacedDigit() }
                    }
                    TextField("Save as group (optional)",text:$name)
                } footer: {
                    Text(simultaneous ? "All selected timers start now.":"Choose at least two ready timers. Shorter timers start later so all finish together. Adjusting a timer afterwards only changes that timer.")
                }
                Section("Ready timers") {
                    if ready.count < 2 { Text("Save or reset at least two timers to set a shared finish.") }
                    ForEach(ready) { s in
                        Button {
                            if ids.contains(s.id) { ids.remove(s.id) } else { ids.insert(s.id) }
                        } label: {
                            HStack {
                                Image(systemName:ids.contains(s.id) ? "checkmark.circle.fill":"circle")
                                VStack(alignment:.leading) {
                                    Text(s.name).foregroundStyle(ink)
                                }
                                Spacer()
                                Text(display(s.total)).monospacedDigit()
                            }
                        }
                    }
                }
                if !simultaneous && ids.count >= 2 {
                    Section("Start times") {
                        TimelineView(.periodic(from:.now,by:1)) { tick in
                            let finish = custom ? end : tick.date.addingTimeInterval(longest)
                            VStack(alignment:.leading,spacing:10) {
                                ForEach(ready.filter { ids.contains($0.id) }.sorted { $0.total > $1.total }) { timer in
                                    HStack {
                                        Text("Start "+timer.name)
                                        Spacer()
                                        Text(planTime(finish.addingTimeInterval(-timer.total),relativeTo:tick.date,use24:store.data.use24)).monospacedDigit()
                                    }
                                }
                                Divider()
                                Text("Finish at "+planTime(finish,relativeTo:tick.date,use24:store.data.use24)).font(.subheadline.bold())
                            }
                        }
                    }
                }
                if failed || (!simultaneous && custom && end.timeIntervalSinceNow < longest) {
                    Text("Choose a later finish to allow time for the longest timer.").foregroundStyle(.red)
                }
            }
            .safeAreaInset(edge:.bottom) { DeletionBar() }
            .navigationTitle("Timer groups").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button {
                        let now = Date()
                        let target = custom ? end:now.addingTimeInterval(longest)
                        guard store.data.coordinate(ids,by:target,now:now,together:simultaneous) else { failed = true; return }
                        let title = name.trimmingCharacters(in:.whitespacesAndNewlines)
                        if !title.isEmpty {
                            store.data.groups = [TimerGroup(name:title,members:ids,simultaneous:simultaneous)] + (store.data.groups ?? [])
                        }
                        store.undoState[.timers] = nil
                        store.persist()
                        store.refresh(ask:true)
                        store.syncActivities()
                        store.pulse()
                        dismiss()
                    } label: {
                        if custom { Text("Schedule") }
                        else { Label("Start",systemImage:"play.fill").labelStyle(.titleAndIcon) }
                    }.disabled(ids.count < 2 || (!simultaneous && custom && end.timeIntervalSinceNow < longest))
                }
            }.onChange(of:simultaneous) { _,_ in custom = false; failed = false }.onChange(of:end) { _,_ in failed = false }
        }
    }
}
