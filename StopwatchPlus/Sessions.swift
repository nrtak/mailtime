import SwiftUI

struct Watches: View {
    @EnvironmentObject var store: Store
    @Binding var selected: UUID?
    @Binding var sheet: Sheet?
    @State private var label = ""
    @State private var editing: UUID?
    var body:some View {
        VStack(spacing:18) {
            let watches = store.data.sessions.filter(\.stopwatch)
        if let s = watches.first(where:{$0.id == selected}) ?? watches.first {
            ScrollView(.horizontal,showsIndicators:false) {
                HStack {
                    ForEach(watches) { w in
                        Button { selected = w.id } label: {
                            HStack {
                                Circle().fill(w.active ? sea : dim.opacity(0.55)).frame(width:7,height:7)
                                Text(w.name)
                                if w.active && w.id != s.id {
                                    TimelineView(.periodic(from:.now,by:1)) { t in Text(display(floor(w.elapsed(t.date)))).monospacedDigit() }
                                }
                            }.font(.subheadline.weight(.semibold)).padding(.horizontal,18).frame(height:40)
                                .background(w.id == s.id ? sea.opacity(0.13) : milk,in:Capsule())
                                .foregroundStyle(w.id == s.id ? sea:dim)
                        }
                    }
                }
            }
            let fastest = s.best
            TimelineView(.animation(minimumInterval:1.0/30,paused:!s.active)) { tick in
                let elapsed = s.elapsed(tick.date)
                let lap = s.lapTime(tick.date)
                ZStack {
                    Dial(seconds:lap,best:fastest)
                    VStack(spacing:9) {
                        Text(s.active ? "LAP \(s.splits.count+1)" : s.started ? "PAUSED" : "READY")
                            .font(.caption.bold()).tracking(2).foregroundStyle(sea)
                        let value = display(elapsed,fractions:true)
                        Text("\(String(value.dropLast(3)))\(Text(String(value.suffix(3))).foregroundColor(sea))")
                            .digits(52).frame(maxWidth:236)
                        if let best = fastest {
                            Text("Lap "+display(lap,fractions:true)).digits(17).foregroundStyle(lap > best ? .orange:dim)
                        } else { Text("MIN   SEC   CS").font(.caption2.bold()).tracking(1).foregroundStyle(dim) }
                    }.padding(.horizontal,52)
                }.frame(maxWidth:345).frame(maxWidth:.infinity)
            }
            HStack(spacing:14) {
                if s.active || !s.started {
                    Action("Lap","flag.fill") { store.change(s) { $0.lap(Date()) } }.disabled(!s.active).opacity(s.active ? 1:0.5)
                } else { Action("Reset","arrow.counterclockwise") { store.reset(s) } }
                Action(s.active ? "Pause":s.started ? "Resume":"Start",s.active ? "pause.fill":"play.fill",s.active ? .orange:orange) {
                    store.change(s) { $0.toggle(Date()) }
                }
            }
            GhostPanel(session:s)
            if s.started { SaveButton(session:s,sheet:$sheet) }
            HStack {
                Text("Laps").font(.title3.bold())
                if let best = fastest {
                    Label(display(best,fractions:true),systemImage:"medal.fill").font(.caption.bold()).monospacedDigit().foregroundStyle(.orange)
                }
                Spacer()
                Menu {
                    Button("Rename",systemImage:"pencil") { sheet = .session(s) }
                    if !s.splits.isEmpty { ShareLink(item:report(s.name,s.splits)) { Label("Share laps",systemImage:"square.and.arrow.up") } }
                    if watches.count > 1 { Button("Delete",role:.destructive) { store.reset(s,delete:true) } }
                } label: { Image(systemName:"slider.horizontal.3").frame(width:44,height:44) }.accessibilityLabel("Stopwatch options")
            }
            if s.splits.isEmpty {
                Text("Tap Lap while running to record a split.").font(.subheadline).foregroundStyle(dim).frame(maxWidth:.infinity).panel()
            } else {
                let best = s.best
                let slow = s.splits.map(\.duration).max()
                HStack { Text("LAP"); Spacer(); Text("LAP TIME"); Text("TOTAL").frame(width:108,alignment:.trailing) }.font(.caption.bold()).foregroundStyle(dim)
                LazyVStack(spacing:14) {
                    ForEach(Array(s.splits.enumerated().reversed()),id:\.element.id) { i,split in
                        Button {
                            label = split.label; editing = split.id
                        } label: {
                            HStack {
                                Text(split.label.isEmpty ? String(format:"%02d",i+1):split.label).lineLimit(1)
                                Spacer()
                                Text(display(split.duration,fractions:true)).digits(18)
                                    .foregroundStyle(split.duration == best ? sea:split.duration == slow ? Color.orange:ink)
                                Text(display(split.stamp,fractions:true)).digits(17).foregroundStyle(dim).frame(width:108,alignment:.trailing)
                            }.frame(minHeight:40).contentShape(Rectangle())
                        }
                        Divider()
                    }
                }
            }
        }
    }
        .alert("Lap label",isPresented:Binding(get:{editing != nil},set:{ show in if !show { DispatchQueue.main.async { editing = nil } } })) {
        TextField("Label",text:$label)
        Button("Save") {
            if let id = editing, let s = store.data.sessions.first(where:{$0.splits.contains(where:{$0.id == id})}) {
                store.change(s) { w in if let i = w.splits.firstIndex(where:{$0.id == id}) { w.splits[i].label = label } }
            }
        }
        Button("Cancel",role:.cancel) {}
    }
    }
}

