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

enum ClockLayout: String, CaseIterable {
    case classic = "Classic", numbered = "Numbered dial", minimal = "Minimal digital"
    case precision = "Digital with seconds", stacked = "Stacked digital"
    case inset = "Dial with inset time", paired = "Dial beside time"
}
enum ClockTint: String, CaseIterable {
    case theme = "Theme", teal = "Calico teal", ocean = "Ocean blue", plum = "Plum"
    var hand: Color? { self == .teal ? brandFill : color }
    var color: Color? {
        switch self {
        case .theme: return nil
        case .teal: return brandText
        case .ocean: return Look.rgb(Look.current.dark ? 0x95D1FF:0x316793)
        case .plum: return Look.rgb(Look.current.dark ? 0xE1B4DC:0x835077)
        }
    }
}

struct ClockFaceView: View {
    @EnvironmentObject var store: Store
    let date: Date
    var compact = false
    var previewLayout: ClockLayout? = nil
    private var layout: ClockLayout { previewLayout ?? ClockLayout(rawValue:store.data.clockStyle ?? "") ?? .classic }
    private var tint: Color? { ClockTint(rawValue:store.data.clockColor ?? "")?.color }
    private func dial(_ size:CGFloat) -> some View {
        let c = Calendar.current.dateComponents([.hour,.minute,.second],from:date)
        let seconds = (c.hour ?? 0)*3600 + (c.minute ?? 0)*60 + (c.second ?? 0)
        return Dial(seconds:Double(seconds),clock:true,numbered:layout == .numbered,accent:ClockTint(rawValue:store.data.clockColor ?? "")?.hand)
            .frame(maxWidth:size)
    }
    private func digital(_ size:CGFloat, seconds:Bool = false) -> some View {
        Text(clockText(date,.current,store.data.use24,seconds:seconds))
            .font(.system(size:size,weight:.medium,design:layout == .precision ? .monospaced : .rounded))
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.55).foregroundStyle(tint ?? ink)
    }
    @ViewBuilder private var content: some View {
        let width:CGFloat = compact ? 154 : 262
        switch layout {
        case .classic:
            VStack(spacing:10) { dial(width); digital(compact ? 25 : 38,seconds:true) }
        case .numbered:
            dial(width)
        case .minimal:
            digital(compact ? 44 : 66)
        case .precision:
            digital(compact ? 31 : 45,seconds:true)
        case .stacked:
            let h = Calendar.current.component(.hour,from:date)
            let m = Calendar.current.component(.minute,from:date)
            VStack(spacing:0) {
                Text(String(format:"%02d",store.data.use24 ? h : (h+11)%12+1))
                Text(String(format:"%02d",m))
                if !store.data.use24 { Text(h<12 ? "AM" : "PM").font(.caption.bold()) }
            }.font(.system(size:compact ? 42 : 60,weight:.semibold,design:.rounded)).monospacedDigit().foregroundStyle(tint ?? ink)
        case .inset:
            dial(width).overlay { GeometryReader { box in
                digital(compact ? 10 : 14).position(x:box.size.width/2,y:box.size.height*0.70)
            }}
        case .paired:
            HStack(spacing:12) { dial(compact ? 100 : 144); digital(compact ? 21 : 32) }
        }
    }
    var body: some View {
        content.frame(maxWidth:.infinity).accessibilityElement(children:.ignore)
            .accessibilityLabel("Time").accessibilityValue(clockText(date,.current,store.data.use24,seconds:layout == .precision || layout == .classic))
    }
}

