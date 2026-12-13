import SwiftUI
import UIKit
import CoreLocation
import PhotosUI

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
    case numbered = "Numbered dial", quarter = "Quarter", minimal = "Minimal digital"
    case precision = "Digital with seconds", classic = "Classic"
    var title:String {
        switch self {
        case .numbered: return "All hours"
        case .quarter: return "Quarter hours"
        case .minimal: return "Simple digital"
        case .precision: return "Technical"
        case .classic: return "Combination"
        }
    }
    var analog:Bool { self != .minimal && self != .precision }
    static func resolve(_ key:String?) -> Self? {
        guard let key else { return nil }
        if let face = Self(rawValue:key) { return face }
        switch key {
        case "Stacked digital","Typography": return .minimal
        case "Retro LCD","Expedition","Solar": return .precision
        case "Dial with inset time","Dial beside time","Horizon": return .classic
        case "Calico","Chronograph","Tokyo","Contour","Skeleton": return .quarter
        default: return nil
        }
    }
}
enum FaceField:String, CaseIterable {
    case day = "Day", month = "Month", date = "Date"
    func value(_ date:Date) -> String {
        switch self {
        case .day: return date.formatted(.dateTime.weekday(.abbreviated))
        case .month: return date.formatted(.dateTime.month(.abbreviated))
        case .date: return date.formatted(.dateTime.day())
        }
    }
}
extension Ledger {
    static let periods = ["Morning · 6 AM","Afternoon · noon","Night · 7 PM"]
    static let standardFaces:[ClockLayout] = [.numbered,.quarter,.classic]
    var slot:Int {
        let h = Calendar.current.component(.hour,from:Date())
        return h < 6 || h >= 19 ? 2 : (h < 12 ? 0 : 1)
    }
    func planned(_ index:Int) -> ClockLayout {
        ClockLayout.resolve(faceSchedule?[String(index)]) ?? Self.standardFaces[index]
    }
    var currentFace:ClockLayout {
        if automaticFaces == true { return planned(slot) }
        return ClockLayout.resolve(clockStyle) ?? .numbered
    }
    func calendarFields(_ face:ClockLayout) -> Set<String> {
        faceCalendar?[face.rawValue] ?? (details.contains("Date") ? ["Day","Month","Date"] : [])
    }
    func calendarText(_ face:ClockLayout, _ date:Date) -> String {
        let fields = calendarFields(face)
        return FaceField.allCases.filter { fields.contains($0.rawValue) }.map { $0.value(date) }.joined(separator:"  ")
    }
    var details:Set<String> { clockDetails ?? ["Date"] }
}

extension Store {
    func chooseFace(_ face:ClockLayout, slot:Int? = nil) {
        var ledger = data
        if ledger.automaticFaces == true {
            var plan = ledger.faceSchedule ?? [:]
            plan[String(slot ?? ledger.slot)] = face.rawValue
            ledger.faceSchedule = plan
        } else {
            ledger.clockStyle = face.rawValue
        }
        data = ledger
        persist()
    }
    func favoriteFace(_ face:ClockLayout) {
        var stars = data.starredFaces ?? []
        if stars.contains(face.rawValue) { stars.remove(face.rawValue) }
        else { stars.insert(face.rawValue) }
        data.starredFaces = stars
        persist()
    }
    func stepFace(_ step:Int) {
        let all = ClockLayout.allCases
        let stars = all.filter { data.starredFaces?.contains($0.rawValue) == true }
        let list = stars.count > 1 ? stars : all
        let i = list.firstIndex(of:data.currentFace) ?? (step > 0 ? -1:0)
        chooseFace(list[(i+step+list.count)%list.count])
    }
}

