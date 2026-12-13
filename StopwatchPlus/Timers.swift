import SwiftUI

struct Timers: View {
    @EnvironmentObject var store: Store
    @Binding var sheet: Sheet?
    let focused: UUID?

    var body: some View {
        let list = store.data.sessions.filter { !$0.stopwatch }
            .sorted { a,b in
                if (a.id == focused) != (b.id == focused) { return a.id == focused }
                return a.favorite == true && b.favorite != true
            }
        VStack(spacing:12) {
            ForEach(list) { timer in
                TimerRow(timer:timer, edit:{ sheet = .session(timer) })
            }
        }
    }
}

private extension Store {
    func makeQuick(_ seconds:Int) -> Session {
        let title = seconds%60 == 0 ? "\(seconds/60) min":"Quick · "+display(Double(seconds))
        return Session(title,[Phase("Quick",seconds)])
    }
}
extension Store {
    @discardableResult func startQuick(_ seconds:Int, name:String = "") -> UUID {
        var t = makeQuick(seconds)
        if !name.isEmpty { t.name = name }
        let now = Date()
        if let old = data.sessions.first(where:{ $0.quick == true && $0.favorite != true && $0.name == t.name && $0.steps.first?.seconds == seconds && !$0.started }) {
            t = old
        }
        t.quick = true
        t.tone = data.quickTone ?? .chime
        t.toggle(now)
        save(t)
        return t.id
    }
}

private extension Session {
    var dismissOnFinish: Bool { deadline != nil || (quick == true && favorite != true) }
}

private struct TimerRow: View {
    @EnvironmentObject var store:Store
    let timer: Session
    let edit: () -> Void

    var body: some View {
        TimelineView(.periodic(from:.now,by:1)) { tick in
            let now = tick.date
            let pos = timer.position(now)
            let done = timer.done(now) || pos.index >= timer.count
            let waiting = timer.waiting(now)
            let multi = timer.count > 1
            let overtime = done && timer.overtime
            let value = overtime ? floor(timer.elapsed(now)-timer.total) : (timer.started ? pos.left:timer.total)
            VStack(alignment:.leading,spacing:6) {
                HStack(spacing:8) {
                    VStack(alignment:.leading,spacing:3) {
                        Text(timer.name).font(.headline).lineLimit(2)
                        Text((overtime ? "+":"")+display(value)).digits(34)
                            .foregroundStyle(timer.active ? sea:ink)
                        if waiting, let start = timer.anchor {
                            Text("Starts in "+display(start.timeIntervalSince(now))).font(.caption)
                        } else if done {
                            Text("Finished").font(.caption)
                        } else if let end = timer.deadline {
                            Text(end.formatted(date:.abbreviated,time:.shortened)).font(.caption)
                        } else if multi {
                            Text(timer.started ? "\(timer.phase(pos.index).name) · Round \(pos.index/timer.strideCount+1) of \(timer.rounds)" : "\(timer.rounds) rounds · "+timer.steps.map { display(Double($0.seconds)) }.joined(separator:" / "))
                                .font(.caption).foregroundStyle(dim)
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    if waiting || (timer.deadline != nil && !done) {
                        Button("Cancel") { store.reset(timer) }.frame(minHeight:44)
                    } else {
                        if !timer.started { Button("Edit",action:edit).frame(minWidth:44,minHeight:44) }
                        let title = done ? (timer.dismissOnFinish ? "Dismiss":"Restart"):timer.active ? "Pause":timer.started ? "Resume":"Start"
                        Button(title) {
                            if done { store.reset(timer,restart:!timer.dismissOnFinish) }
                            else { store.change(timer) { $0.toggle(Date()) } }
                        }.padding(.horizontal,14).frame(minWidth:78,minHeight:44)
                            .foregroundStyle(Color.black).background(actionFill,in:RoundedRectangle(cornerRadius:14))
                    }
                }
                if timer.started && timer.deadline == nil && !waiting && !(done && timer.dismissOnFinish) {
                    HStack {
                        Button(timer.dismissOnFinish ? "Dismiss":"Reset") { store.reset(timer) }.frame(minHeight:44)
                        Spacer()
                        if multi && !done {
                            Button("Skip phase") { store.change(timer) { $0.adjust(0,at:Date(),skip:true) } }.frame(minHeight:44)
                        }
                    }
                }
            }.font(.subheadline.weight(.semibold)).buttonStyle(.plain).tint(sea)
                .panel().contextMenu {
                    Button("Full screen") { store.expanded = DisplayTarget(session:timer.id) }
                }
        }
    }
}

extension Store {
    @discardableResult func repeatTimer() -> UUID? {
        guard var timer = data.lastTimer, timer.deadline == nil, !timer.stopwatch else { return nil }
        timer.reset()
        timer.id = UUID()
        timer.quick = true
        timer.favorite = nil
        timer.toggle(Date())
        save(timer)
        return timer.id
    }
}