private struct FaceThumbnail: View {
    let layout: ClockLayout
    private func digits(_ text:String, _ size:CGFloat) -> some View {
        Text(text).font(.system(size:size,weight:.semibold,design:.rounded))
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
    }
    private func dial(_ size:CGFloat, numbers:Bool = false) -> some View {
        ZStack {
            Circle().stroke(lineWidth:1.3)
            if numbers {
                ForEach(0..<4,id:\.self) { index in
                    digits(["12","3","6","9"][index],size*0.18)
                        .offset(x:index == 1 ? size*0.36:index == 3 ? -size*0.36:0,
                                y:index == 0 ? -size*0.35:index == 2 ? size*0.35:0)
                }
            }
            Path { path in
                path.move(to:CGPoint(x:size*0.30,y:size*0.36))
                path.addLine(to:CGPoint(x:size*0.50,y:size*0.50))
            }.stroke(style:StrokeStyle(lineWidth:2,lineCap:.round))
            Path { path in
                path.move(to:CGPoint(x:size*0.50,y:size*0.50))
                path.addLine(to:CGPoint(x:size*0.72,y:size*0.35))
            }.stroke(dialAccent,style:StrokeStyle(lineWidth:1.8,lineCap:.round))
        }.frame(width:size,height:size)
    }
    @ViewBuilder var body: some View {
        switch layout {
        case .classic:
            VStack(spacing:1) { dial(19); digits("10:10",9) }
        case .numbered: dial(29,numbers:true)
        case .minimal: digits("10:10",12)
        case .precision: digits("10:10:32",8)
        case .stacked: VStack(spacing:-2) { digits("10",15); digits("10",15) }
        case .inset: dial(29).overlay { digits("10:10",6).offset(y:7) }
        case .paired: HStack(spacing:2) { dial(14); digits("10:10",7) }
        }
    }
}

struct ClockAppearanceSettings: View {
    @EnvironmentObject var store:Store
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    private let faces = ClockLayout.allCases
    private var selection: ClockLayout { ClockLayout(rawValue:store.data.clockStyle ?? "") ?? .classic }
    private var shade: ClockTint { ClockTint(rawValue:store.data.clockColor ?? "") ?? .theme }
    private var index:Int { faces.firstIndex(of:selection) ?? 0 }

    private func select(_ face:ClockLayout) {
        guard face != selection else { return }
        store.data.clockStyle = face.rawValue
        store.persist()
    }
    private func go(_ step:Int) {
        withAnimation(reducedMotion ? nil : .easeOut(duration:0.2)) {
            select(faces[(index+step+faces.count)%faces.count])
        }
    }
    private func arrow(_ step:Int) -> some View {
        Button { go(step) } label: {
            Image(systemName:step < 0 ? "chevron.left":"chevron.right")
                .font(.headline).frame(width:44,height:48).contentShape(Rectangle())
        }.accessibilityLabel(step < 0 ? "Previous clock face":"Next clock face")
    }
    private var carousel:some View {
        VStack(spacing:0) {
            ZStack {
                TabView(selection:Binding(get:{selection},set:{select($0)})) {
                    ForEach(faces,id:\.self) { face in
                        TimelineView(.periodic(from:.now,by:1)) { tick in
                            ClockFaceView(date:tick.date,compact:true,previewLayout:face)
                        }.padding(.horizontal,42).tag(face)
                    }
                }.tabViewStyle(.page(indexDisplayMode:.never))
                HStack(spacing:0) { arrow(-1); Spacer(); arrow(1) }
            }.frame(height:215)
            Text(selection.rawValue).font(.subheadline.weight(.medium))
                .foregroundStyle(dim).padding(.bottom,12)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: go(1)
                    case .decrement: go(-1)
                    @unknown default: break
                    }
                }
        }.background(milk,in:RoundedRectangle(cornerRadius:22))
    }
    private var thumbnails:some View {
        HStack(spacing:4) {
            ForEach(faces,id:\.self) { face in
                let chosen = selection == face
                Button { select(face) } label: {
                    FaceThumbnail(layout:face).padding(.horizontal,2)
                        .frame(maxWidth:.infinity,minHeight:48)
                        .foregroundStyle(chosen ? sea:ink)
                        .background(chosen ? dialAccent.opacity(0.13):milk,in:RoundedRectangle(cornerRadius:12))
                        .overlay(RoundedRectangle(cornerRadius:12).stroke(chosen ? dialAccent:Color.clear,lineWidth:2))
                        .contentShape(Rectangle())
                }.accessibilityLabel(face.rawValue).accessibilityAddTraits(chosen ? .isSelected:[])
            }
        }
    }
    private var swatches:some View {
        HStack(spacing:2) {
            VStack(alignment:.leading,spacing:1) {
                Text("Color").font(.subheadline.weight(.medium))
                Text(shade.rawValue).font(.caption).foregroundStyle(dim)
            }
            Spacer(minLength:2)
            ForEach(ClockTint.allCases,id:\.self) { choice in
                let chosen = choice == shade
                Button {
                    store.data.clockColor = choice.rawValue
                    store.persist()
                } label: {
                    ZStack {
                        Circle().fill(choice.hand ?? dialAccent)
                        if choice == .theme {
                            Circle().trim(from:0,to:0.5).fill(ink).rotationEffect(.degrees(135))
                        }
                        if chosen {
                            Image(systemName:"checkmark").font(.system(size:14,weight:.bold))
                                .foregroundStyle(choice == .teal || Look.current.dark ? Color.black:Color.white)
                                .shadow(color:.black.opacity(0.4),radius:1)
                            Circle().stroke(ink,lineWidth:2).padding(-4)
                        }
                    }.frame(width:30,height:30).frame(width:44,height:44).contentShape(Rectangle())
                }.accessibilityLabel(choice.rawValue).accessibilityAddTraits(chosen ? .isSelected:[])
            }
        }
    }
    var body: some View {
        VStack(spacing:12) {
            HStack {
                Text("Clock appearance").font(.headline)
                Spacer()
                Text("\(index+1) / \(faces.count)").font(.subheadline).foregroundStyle(dim)
            }
            carousel
            thumbnails
            swatches
        }.buttonStyle(.plain).foregroundStyle(ink).padding(.vertical,4)
    }
}