// Only the user-selected weather option sends rounded coordinates off device.
@MainActor final class ClockEnvironment: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = ClockEnvironment()
    private let manager = CLLocationManager()
    @Published private(set) var fix:CLLocation?
    @Published private(set) var temperature:String?
    @Published private(set) var status = ""
    private var enabled = false
    private var weather = false
    private var request:Task<Void,Never>?
    private var nextRequest = Date.distantPast
    private var nextFix = Date.distantPast
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }
    func refresh(_ data:Ledger) {
        enabled = data.localSky == true
        weather = enabled && data.details.contains("Weather")
        if !weather {
            request?.cancel()
            request = nil
            temperature = nil
            nextRequest = .distantPast
        }
        guard enabled else { fix = nil; status = ""; nextFix = .distantPast; return }
        guard UIApplication.shared.applicationState == .active else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            if Date() >= nextFix {
                nextFix = Date().addingTimeInterval(900)
                manager.requestLocation()
            } else if let fix { forecast(fix) }
        default: clearFix()
        }
    }
    private func clearFix() {
        fix = nil
        temperature = nil
        request?.cancel()
        request = nil
        status = "Location unavailable"
        nextFix = .distantPast
    }
    func locationManagerDidChangeAuthorization(_ manager:CLLocationManager) {
        guard enabled else { return }
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            nextFix = Date().addingTimeInterval(900)
            manager.requestLocation()
        } else if manager.authorizationStatus != .notDetermined { clearFix() }
    }
    func locationManager(_ manager:CLLocationManager,didFailWithError error:Error) {
        clearFix()
        nextFix = Date().addingTimeInterval(90)
    }
    func locationManager(_ manager:CLLocationManager,didUpdateLocations locations:[CLLocation]) {
        guard enabled, let location = locations.last, location.horizontalAccuracy >= 0 else { return }
        fix = location
        status = ""
        forecast(location)
    }
    private func forecast(_ location:CLLocation) {
        guard weather, Date() >= nextRequest, UIApplication.shared.applicationState == .active else { return }
        nextRequest = Date().addingTimeInterval(3600+Double.random(in:0...180))
        let lat = String(format:"%.2f",locale:Locale(identifier:"en_US_POSIX"),location.coordinate.latitude)
        let lon = String(format:"%.2f",locale:Locale(identifier:"en_US_POSIX"),location.coordinate.longitude)
        guard let url = URL(string:"https://api.met.no/weatherapi/locationforecast/2.0/compact?lat=\(lat)&lon=\(lon)") else { return }
        var query = URLRequest(url:url,timeoutInterval:15)
        query.setValue("CalicoClock/1 github.com/nrtak/mailtime",forHTTPHeaderField:"User-Agent")
        request = Task {
            do {
                let (bytes,response) = try await URLSession.shared.data(for:query)
                guard !Task.isCancelled else { return }
                guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                      let json = try JSONSerialization.jsonObject(with:bytes) as? [String:Any],
                      let properties = json["properties"] as? [String:Any],
                      let series = properties["timeseries"] as? [[String:Any]],
                      let values = series.first?["data"] as? [String:Any],
                      let instant = values["instant"] as? [String:Any],
                      let details = instant["details"] as? [String:Any],
                      let c = details["air_temperature"] as? Double else { throw URLError(.badServerResponse) }
                temperature = Locale.current.measurementSystem == .us ? "\(Int((c*1.8+32).rounded()))°F" : "\(Int(c.rounded()))°C"
            } catch {
                if !Task.isCancelled { temperature = nil; nextRequest = Date().addingTimeInterval(900) }
            }
        }
    }
}

private struct SkyReading {
    var temperature:String?
    var elevation:String?
    var light:String?
    var sun:CGFloat?
    init(_ location:CLLocation?,_ temperature:String?,_ date:Date,_ use24:Bool) {
        self.temperature = temperature
        guard let location else { return }
        if location.verticalAccuracy >= 0 { elevation = "\(Int(location.altitude.rounded())) m" }
        // Approximate solar noon and hour angle using fractional year in radians.
        let cal = Calendar(identifier:.gregorian)
        let day = cal.ordinality(of:.day,in:.year,for:date) ?? 1
        let y = 2 * Double.pi * Double(day-1) / 365.0
        let eq = 229.18 * (0.000075 + 0.001868*cos(y) - 0.032077*sin(y) - 0.014615*cos(2*y) - 0.040849*sin(2*y))
        var dec = 0.006918 - 0.399912*cos(y) + 0.070257*sin(y)
        dec += -0.006758*cos(2*y) + 0.000907*sin(2*y) - 0.002697*cos(3*y) + 0.00148*sin(3*y)
        let lat = location.coordinate.latitude * Double.pi / 180
        let cosine = (cos(90.833 * Double.pi / 180) - sin(lat)*sin(dec))/(cos(lat)*cos(dec))
        guard abs(cosine) <= 1 else { light = cosine < 0 ? "Polar day":"Polar night"; return }
        let half = acos(cosine)*720/Double.pi
        let noon = cal.date(bySettingHour:12,minute:0,second:0,of:date) ?? date
        let zone = Double(cal.timeZone.secondsFromGMT(for:noon))/60
        let transit = noon.addingTimeInterval((zone - 4*location.coordinate.longitude - eq)*60)
        let rise = transit.addingTimeInterval(-half*60), set = transit.addingTimeInterval(half*60)
        light = "↑ "+clockText(rise,.current,use24)+"   ↓ "+clockText(set,.current,use24)
        let minutes = date.timeIntervalSince(transit)/60
        let phase = max(-720,min(720,minutes))
        let arc = abs(phase) <= half ? phase/half : (phase < 0 ? -1.0:1.0)*(1+(abs(phase)-half)/(720-half))
        sun = CGFloat(arc*15)
    }
}


