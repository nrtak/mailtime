import SwiftUI

func cityName(_ id:String) -> String { String(id.split(separator:"/").last ?? "").replacingOccurrences(of:"_",with:" ") }
func clockText(_ date:Date, _ zone:TimeZone, _ use24:Bool, seconds:Bool = false) -> String {
    var cal = Calendar(identifier:.gregorian)
    cal.timeZone = zone
    let h = cal.component(.hour,from:date)
    let m = cal.component(.minute,from:date)
    let s = cal.component(.second,from:date)
    return String(format:use24 ? "%02d:%02d":"%d:%02d",use24 ? h:(h+11)%12+1,m)
        + (seconds ? String(format:":%02d",s):"") + (use24 ? "":h >= 12 ? " PM":" AM")
}

func cityDay(_ date:Date, _ zone:TimeZone) -> String {
    let formatter = DateFormatter()
    formatter.timeZone = zone
    formatter.dateFormat = "EEE, MMM d"
    return formatter.string(from:date)
}

struct Clocks: View {
    @EnvironmentObject var store:Store
    @State var offset = 0.0
    var body:some View {
        TimelineView(.periodic(from:.now,by:1)) { tick in
            let now = tick.date.addingTimeInterval(offset*3600)
            let cal = Calendar.current
            let h = cal.component(.hour,from:now)
            let m = cal.component(.minute,from:now)
            let s = cal.component(.second,from:now)
            VStack(spacing:13) {
                Dial(seconds:Double(h*3600+m*60+s),clock:true).frame(maxWidth:262).frame(maxWidth:.infinity).overlay(alignment:.topTrailing) { Expand(id:nil) }
                Text(clockText(now,.current,store.data.use24,seconds:true)).digits(38)
                Text(now.formatted(date:.complete,time:.omitted)).font(.subheadline).foregroundStyle(dim)
                DisclosureGroup(offset == 0 ? "Compare time zones":String(format:"%+.1f hours",offset)) {
                    HStack {
                        Text("Time offset")
                        Spacer()
                        Button("Now") { offset = 0 }.foregroundStyle(sea)
                    }
                    Slider(value:$offset,in:-12...12,step:0.5)
                }.panel()
                ForEach(store.data.cities,id:\.self) { id in
                    if let zone = TimeZone(identifier:id) {
                        let components = Calendar.current.dateComponents(in:zone,from:now)
                        HStack {
                            VStack(alignment:.leading,spacing:5) {
                                Text(cityName(id)).font(.headline)
                                Text(cityDay(now,zone)).font(.caption).foregroundStyle(dim)
                            }
                            Spacer()
                            Image(systemName:(6..<18).contains(components.hour ?? 0) ? "sun.max.fill":"moon.fill").foregroundStyle(sea)
                            Text(clockText(now,zone,store.data.use24)).digits(23)
                        }.panel().contextMenu {
                            Button("Remove",role:.destructive) { store.data.cities.removeAll { $0 == id }; store.persist() }
                        }
                    }
                }
            }
        }
    }
}
struct CityPicker:View {
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    @State var query = ""
    var body: some View {
        NavigationStack {
            List(TimeZone.knownTimeZoneIdentifiers.filter { !store.data.cities.contains($0) && (query.isEmpty || cityName($0).localizedCaseInsensitiveContains(query) || $0.localizedCaseInsensitiveContains(query)) },id:\.self) { id in
                Button { store.data.cities.append(id); store.persist(); dismiss() } label: {
                    VStack(alignment:.leading) { Text(cityName(id)); Text(id).font(.caption).foregroundStyle(dim) }
                }
            }.searchable(text:$query).navigationTitle("Add city")
                .toolbar { Button("Cancel") { dismiss() } }
        }
    }
}
struct Counters:View {
    @EnvironmentObject var store: Store
    @Binding var sheet:Sheet?
    @State var deletion: Tally?
    func change(_ id:UUID, _ update:(inout Tally)->Void) {
        guard let i = store.data.counters.firstIndex(where:{$0.id == id}) else { return }
        update(&store.data.counters[i])
        store.pulse(); store.persist()
    }
    var body:some View {
        VStack(spacing:18) {
            if store.data.counters.isEmpty { Button("Add counter") { sheet = .counter(Tally("")) }.foregroundStyle(sea) }
            ForEach(store.data.counters.sorted { $0.favorite == true && $1.favorite != true }) { counter in
                VStack(spacing:12) {
                    HStack {
                        Text(counter.name).font(.headline)
                        Spacer()
                        Button { change(counter.id) { $0.undo() } } label: {
                            Image(systemName:"arrow.uturn.backward").frame(width:44,height:44)
                        }.disabled(counter.previous == nil).opacity(counter.previous == nil ? 0:1).accessibilityLabel("Undo")
                        Menu {
                            Button(counter.favorite == true ? "Unpin":"Pin to top",systemImage:"star") {
                                change(counter.id) { $0.favorite = $0.favorite != true }
                            }
                            Button("Edit") { sheet = .counter(counter) }
                            Button("Reset") { change(counter.id) { $0.set(0) } }
                            Button("Delete",role:.destructive) { deletion = counter }
                        } label: { Image(systemName:"ellipsis").frame(width:44,height:44) }.accessibilityLabel("Options")
                    }
                    HStack {
                        Button { change(counter.id) { $0.set($0.value-$0.step) } } label: {
                            Image(systemName:"minus").frame(width:62,height:62).crystal()
                        }.accessibilityLabel("Subtract \(counter.step)")
                        Button { change(counter.id) { $0.set($0.value+$0.step) } } label: {
                            Text(String(counter.value)).digits(59).contentTransition(.numericText()).frame(maxWidth:.infinity).contentShape(Rectangle())
                        }.accessibilityHint("Add \(counter.step)")
                        Button { change(counter.id) { $0.set($0.value+$0.step) } } label: {
                            Image(systemName:"plus").font(.title2.bold()).frame(width:64,height:64).background(orange,in:Circle()).foregroundStyle(Color.black)
                        }.accessibilityLabel("Add \(counter.step)")
                    }
                    if counter.goal > 0 {
                        ProgressView(value:min(1,Double(counter.value)/Double(counter.goal))).tint(sea)
                        Text(counter.value >= counter.goal ? "Goal reached":"Goal  \(counter.goal)").font(.subheadline).foregroundStyle(sea)
                    } else if counter.step != 1 { Text("Step  \(counter.step)").font(.caption).foregroundStyle(dim) }
                }.panel()
            }
        }.confirmationDialog("Delete this counter?",isPresented:Binding(get:{deletion != nil},set:{ if !$0 { deletion = nil } }),presenting:deletion) { t in
            Button("Delete "+t.name,role:.destructive) { store.data.counters.removeAll { $0.id == t.id }; store.persist() }
        }
    }
}


func dialSeconds(_ date:Date, calendar:Calendar = .current) -> Double {
    let hours = calendar.component(.hour,from:date)
    let minutes = calendar.component(.minute,from:date)
    let seconds = calendar.component(.second,from:date)
    return Double(hours*3600 + minutes*60 + seconds)
}