struct OpeningTabPicker: View {
    @Binding var choice:String
    var body:some View {
        VStack(spacing:6) {
            HStack {
                Text("Opening tab")
                Spacer()
                Text(choice).font(.subheadline.weight(.medium)).foregroundStyle(sea)
            }
            HStack(spacing:4) {
                ForEach(Page.allCases.map(\.rawValue) + ["Last used"],id:\.self) { name in
                    let selected = choice == name
                    Button { choice = name } label: {
                        Image(systemName:Page(rawValue:name)?.icon ?? "clock.arrow.circlepath")
                            .font(.title3).frame(maxWidth:.infinity,minHeight:44)
                            .foregroundStyle(selected ? sea:dim)
                            .background(selected ? dialAccent.opacity(0.13):milk,in:RoundedRectangle(cornerRadius:12))
                            .contentShape(Rectangle())
                    }.accessibilityLabel(name).accessibilityAddTraits(selected ? .isSelected:[])
                }
            }.buttonStyle(.plain)
        }
    }
}


struct Clocks: View {
    @EnvironmentObject var store:Store
    @State var offset = 0.0
    var body:some View {
        TimelineView(.periodic(from:.now,by:1)) { tick in
            let now = tick.date.addingTimeInterval(offset*3600)
            VStack(spacing:13) {
                ClockFaceView(date:now).overlay(alignment:.topTrailing) { Expand(id:nil) }
                Text(now.formatted(date:.complete,time:.omitted)).font(.subheadline).foregroundStyle(dim)
                DisclosureGroup(offset == 0 ? "Compare time zones":String(format:"%+.1f hours",offset)) {
                    HStack {
                        Text("Time offset")
                        Spacer()
                        Button("Now") { offset = 0 }.foregroundStyle(sea)
                    }
                    Slider(value:$offset,in:-12...12,step:0.5).tint(dialAccent)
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
                            Image(systemName:"plus").font(.title2.bold()).frame(width:64,height:64).background(actionFill,in:Circle()).foregroundStyle(Color.black)
                        }.accessibilityLabel("Add \(counter.step)")
                    }
                    if counter.goal > 0 {
                        ProgressView(value:min(1,Double(counter.value)/Double(counter.goal))).tint(dialAccent)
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