struct ClockFaceView: View {
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @EnvironmentObject var store: Store
    let date: Date
    var compact = false
    var previewLayout: ClockLayout? = nil
    var thumbnail = false
    var expanded = false
    init(date:Date,compact:Bool = false,previewLayout:ClockLayout? = nil,thumbnail:Bool = false,expanded:Bool = false) {
        self.date = date
        self.compact = compact
        self.previewLayout = previewLayout
        self.thumbnail = thumbnail
        self.expanded = expanded
    }
    private var layout:ClockLayout { previewLayout ?? store.data.currentFace }
    private var calendarText:String { store.data.calendarText(layout,date) }
    private func content(at instant:Date) -> some View {
        DesignerFace(layout:layout,date:instant,use24:store.data.use24,
                     calendarText:calendarText,handStyle:store.data.handStyle,smooth:smooth)
            .frame(maxWidth:expanded ? .infinity:(compact ? 197:286))
    }
    private var smooth:Bool {
        layout.analog && !thumbnail && !reducedMotion && store.data.sweep == true
    }
    var body: some View {
        painted.modifier(FaceSurface(small:thumbnail,full:expanded))
            .frame(maxWidth:.infinity).accessibilityElement(children:.ignore)
            .accessibilityLabel("Time").accessibilityValue(clockText(date,.current,store.data.use24,seconds:layout == .precision || layout == .classic)+" "+calendarText)
    }
    @ViewBuilder private var painted:some View {
        if smooth {
            let offset = (date.timeIntervalSinceNow/1800).rounded()*1800
            TimelineView(.animation(minimumInterval:1.0/30)) { tick in
                content(at:tick.date.addingTimeInterval(offset))
            }
        } else { content(at:date) }
    }
}

