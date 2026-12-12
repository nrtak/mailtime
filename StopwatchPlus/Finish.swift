import SwiftUI

extension Session {
    func waiting(_ date:Date) -> Bool { !stopwatch && deadline == nil && (anchor ?? date) > date }
}

extension Ledger {
    @discardableResult mutating func coordinate(_ ids:Set<UUID>, by end:Date, now:Date) -> Bool {
        let rows = sessions.indices.filter { ids.contains(sessions[$0].id) }
        guard ids.count >= 2, rows.count == ids.count, rows.allSatisfy({ i in
            let s = sessions[i]
            return !s.started && !s.stopwatch && s.deadline == nil && end.timeIntervalSince(now) >= s.total
        }) else { return false }
        for i in rows {
            let start = end.addingTimeInterval(-sessions[i].total)
            sessions[i].anchor = start
        }
        return true
    }
}

struct FinishTogether:View {
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    @State private var ids = Set<UUID>()
    @State private var custom = false
    @State private var end = Date().addingTimeInterval(3600)
    @State private var failed = false
    var ready:[Session] { store.data.sessions.filter { !$0.stopwatch && !$0.started && $0.deadline == nil } }
    var longest:Double { ready.filter { ids.contains($0.id) }.map(\.total).max() ?? 0 }
    var body:some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Finish",selection:$custom) {
                        Text("Earliest finish").tag(false)
                        Text("Choose time").tag(true)
                    }.pickerStyle(.segmented)
                    if custom { DatePicker("Finish together at",selection:$end,in:Date()...) }
                    else if !ids.isEmpty { Text("Finishes in "+display(longest)).monospacedDigit() }
                } footer: {
                    Text("Choose at least two ready timers. Shorter timers start later so all finish together. Adjusting a timer afterwards only changes that timer.")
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
                                    if ids.contains(s.id) {
                                        if custom {
                                            Text("Starts "+end.addingTimeInterval(-s.total).formatted(date:.abbreviated,time:.standard))
                                                .font(.caption).foregroundStyle(dim)
                                        } else {
                                            Text(longest == s.total ? "Starts now":"Starts in "+display(longest-s.total))
                                                .font(.caption).foregroundStyle(dim)
                                        }
                                    }
                                }
                                Spacer()
                                Text(display(s.total)).monospacedDigit()
                            }
                        }
                    }
                }
                if failed || (custom && end.timeIntervalSinceNow < longest) {
                    Text("Choose a later finish to allow time for the longest timer.").foregroundStyle(.red)
                }
            }
            .navigationTitle("Finish Together").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button(custom ? "Schedule":"Start") {
                        let now = Date()
                        let target = custom ? end:now.addingTimeInterval(longest)
                        guard store.data.coordinate(ids,by:target,now:now) else { failed = true; return }
                        store.undoState = nil
                        store.persist()
                        store.refresh(ask:true)
                        store.syncActivities()
                        store.pulse()
                        dismiss()
                    }.disabled(ids.count < 2 || (custom && end.timeIntervalSinceNow < longest))
                }
            }.onChange(of:end) { _,_ in failed = false }
        }
    }
}