func report(_ name:String,_ splits:[Split]) -> String {
    var lines = [name, "Lap · Duration · Elapsed"]
    for (i,split) in splits.enumerated() {
        lines.append("\(i+1) \(split.label) · "+display(split.duration,fractions:true)+" · "+display(split.stamp,fractions:true))
    }
    return lines.joined(separator:"\n")
}


struct GhostPanel:View {
    @EnvironmentObject var store:Store
    let session:Session
    var body:some View {
        let candidates = (store.data.saved ?? []).filter { $0.action == "Stopwatch" }
        let match = candidates.first { $0.id == session.ghost }
        HStack {
            Menu {
                Button("Off") { store.change(session) { $0.ghost = nil } }
                if candidates.isEmpty { Text("Save a stopwatch session first.") }
                ForEach(candidates) { r in
                    Button(r.name+" · "+display(r.duration,fractions:true)+" · "+r.date.formatted()) {
                        store.change(session) { $0.ghost = r.id }
                    }
                }
            } label: { Label(match?.name ?? "Ghost stopwatch",systemImage:"figure.run").lineLimit(1) }
            Spacer()
            Expand(id:session.id)
        }.foregroundStyle(sea)
        if let r = match {
            TimelineView(.periodic(from:.now,by:0.1)) { tick in
                let index = session.splits.count
                let goal = index < r.splits.count ? r.splits[index].stamp:r.duration
                let delta = session.elapsed(tick.date)-goal
                VStack(alignment:.leading,spacing:6) {
                    Text(index < r.splits.count ? "Split \(index+1) target":"Finish target").font(.caption.bold())
                    HStack {
                        Text(display(goal,fractions:true))
                        Spacer()
                        Text(display(abs(delta),fractions:true)+(delta > 0 ? " over":" left"))
                    }.monospacedDigit()
                    if index > 0 && index <= r.splits.count {
                        let gap = session.splits[index-1].stamp-r.splits[index-1].stamp
                        Text("Split \(index) · "+display(abs(gap),fractions:true)+(gap > 0 ? " behind":gap == 0 ? " tied":" ahead")).font(.caption)
                    }
                }.panel()
            }
        }
    }
}