// A shared 300-point drawing space keeps thumbnails and live faces in sync.
private struct DesignerFace: View {
    let layout:ClockLayout
    let date:Date
    let use24:Bool
    @Environment(\.colorScheme) private var scheme
    let calendarText:String
    let handStyle:String?
    let smooth:Bool

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width,size.height)/300
            context.translateBy(x:(size.width-300*scale)/2,y:(size.height-300*scale)/2)
            context.scaleBy(x:scale,y:scale)
            paint(context)
        }.aspectRatio(1,contentMode:.fit).accessibilityHidden(true)
    }

    private func paint(_ ctx:GraphicsContext) {
        let d = Calendar.current.dateComponents([.hour,.minute,.second,.day,.weekday],from:date)
        let h = d.hour ?? 0, m = d.minute ?? 0, s = d.second ?? 0
        func pad(_ n:Int) -> String { String(format:"%02d",n) }
        let hh = pad(use24 ? h : (h+11)%12+1), mm = pad(m)
        let time = hh+":"+mm, period = use24 ? "24H" : (h<12 ? "AM":"PM")
        let night = scheme == .dark
        let surface = night ? 0x151717:0xFFFFFF
        let foreground = night ? 0xFAFAF9:0x272422
        let hour = CGFloat(h%12)*5 + CGFloat(m)/12 + CGFloat(s)/720
        let minute = CGFloat(m) + CGFloat(s)/60
        func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ height:CGFloat,_ radius:CGFloat,_ color:Int,_ alpha:Double = 1) {
            ctx.fill(Path(roundedRect:CGRect(x:x,y:y,width:w,height:height),cornerRadius:radius),with:.color(Look.rgb(color).opacity(alpha)))
        }
        func disk(_ p:CGPoint,_ r:CGFloat) -> Path {
            Path(ellipseIn:CGRect(x:p.x-r,y:p.y-r,width:r*2,height:r*2))
        }
        func dot(_ p:CGPoint,_ r:CGFloat,_ color:Int,_ alpha:Double = 1) {
            ctx.fill(disk(p,r),with:.color(Look.rgb(color).opacity(alpha)))
        }
        let center = CGPoint(x:150,y:150)
        func point(_ t:CGFloat,_ r:CGFloat) -> CGPoint {
            let a = t * CGFloat.pi / 30
            return CGPoint(x:150+sin(a)*r,y:150-cos(a)*r)
        }
        func radial(_ t:CGFloat,_ a:CGFloat,_ b:CGFloat,_ width:CGFloat,_ color:Int) {
            var p = Path()
            p.move(to:point(t,a))
            p.addLine(to:point(t,b))
            ctx.stroke(p,with:.color(Look.rgb(color)),style:StrokeStyle(lineWidth:width,lineCap:.round))
        }
        func label(_ str:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:Int,
                   _ weight:Font.Weight = .bold,_ design:Font.Design = .monospaced,_ width:CGFloat = 0,_ vertical:Bool = false,_ tilt:Double = 0,_ blend:Bool = false) {
            var c = ctx
            c.translateBy(x:x,y:y)
            c.rotate(by:.degrees(vertical ? 90:tilt))
            if blend { c.blendMode = .screen }
            let text = c.resolve(Text(str).font(.system(size:size,weight:weight,design:design)).monospacedDigit().foregroundColor(Look.rgb(color)))
            if width > 0 {
                let measured = text.measure(in:CGSize(width:900,height:600)).width
                c.scaleBy(x:width/max(1,measured),y:1)
            }
            c.draw(text,at:.zero,anchor:.center)
        }
        let bright = Look.turquoise, detail = night ? 0x8CE8E4:Look.tealText
        let hasDate = !calendarText.isEmpty
        let seconds = CGFloat(s)+(smooth ? CGFloat(date.timeIntervalSince1970.truncatingRemainder(dividingBy:1)):0)
        if layout == .precision {
            box(2,2,296,296,50,surface)
            for i in 0..<60 {
                radial(CGFloat(i),i%5 == 0 ? 125:131,137,i%5 == 0 ? 4:2,i <= s ? bright:(night ? 0x555958:0xD5D6D4))
            }
            if hasDate { label(calendarText.uppercased(),150,71,17,detail,.bold,.rounded) }
            label(time,150,hasDate ? 138:121,66,foreground,.heavy,.rounded,214)
            let y:CGFloat = hasDate ? 203:189
            label(period,111,y,18,foreground)
            box(146,y-21,63,42,11,bright)
            label(pad(s),177,y,30,0x272422)
        } else if layout == .minimal {
            box(0,hasDate ? 68:88,300,hasDate ? 164:124,28,surface)
            label(time,150,hasDate ? 121:use24 ? 150:137,84,foreground,.medium,.rounded,252)
            if hasDate || !use24 {
                let info = [use24 ? "":period, calendarText].filter { !$0.isEmpty }.joined(separator:"   ")
                label(info,150,hasDate ? 194:186,20,detail,.semibold,.rounded)
            }
        } else {
            let combo = layout == .classic
            let scale:CGFloat = combo ? (hasDate ? 0.70:0.78):(hasDate ? 0.86:1)
            var dial = ctx
            dial.translateBy(x:150,y:150*scale)
            dial.scaleBy(x:scale,y:scale)
            dial.translateBy(x:-150,y:-150)
            drawDial(dial,hour:hour,minute:minute,seconds:seconds,accent:bright)
            if combo {
                let y:CGFloat = hasDate ? 233:267
                box(30,y-21,240,42,14,surface)
                label(time+":"+pad(s)+(use24 ? "":" "+period),150,y,29,foreground,.semibold,.rounded)
            }
            if hasDate {
                box(57,262,186,36,12,night ? 0x123F3E:0xDDF5F3)
                label(calendarText,150,280,21,detail,.bold,.rounded)
            }
        }
    }
    private func drawDial(_ ctx:GraphicsContext,hour:CGFloat,minute:CGFloat,seconds:CGFloat,accent:Int) {
        func point(_ t:CGFloat,_ r:CGFloat) -> CGPoint {
            let a = t * CGFloat.pi / 30
            return CGPoint(x:150+sin(a)*r,y:150-cos(a)*r)
        }
        func stroke(_ t:CGFloat,_ from:CGFloat,_ to:CGFloat,_ w:CGFloat,_ color:Int) {
            var p = Path()
            p.move(to:point(t,from))
            p.addLine(to:point(t,to))
            ctx.stroke(p,with:.color(Look.rgb(color)),style:StrokeStyle(lineWidth:w,lineCap:.round))
        }
        let ink = scheme == .dark ? 0xFAFAF9:0x272422
        ctx.fill(Path(ellipseIn:CGRect(x:1,y:1,width:298,height:298)),with:.color(Look.rgb(ink)))
        ctx.fill(Path(ellipseIn:CGRect(x:6,y:6,width:288,height:288)),with:.color(Look.rgb(scheme == .dark ? 0x151717:0xFFFFFF)))
        for i in 0..<60 {
            let t = CGFloat(i), major = i%5 == 0
            let show = major && (layout == .numbered || i%15 == 0)
            if show {
                let n = i == 0 ? 12:i/5
                ctx.draw(Text(String(n)).font(.system(size:layout == .numbered ? 25:30,weight:.semibold,design:.rounded)).foregroundColor(Look.rgb(ink)),at:point(t,116))
            } else {
                stroke(t,major ? 115:132,137,major ? 5:1.6,major ? ink:0xABAFAE)
            }
        }
        let weight:CGFloat = handStyle == "Bold" ? 1.3:handStyle == "Slim" ? 0.7:1
        stroke(hour,0,66,10*weight,ink)
        stroke(minute,0,95,6*weight,ink)
        stroke(seconds,-22,125,2.5,accent)
        ctx.fill(Path(ellipseIn:CGRect(x:143,y:143,width:14,height:14)),with:.color(Look.rgb(accent)))
    }
}



