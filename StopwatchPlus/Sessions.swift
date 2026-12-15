import SwiftUI

struct Watches: View {
    @Environment(\.dashboardHeight) private var availableHeight
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store: Store
    @Binding var sheet: Sheet?
    @State private var label = ""
    @State private var editing: UUID?
    @State private var allLaps = false
    var body:some View {
        VStack(spacing:10) {
        if let s = store.data.sessions.first(where:{ $0.stopwatch }) {
            let fastest = s.best
                let limit = availableHeight < 680 ? 1:3
                let lapSpace:CGFloat = s.splits.isEmpty ? 0:125 + CGFloat(limit-1)*44
                let reserved:CGFloat = (availableHeight < 600 ? 196:260) + (s.started ? 60:0) + lapSpace
            let diameter = min(345,max(210,availableHeight-reserved))
            TimelineView(.animation(minimumInterval:1.0/30,paused:!s.active)) { tick in
                let elapsed = s.elapsed(tick.date)
                let lap = s.lapTime(tick.date)
                ZStack {
                    Dial(seconds:lap,best:fastest)
                    VStack(spacing:diameter < 260 ? 4:9) {
                        Text(s.active ? "LAP \(s.splits.count+1)" : s.started ? "PAUSED" : "READY")
                            .font(.caption.bold()).tracking(2).foregroundStyle(colors.text)
                        let value = display(elapsed,fractions:true)
                        Text("\(String(value.dropLast(3)))\(Text(String(value.suffix(3))).foregroundColor(colors.text))")
                            .digits(52,minimum:0.28).frame(maxWidth:236)
                        if let best = fastest {
                            Text("Lap "+display(lap,fractions:true)).digits(17).foregroundStyle(lap > best ? ink:dim)
                        }
                    }.padding(.horizontal,max(42,diameter*0.17))
                }.frame(maxWidth:diameter).frame(maxWidth:.infinity)
                    .contextMenu {
                        Button("Full screen") { store.expanded = DisplayTarget(session:s.id) }
                    }
            }
            HStack(spacing:14) {
                if s.active {
                    Action("Lap","flag.fill") { store.change(s) { $0.lap(Date()) } }
                } else if s.started { Action("Reset","arrow.counterclockwise") { store.reset(s) } }
                Action(s.active ? "Pause":s.started ? "Resume":"Start",s.active ? "pause.fill":"play.fill",primary:true) {
                    store.change(s) { $0.toggle(Date()) }
                }
            }
            if s.started { SaveButton(session:s,sheet:$sheet).id(s.id) }
            if s.splits.count > 1 || (s.started && store.data.saved?.contains(where:{ $0.action == "Stopwatch" }) == true) {
                DisclosureGroup(s.splits.count > 1 ? "Lap summary":"Compare with a saved run") {
                    if s.splits.count > 1 {
                        let times = s.splits.map(\.duration)
                        let average = times.reduce(0,+)/Double(times.count)
                        LabeledContent("Average",value:display(average,fractions:true))
                        LabeledContent("Fastest",value:display(times.min() ?? 0,fractions:true))
                        LabeledContent("Slowest",value:display(times.max() ?? 0,fractions:true))
                    }
                    if store.data.saved?.contains(where:{ $0.action == "Stopwatch" }) == true { GhostPanel(session:s) }
                }.tint(colors.text).monospacedDigit()
            }
            if !s.splits.isEmpty {
                HStack {
                    Text("Laps (\(s.splits.count))").font(.headline).accessibilityAddTraits(.isHeader)
                    if let best = fastest {
                        Text("Best "+display(best,fractions:true)).font(.caption.bold()).monospacedDigit().foregroundStyle(colors.text)
                    }
                    Spacer()
                    ShareLink(item:report(s.name,s.splits)) {
                        Text("Share").frame(minWidth:44,minHeight:44)
                    }.accessibilityLabel("Share laps")
                }
                let best = s.best
                let slow = s.splits.map(\.duration).max()
                HStack { Text("LAP"); Spacer(); Text("LAP TIME"); Text("TOTAL").frame(width:108,alignment:.trailing) }.font(.caption.bold()).foregroundStyle(dim)
                let visible = s.splits.suffix(allLaps ? s.splits.count:limit)
                LazyVStack(spacing:0) {
                    ForEach(Array(visible.reversed().enumerated()),id:\.element.id) { i,split in
                        Button {
                            label = split.label; editing = split.id
                        } label: {
                            HStack {
                                Text(split.label.isEmpty ? String(format:"%02d",s.splits.count-i):split.label).lineLimit(1)
                                Spacer()
                                Text(display(split.duration,fractions:true)).digits(18)
                                    .foregroundStyle(split.duration == best ? colors.text:split.duration == slow ? dim:ink)
                                Text(display(split.stamp,fractions:true)).digits(17).foregroundStyle(dim).frame(width:108,alignment:.trailing)
                            }.frame(minHeight:44).contentShape(Rectangle())
                        }.accessibilityHint("Rename lap")
                        Divider()
                    }
                    if s.splits.count > limit {
                        Button(allLaps ? "Show fewer laps":"See all laps") { allLaps.toggle() }
                            .foregroundStyle(colors.text).font(.subheadline.weight(.semibold)).frame(minHeight:44)
                    }
                }
                .onDisappear { allLaps = false }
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
    @Environment(\.calicoColors) private var colors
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
            } label: { Label(match?.name ?? "Choose saved session",systemImage:"figure.run").lineLimit(1) }
            Spacer()

        }.foregroundStyle(colors.text)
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