struct ClockAppearanceSettings: View {
    @EnvironmentObject var store:Store
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    private let faces = ClockLayout.allCases
    private var selection:ClockLayout { store.data.currentFace }
    private var index:Int { faces.firstIndex(of:selection) ?? 0 }

    private func select(_ face:ClockLayout) {
        guard face != selection else { return }
        store.chooseFace(face)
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
            Text(selection.title).font(.subheadline.weight(.medium))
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
    private var gallery:some View {
        HStack(spacing:5) {
            ForEach(faces,id:\.self) { face in
                let selected = selection == face
                Button { select(face) } label: {
                    ClockFaceView(date:Date(),compact:true,previewLayout:face,thumbnail:true)
                        .padding(3).frame(maxWidth:.infinity,minHeight:44)
                        .background(selected ? dialAccent.opacity(0.12):milk,in:RoundedRectangle(cornerRadius:12))
                        .overlay(RoundedRectangle(cornerRadius:12).stroke(selected ? sea:.clear,lineWidth:2))
                        .contentShape(Rectangle())
                }.accessibilityLabel(face.title).accessibilityAddTraits(selected ? .isSelected:[])
            }
        }
    }
    private var dateButtons:some View {
        HStack(spacing:6) {
            ForEach(FaceField.allCases,id:\.self) { field in
                let face = selection
                let enabled = store.data.calendarFields(face).contains(field.rawValue)
                Button {
                    var all = store.data.faceCalendar ?? [:]
                    var fields = store.data.calendarFields(face)
                    if enabled { fields.remove(field.rawValue) } else { fields.insert(field.rawValue) }
                    all[face.rawValue] = fields
                    store.data.faceCalendar = all
                    store.persist()
                } label: {
                    VStack(spacing:2) {
                        Text(field.value(Date())).font(.headline)
                        Text(field.rawValue).font(.caption)
                    }.frame(maxWidth:.infinity,minHeight:54)
                        .foregroundStyle(enabled ? Color.white:ink)
                        .background(enabled ? Look.rgb(0x006B69):milk,in:RoundedRectangle(cornerRadius:12))
                }.accessibilityLabel(field.rawValue).accessibilityValue(enabled ? "On":"Off")
            }
        }
    }


    private var themePicker:some View {
        Picker("Color theme",selection:Binding(get:{ store.data.appearance },set:{ choice in
            store.data.theme = choice.rawValue
            store.persist()
        })) {
            ForEach(AppTheme.allCases,id:\.self) { theme in
                Text(theme.rawValue).tag(theme)
            }
        }.pickerStyle(.segmented)
    }
    var body: some View {
        VStack(spacing:12) {
            HStack {
                Text("Clock appearance").font(.headline)
                Spacer()
                Text("\(index+1) / \(faces.count)").font(.subheadline).foregroundStyle(dim)
            }
            carousel
            gallery
            dateButtons
            themePicker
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


private struct StarButton:View {
    @EnvironmentObject var store:Store
    let face:ClockLayout
    var body:some View {
        let liked = store.data.starredFaces?.contains(face.rawValue) == true
        Button { store.favoriteFace(face) } label: {
            Image(systemName:liked ? "star.fill":"star").foregroundStyle(sea)
                .frame(width:44,height:44).contentShape(Rectangle())
        }.accessibilityLabel((liked ? "Unfavorite ":"Favorite ")+face.title)
    }
}

struct AdvancedClockSettings:View {
    @EnvironmentObject var store:Store
    @ObservedObject private var environment = ClockEnvironment.shared
    private var cities:[String] {
        Array(Set(store.data.cities+["Asia/Tokyo","Europe/London","America/New_York","UTC",store.data.extraCity ?? "UTC"])).sorted()
    }
    private func flag(_ name:String) -> Binding<Bool> {
        Binding(get:{ store.data.details.contains(name) },set:{ value in
            var options = store.data.details
            if value { options.insert(name) } else { options.remove(name) }
            store.data.clockDetails = options
            store.persist()
            if name == "Weather" { environment.refresh(store.data) }
        })
    }
    var body:some View {
        DisclosureGroup("Advanced") {
            FinishOptions()
            Toggle("Automatic switching",isOn:Binding(get:{store.data.automaticFaces == true},set:{
                store.data.automaticFaces = $0
                store.persist()
            }))
            if store.data.automaticFaces == true {
                ForEach(0..<3,id:\.self) { i in
                    Picker(Ledger.periods[i],selection:Binding(get:{store.data.planned(i)},set:{store.chooseFace($0,slot:i)})) {
                        ForEach(ClockLayout.allCases,id:\.self) { Text($0.title).tag($0) }
                    }
                }
            }
            ForEach(["Battery","Next alarm","Timer progress","Second time zone"],id:\.self) { name in
                Toggle(name,isOn:flag(name))
            }
            if store.data.details.contains("Second time zone") {
                Picker("City",selection:Binding(get:{store.data.extraCity ?? store.data.cities.first ?? "Asia/Tokyo"},set:{
                    store.data.extraCity = $0
                    store.persist()
                })) {
                    ForEach(cities,id:\.self) { Text(cityName($0)).tag($0) }
                }
            }
            Toggle("Local sunrise and elevation",isOn:Binding(get:{store.data.localSky == true},set:{
                store.data.localSky = $0
                if !$0 { flag("Weather").wrappedValue = false }
                store.persist()
                environment.refresh(store.data)
            }))
            if store.data.localSky == true {
                if !environment.status.isEmpty { Text(environment.status).font(.caption) }
                Toggle(isOn:flag("Weather")) {
                    VStack(alignment:.leading) {
                        Text("Weather")
                        Text("Sends approximate coordinates to MET Norway for temperature. The service logs requests and IP addresses.").font(.caption).foregroundStyle(dim)
                    }
                }
                Text("Rounded forecast from [MET Norway](https://api.met.no/) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)").font(.caption)
            }
        }.tint(sea)
    }
}

private struct ClockReadouts:View {
    @EnvironmentObject var store:Store
    @ObservedObject private var environment = ClockEnvironment.shared
    let date:Date
    let real:Date
    init(date:Date,real:Date) {
        self.date = date
        self.real = real
    }
    private var values:[String] {
        let data = store.data, options = data.details
        var result:[String] = []
        if options.contains("Battery") {
            let level = UIDevice.current.batteryLevel
            result.append(level < 0 ? "Battery —":"Battery \(Int((100*level).rounded()))%")
        }
        if options.contains("Weather") { result.append(environment.temperature ?? "Weather —") }
        if options.contains("Next alarm") {
            let next = data.allAlarms.compactMap { $0.next(real) }.min()
            result.append(next.map { "Alarm "+clockText($0,.current,data.use24) } ?? "No alarm")
        }
        if options.contains("Timer progress") {
            let active = data.sessions.filter { !$0.stopwatch && $0.active && !$0.waiting(real) && !$0.done(real) && $0.total > 0 }
            let closest = active.min { $0.total-$0.elapsed(real) < $1.total-$1.elapsed(real) }
            if let timer = closest {
                let e = timer.elapsed(real)
                result.append(display(timer.total-e)+" · \(Int(100*e/timer.total))%")
            } else { result.append("No timer") }
        }
        if options.contains("Second time zone") {
            let id = data.extraCity ?? data.cities.first ?? "Asia/Tokyo"
            if let zone = TimeZone(identifier:id) { result.append(cityName(id)+" "+clockText(date,zone,data.use24)) }
        }
        return result
    }
    var body:some View {
        VStack(spacing:5) {
            if store.data.localSky == true {
                let sky = SkyReading(environment.fix,nil,date,store.data.use24)
                if let light = sky.light { Text(light).font(.caption) }
                if let elevation = sky.elevation { Text(elevation).font(.caption) }
            }
            let items = values
            if !items.isEmpty {
                LazyVGrid(columns:[GridItem(.adaptive(minimum:128))],spacing:5) {
                    ForEach(items,id:\.self) { value in
                        Text(value).font(.caption.bold()).monospacedDigit().padding(7).background(.gray.opacity(0.12),in:Capsule())
                    }
                }
            }
        }.task(id:store.data.details.contains("Battery")) {
            UIDevice.current.isBatteryMonitoringEnabled = store.data.details.contains("Battery")
        }
        .task(id:Int(real.timeIntervalSince1970/60)) { environment.refresh(store.data) }
    }
}

struct ClockStage:View {
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) private var dismiss
    @State private var controls = true
    @State private var reset = UUID()
    @AppStorage("clockBedsideBrightness") private var brightness = 0.45
    @State var bedside:Bool
    @State private var ambient = false
    init(bedside:Bool) {
        _bedside = State(initialValue:bedside)
    }
    var body:some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()
                TimelineView(.periodic(from:.now,by:1)) { tick in
                    if bedside || ambient {
                        Text(clockText(tick.date,.current,store.data.use24))
                            .font(.system(size:min(geo.size.width*0.31,geo.size.height*0.64),weight:.medium,design:.rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.28)
                            .foregroundStyle(bedside ? Look.rgb(0xFF9979):.white).opacity(bedside ? brightness:1).padding()
                    } else {
                        let wide = geo.size.width > geo.size.height
                        let layout = wide ? AnyLayout(HStackLayout()):AnyLayout(VStackLayout())
                        layout {
                            ClockFaceView(date:tick.date,expanded:true)
                                .frame(maxWidth:min(geo.size.width*0.94,geo.size.height*0.8))
                            ClockReadouts(date:tick.date,real:tick.date).foregroundStyle(.white)
                        }.padding(12)
                    }
                }.frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())
                 .onTapGesture { controls.toggle(); reset = UUID() }
                 .accessibilityAction(named:"Show controls") { controls = true; reset = UUID() }
                if controls {
                    VStack {
                        Spacer()
                        HStack {
                            Button { ambient = false; bedside.toggle(); reset = UUID() } label: {
                                Image(systemName:bedside ? "clock":"moon.fill").frame(width:44,height:44)
                            }.accessibilityLabel(bedside ? "Clock":"Bedside")
                            if !bedside {
                                Button { ambient.toggle(); reset = UUID() } label: {
                                    Image(systemName:ambient ? "clock":"textformat.123").frame(width:44,height:44)
                                }.accessibilityLabel(ambient ? "Show face":"Time only")
                            }
                            if bedside {
                                Slider(value:$brightness,in:0.1...1).frame(maxWidth:230)
                                    .accessibilityLabel("Bedside brightness").onChange(of:brightness) { _,_ in reset = UUID() }
                            }
                            Button { dismiss() } label: { Image(systemName:"xmark").frame(width:44,height:44) }.accessibilityLabel("Close")
                        }.foregroundStyle(.white).padding(5).background(.ultraThinMaterial,in:Capsule())
                            .environment(\.colorScheme,.dark).padding(.bottom,8)
                    }
                }
            }
        }.statusBarHidden()
        .task(id:reset) {
            try? await Task.sleep(for:.seconds(4))
            if !Task.isCancelled && !UIAccessibility.isVoiceOverRunning { controls = false }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = store.data.stayAwake }
    }
}



struct Clocks: View {
    @EnvironmentObject var store:Store
    @State var offset = 0.0
    @State private var comparing = false
    var body:some View {
        TimelineView(.periodic(from:.now,by:1)) { tick in
            let now = tick.date.addingTimeInterval(offset*3600)
            VStack(spacing:13) {
                ClockFaceView(date:now).contentShape(Rectangle())
                    .simultaneousGesture(DragGesture(minimumDistance:24).onEnded { gesture in
                        let delta = gesture.translation
                        if abs(delta.width) > max(36,abs(delta.height)*1.35) { store.stepFace(delta.width < 0 ? 1:-1) }
                    })
                ClockReadouts(date:now,real:tick.date).foregroundStyle(dim)
                HStack(spacing:8) {
                    Button { store.stepFace(-1) } label: { Image(systemName:"chevron.left").frame(width:44,height:44) }.accessibilityLabel("Previous face")
                    StarButton(face:store.data.currentFace)
                    Expand(id:nil)
                    Button { store.expanded = DisplayTarget(session:nil,bedside:true) } label: {
                        Image(systemName:"moon.fill").frame(width:44,height:44)
                    }.accessibilityLabel("Bedside")
                    Button { store.stepFace(1) } label: { Image(systemName:"chevron.right").frame(width:44,height:44) }.accessibilityLabel("Next face")
                }.foregroundStyle(sea)
                VStack(spacing:0) {
                    Button { comparing.toggle() } label: {
                        HStack {
                            Text(offset == 0 ? "Compare time zones":String(format:"%+.1f hours",offset))
                            Spacer()
                            Image(systemName:comparing ? "chevron.up":"chevron.down").font(.caption)
                        }.font(.subheadline.weight(.medium)).foregroundStyle(sea)
                            .frame(minHeight:44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityValue(comparing ? "Expanded":"Collapsed")
                    if comparing {
                        HStack {
                            Slider(value:$offset,in:-12...12,step:0.5).tint(dialAccent).accessibilityLabel("Time offset")
                            Button("Now") { offset = 0 }.foregroundStyle(sea).frame(minWidth:44,minHeight:44)
                        }
                    }
                }.padding(.horizontal,14).background(paper,in:RoundedRectangle(cornerRadius:14))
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
                    DisclosureGroup("Statistics") {
                        LabeledContent("Highest count",value:String(counter.highWater ?? counter.value))
                        if counter.goal > 0 {
                            let left = max(0,counter.goal-counter.value)
                            LabeledContent("Taps to goal",value:String((left+counter.step-1)/max(1,counter.step)))
                        }
                        Button("Edit step and goal") { sheet = .counter(counter) }.foregroundStyle(sea)
                    }.font(.subheadline).tint(sea)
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

@MainActor private final class ClockPhoto:ObservableObject {
    static let shared = ClockPhoto()
    private let file = URL.applicationSupportDirectory.appending(path:"clock-background.jpg")
    @Published var image:UIImage?
    @Published var error:String?
    init() { image = UIImage(contentsOfFile:file.path) }
    func choose(_ item:PhotosPickerItem) async {
        do {
            guard let bytes = try await item.loadTransferable(type:Data.self),
                  let raw = UIImage(data:bytes),
                  let thumb = await raw.byPreparingThumbnail(ofSize:CGSize(width:1280,height:1280)),
                  let data = thumb.jpegData(compressionQuality:0.85) else { throw CocoaError(.fileReadCorruptFile) }
            try Task.checkCancellation()
            try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
            try data.write(to:file,options:[.atomic,.completeFileProtection])
            image = thumb
            error = nil
        } catch { if !Task.isCancelled { self.error = "Choose another photo." } }
    }
    func clear() {
        do {
            if FileManager.default.fileExists(atPath:file.path) { try FileManager.default.removeItem(at:file) }
            image = nil
            error = nil
        } catch { self.error = "Could not remove photo." }
    }
}

private struct FinishOptions:View {
    @EnvironmentObject var store:Store
    @ObservedObject private var photo = ClockPhoto.shared
    @State private var item:PhotosPickerItem?
    private func choice(_ title:String,_ key:WritableKeyPath<Ledger,String?>,_ options:[String]) -> some View {
        Picker(title,selection:Binding(get:{ store.data[keyPath:key] ?? options[0] },set:{
            store.data[keyPath:key] = $0
            store.persist()
        })) { ForEach(options,id:\.self) { Text($0).tag($0) } }
    }
    var body:some View {
        choice("Finish",\.clockFinish,["Plain","Titanium","Ceramic","Frosted glass","Matte black"])
        Toggle("Smooth seconds",isOn:Binding(get:{store.data.sweep == true},set:{store.data.sweep = $0; store.persist()}))
        if store.data.currentFace.analog {
            choice("Hands",\.handStyle,["Classic","Slim","Bold"])
        }
        PhotosPicker(selection:$item,matching:.images) {
            Label(photo.image == nil ? "Photo background":"Change background",systemImage:"photo")
        }.task(id:item) {
            if let item {
                await photo.choose(item)
                if !Task.isCancelled {
                    store.data.photoClock = photo.image != nil
                    store.persist()
                }
            }
        }
        if photo.image != nil {
            Button("Remove photo") {
                item = nil
                photo.clear()
                store.data.photoClock = photo.image != nil
                store.persist()
            }
        }
        if let error = photo.error { Text(error).font(.caption) }
    }
}

private struct FaceSurface:ViewModifier {
    @EnvironmentObject var store:Store
    @Environment(\.colorScheme) private var scheme
    @ObservedObject private var photo = ClockPhoto.shared
    let small:Bool
    let full:Bool
    func body(content:Content) -> some View {
        let prefs = store.data
        let finish = prefs.clockFinish ?? "Plain"
        let dark = scheme == .dark
        let custom = prefs.photoClock == true || finish != "Plain" || full
        let shape = RoundedRectangle(cornerRadius:small ? 16:32,style:.continuous)
        let base = dark ? Color(white:0.10):Color(white:0.98)
        let rim:[Color] = finish == "Titanium" ? [.gray,.white,.gray,.black,.gray,.white,.gray] :
            finish == "Ceramic" ? [.white,Color(white:0.74),.white] :
            finish == "Matte black" ? [.black,Color(white:0.17),.black] :
            finish == "Frosted glass" ? [.white.opacity(0.7),.gray.opacity(0.25),.white.opacity(0.5)] : [.clear,.clear]
        content
            .padding(custom ? (small ? 5:14):0)
            .background {
                if custom {
                    shape.fill(base)
                    if prefs.photoClock == true, let image = photo.image {
                        GeometryReader { geo in
                            Image(uiImage:image).resizable().scaledToFill()
                                .frame(width:geo.size.width,height:geo.size.height)
                                .blur(radius:finish == "Frosted glass" ? 8:0)
                                .overlay(base.opacity(0.36))
                        }.clipShape(shape)
                    }
                    if finish == "Frosted glass" { shape.fill(.ultraThinMaterial) }
                }
            }
            .overlay(shape.strokeBorder(LinearGradient(colors:rim,startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:small ? 2:5).allowsHitTesting(false))
    }
}


