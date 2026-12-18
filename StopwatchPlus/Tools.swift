import SwiftUI
import UIKit
import PhotosUI

private enum CityLabels {
    // IANA zone.tab regions plus legacy spellings used by Foundation.
    static let regions:[String:String] = {
        let groups:[String:String] = [
            "AD":"Europe/Andorra",
            "AE":"Asia/Dubai",
            "AF":"Asia/Kabul",
            "AG":"America/Antigua",
            "AI":"America/Anguilla",
            "AL":"Europe/Tirane",
            "AM":"Asia/Yerevan",
            "AO":"Africa/Luanda",
            "AQ":"Antarctica/McMurdo Antarctica/Casey Antarctica/Davis Antarctica/DumontDUrville Antarctica/Mawson Antarctica/Palmer Antarctica/Rothera Antarctica/Syowa Antarctica/Troll Antarctica/Vostok Antarctica/South_Pole",
            "AR":"America/Argentina/Buenos_Aires America/Argentina/Cordoba America/Argentina/Salta America/Argentina/Jujuy America/Argentina/Tucuman America/Argentina/Catamarca America/Argentina/La_Rioja America/Argentina/San_Juan America/Argentina/Mendoza America/Argentina/San_Luis America/Argentina/Rio_Gallegos America/Argentina/Ushuaia America/Buenos_Aires America/Catamarca America/Cordoba America/Jujuy America/Mendoza America/Argentina/ComodRivadavia America/Rosario",
            "AS":"Pacific/Pago_Pago Pacific/Samoa",
            "AT":"Europe/Vienna",
            "AU":"Australia/Lord_Howe Antarctica/Macquarie Australia/Hobart Australia/Melbourne Australia/Sydney Australia/Broken_Hill Australia/Brisbane Australia/Lindeman Australia/Adelaide Australia/Darwin Australia/Perth Australia/Eucla Australia/ACT Australia/LHI Australia/NSW Australia/North Australia/Queensland Australia/South Australia/Tasmania Australia/Victoria Australia/West Australia/Yancowinna Australia/Canberra Australia/Currie",
            "AW":"America/Aruba",
            "AX":"Europe/Mariehamn",
            "AZ":"Asia/Baku",
            "BA":"Europe/Sarajevo",
            "BB":"America/Barbados",
            "BD":"Asia/Dhaka Asia/Dacca",
            "BE":"Europe/Brussels",
            "BF":"Africa/Ouagadougou",
            "BG":"Europe/Sofia",
            "BH":"Asia/Bahrain",
            "BI":"Africa/Bujumbura",
            "BJ":"Africa/Porto-Novo",
            "BL":"America/St_Barthelemy",
            "BM":"Atlantic/Bermuda",
            "BN":"Asia/Brunei",
            "BO":"America/La_Paz",
            "BQ":"America/Kralendijk",
            "BR":"America/Noronha America/Belem America/Fortaleza America/Recife America/Araguaina America/Maceio America/Bahia America/Sao_Paulo America/Campo_Grande America/Cuiaba America/Santarem America/Porto_Velho America/Boa_Vista America/Manaus America/Eirunepe America/Rio_Branco America/Porto_Acre",
            "BS":"America/Nassau",
            "BT":"Asia/Thimphu Asia/Thimbu",
            "BW":"Africa/Gaborone",
            "BY":"Europe/Minsk",
            "BZ":"America/Belize",
            "CA":"America/St_Johns America/Halifax America/Glace_Bay America/Moncton America/Goose_Bay America/Blanc-Sablon America/Toronto America/Iqaluit America/Atikokan America/Winnipeg America/Resolute America/Rankin_Inlet America/Regina America/Swift_Current America/Edmonton America/Cambridge_Bay America/Inuvik America/Vancouver America/Creston America/Dawson_Creek America/Fort_Nelson America/Whitehorse America/Dawson America/Coral_Harbour America/Montreal America/Nipigon America/Pangnirtung America/Rainy_River America/Thunder_Bay America/Yellowknife",
            "CC":"Indian/Cocos",
            "CD":"Africa/Kinshasa Africa/Lubumbashi",
            "CF":"Africa/Bangui",
            "CG":"Africa/Brazzaville",
            "CH":"Europe/Zurich",
            "CI":"Africa/Abidjan",
            "CK":"Pacific/Rarotonga",
            "CL":"America/Santiago America/Coyhaique America/Punta_Arenas Pacific/Easter",
            "CM":"Africa/Douala",
            "CN":"Asia/Shanghai Asia/Urumqi Asia/Chongqing Asia/Harbin Asia/Kashgar Asia/Chungking",
            "CO":"America/Bogota",
            "CR":"America/Costa_Rica",
            "CU":"America/Havana",
            "CV":"Atlantic/Cape_Verde",
            "CW":"America/Curacao",
            "CX":"Indian/Christmas",
            "CY":"Asia/Nicosia Asia/Famagusta Europe/Nicosia",
            "CZ":"Europe/Prague",
            "DE":"Europe/Berlin Europe/Busingen",
            "DJ":"Africa/Djibouti",
            "DK":"Europe/Copenhagen",
            "DM":"America/Dominica",
            "DO":"America/Santo_Domingo",
            "DZ":"Africa/Algiers",
            "EC":"America/Guayaquil Pacific/Galapagos",
            "EE":"Europe/Tallinn",
            "EG":"Africa/Cairo",
            "EH":"Africa/El_Aaiun",
            "ER":"Africa/Asmara Africa/Asmera",
            "ES":"Europe/Madrid Africa/Ceuta Atlantic/Canary",
            "ET":"Africa/Addis_Ababa",
            "FI":"Europe/Helsinki",
            "FJ":"Pacific/Fiji",
            "FK":"Atlantic/Stanley",
            "FM":"Pacific/Chuuk Pacific/Pohnpei Pacific/Kosrae Pacific/Yap Pacific/Ponape Pacific/Truk",
            "FO":"Atlantic/Faroe Atlantic/Faeroe",
            "FR":"Europe/Paris",
            "GA":"Africa/Libreville",
            "GB":"Europe/London Europe/Belfast",
            "GD":"America/Grenada",
            "GE":"Asia/Tbilisi",
            "GF":"America/Cayenne",
            "GG":"Europe/Guernsey",
            "GH":"Africa/Accra",
            "GI":"Europe/Gibraltar",
            "GL":"America/Nuuk America/Danmarkshavn America/Scoresbysund America/Thule America/Godthab",
            "GM":"Africa/Banjul",
            "GN":"Africa/Conakry",
            "GP":"America/Guadeloupe",
            "GQ":"Africa/Malabo",
            "GR":"Europe/Athens",
            "GS":"Atlantic/South_Georgia",
            "GT":"America/Guatemala",
            "GU":"Pacific/Guam",
            "GW":"Africa/Bissau",
            "GY":"America/Guyana",
            "HK":"Asia/Hong_Kong",
            "HN":"America/Tegucigalpa",
            "HR":"Europe/Zagreb",
            "HT":"America/Port-au-Prince",
            "HU":"Europe/Budapest",
            "ID":"Asia/Jakarta Asia/Pontianak Asia/Makassar Asia/Jayapura Asia/Ujung_Pandang",
            "IE":"Europe/Dublin",
            "IL":"Asia/Jerusalem Asia/Tel_Aviv",
            "IM":"Europe/Isle_of_Man",
            "IN":"Asia/Kolkata Asia/Calcutta",
            "IO":"Indian/Chagos",
            "IQ":"Asia/Baghdad",
            "IR":"Asia/Tehran",
            "IS":"Atlantic/Reykjavik",
            "IT":"Europe/Rome",
            "JE":"Europe/Jersey",
            "JM":"America/Jamaica",
            "JO":"Asia/Amman",
            "JP":"Asia/Tokyo",
            "KE":"Africa/Nairobi",
            "KG":"Asia/Bishkek",
            "KH":"Asia/Phnom_Penh",
            "KI":"Pacific/Tarawa Pacific/Kanton Pacific/Kiritimati Pacific/Enderbury",
            "KM":"Indian/Comoro",
            "KN":"America/St_Kitts",
            "KP":"Asia/Pyongyang",
            "KR":"Asia/Seoul",
            "KW":"Asia/Kuwait",
            "KY":"America/Cayman",
            "KZ":"Asia/Almaty Asia/Qyzylorda Asia/Qostanay Asia/Aqtobe Asia/Aqtau Asia/Atyrau Asia/Oral",
            "LA":"Asia/Vientiane",
            "LB":"Asia/Beirut",
            "LC":"America/St_Lucia",
            "LI":"Europe/Vaduz",
            "LK":"Asia/Colombo",
            "LR":"Africa/Monrovia",
            "LS":"Africa/Maseru",
            "LT":"Europe/Vilnius",
            "LU":"Europe/Luxembourg",
            "LV":"Europe/Riga",
            "LY":"Africa/Tripoli",
            "MA":"Africa/Casablanca",
            "MC":"Europe/Monaco",
            "MD":"Europe/Chisinau Europe/Tiraspol",
            "ME":"Europe/Podgorica",
            "MF":"America/Marigot",
            "MG":"Indian/Antananarivo",
            "MH":"Pacific/Majuro Pacific/Kwajalein",
            "MK":"Europe/Skopje",
            "ML":"Africa/Bamako Africa/Timbuktu",
            "MM":"Asia/Yangon Asia/Rangoon",
            "MN":"Asia/Ulaanbaatar Asia/Hovd Asia/Choibalsan Asia/Ulan_Bator",
            "MO":"Asia/Macau Asia/Macao",
            "MP":"Pacific/Saipan",
            "MQ":"America/Martinique",
            "MR":"Africa/Nouakchott",
            "MS":"America/Montserrat",
            "MT":"Europe/Malta",
            "MU":"Indian/Mauritius",
            "MV":"Indian/Maldives",
            "MW":"Africa/Blantyre",
            "MX":"America/Mexico_City America/Cancun America/Merida America/Monterrey America/Matamoros America/Chihuahua America/Ciudad_Juarez America/Ojinaga America/Mazatlan America/Bahia_Banderas America/Hermosillo America/Tijuana America/Ensenada America/Santa_Isabel",
            "MY":"Asia/Kuala_Lumpur Asia/Kuching",
            "MZ":"Africa/Maputo",
            "NA":"Africa/Windhoek",
            "NC":"Pacific/Noumea",
            "NE":"Africa/Niamey",
            "NF":"Pacific/Norfolk",
            "NG":"Africa/Lagos",
            "NI":"America/Managua",
            "NL":"Europe/Amsterdam",
            "NO":"Europe/Oslo",
            "NP":"Asia/Kathmandu Asia/Katmandu",
            "NR":"Pacific/Nauru",
            "NU":"Pacific/Niue",
            "NZ":"Pacific/Auckland Pacific/Chatham",
            "OM":"Asia/Muscat",
            "PA":"America/Panama",
            "PE":"America/Lima",
            "PF":"Pacific/Tahiti Pacific/Marquesas Pacific/Gambier",
            "PG":"Pacific/Port_Moresby Pacific/Bougainville",
            "PH":"Asia/Manila",
            "PK":"Asia/Karachi",
            "PL":"Europe/Warsaw",
            "PM":"America/Miquelon",
            "PN":"Pacific/Pitcairn",
            "PR":"America/Puerto_Rico",
            "PS":"Asia/Gaza Asia/Hebron",
            "PT":"Europe/Lisbon Atlantic/Madeira Atlantic/Azores",
            "PW":"Pacific/Palau",
            "PY":"America/Asuncion",
            "QA":"Asia/Qatar",
            "RE":"Indian/Reunion",
            "RO":"Europe/Bucharest",
            "RS":"Europe/Belgrade",
            "RU":"Europe/Kaliningrad Europe/Moscow Europe/Kirov Europe/Volgograd Europe/Astrakhan Europe/Saratov Europe/Ulyanovsk Europe/Samara Asia/Yekaterinburg Asia/Omsk Asia/Novosibirsk Asia/Barnaul Asia/Tomsk Asia/Novokuznetsk Asia/Krasnoyarsk Asia/Irkutsk Asia/Chita Asia/Yakutsk Asia/Khandyga Asia/Vladivostok Asia/Ust-Nera Asia/Magadan Asia/Sakhalin Asia/Srednekolymsk Asia/Kamchatka Asia/Anadyr",
            "UA":"Europe/Simferopol Europe/Kyiv Europe/Uzhgorod Europe/Zaporozhye Europe/Kiev",
            "RW":"Africa/Kigali",
            "SA":"Asia/Riyadh",
            "SB":"Pacific/Guadalcanal",
            "SC":"Indian/Mahe",
            "SD":"Africa/Khartoum",
            "SE":"Europe/Stockholm",
            "SG":"Asia/Singapore",
            "SH":"Atlantic/St_Helena",
            "SI":"Europe/Ljubljana",
            "SJ":"Arctic/Longyearbyen Atlantic/Jan_Mayen",
            "SK":"Europe/Bratislava",
            "SL":"Africa/Freetown",
            "SM":"Europe/San_Marino",
            "SN":"Africa/Dakar",
            "SO":"Africa/Mogadishu",
            "SR":"America/Paramaribo",
            "SS":"Africa/Juba",
            "ST":"Africa/Sao_Tome",
            "SV":"America/El_Salvador",
            "SX":"America/Lower_Princes",
            "SY":"Asia/Damascus",
            "SZ":"Africa/Mbabane",
            "TC":"America/Grand_Turk",
            "TD":"Africa/Ndjamena",
            "TF":"Indian/Kerguelen",
            "TG":"Africa/Lome",
            "TH":"Asia/Bangkok",
            "TJ":"Asia/Dushanbe",
            "TK":"Pacific/Fakaofo",
            "TL":"Asia/Dili",
            "TM":"Asia/Ashgabat Asia/Ashkhabad",
            "TN":"Africa/Tunis",
            "TO":"Pacific/Tongatapu",
            "TR":"Europe/Istanbul Asia/Istanbul",
            "TT":"America/Port_of_Spain",
            "TV":"Pacific/Funafuti",
            "TW":"Asia/Taipei",
            "TZ":"Africa/Dar_es_Salaam",
            "UG":"Africa/Kampala",
            "UM":"Pacific/Midway Pacific/Wake Pacific/Johnston",
            "US-NY":"America/New_York",
            "US-MI":"America/Detroit America/Menominee",
            "US-KY":"America/Kentucky/Louisville America/Kentucky/Monticello America/Louisville",
            "US-IN":"America/Indiana/Indianapolis America/Indiana/Vincennes America/Indiana/Winamac America/Indiana/Marengo America/Indiana/Petersburg America/Indiana/Vevay America/Indiana/Tell_City America/Indiana/Knox America/Indianapolis America/Knox_IN America/Fort_Wayne",
            "US-IL":"America/Chicago",
            "US-ND":"America/North_Dakota/Center America/North_Dakota/New_Salem America/North_Dakota/Beulah",
            "US-CO":"America/Denver",
            "US-ID":"America/Boise",
            "US-AZ":"America/Phoenix",
            "US-CA":"America/Los_Angeles",
            "US-AK":"America/Anchorage America/Juneau America/Sitka America/Metlakatla America/Yakutat America/Nome America/Adak America/Atka",
            "US-HI":"Pacific/Honolulu",
            "UY":"America/Montevideo",
            "UZ":"Asia/Samarkand Asia/Tashkent",
            "VA":"Europe/Vatican",
            "VC":"America/St_Vincent",
            "VE":"America/Caracas",
            "VG":"America/Tortola",
            "VI":"America/St_Thomas America/Virgin",
            "VN":"Asia/Ho_Chi_Minh Asia/Saigon",
            "VU":"Pacific/Efate",
            "WF":"Pacific/Wallis",
            "WS":"Pacific/Apia",
            "YE":"Asia/Aden",
            "YT":"Indian/Mayotte",
            "ZA":"Africa/Johannesburg",
            "ZM":"Africa/Lusaka",
            "ZW":"Africa/Harare",
            "US-NM":"America/Shiprock",
        ]
        var result:[String:String] = [:]
        for (code,ids) in groups {
            let region = code.hasPrefix("US-") ? String(code.suffix(2)) :
                (Locale.current.localizedString(forRegionCode:code) ?? code)
            for id in ids.split(separator:" ") { result[String(id)] = region }
        }
        return result
    }()
    static let names:[String:String] = [
        "Europe/Kiev":"Kyiv",
        "Asia/Calcutta":"Kolkata",
        "Asia/Katmandu":"Kathmandu",
        "America/Godthab":"Nuuk",
        "Asia/Saigon":"Ho Chi Minh City",
        "Asia/Rangoon":"Yangon",
        "Africa/Asmera":"Asmara",
        "America/Knox_IN":"Knox",
        "America/Argentina/ComodRivadavia":"Comodoro Rivadavia",
        "America/St_Johns":"St. John’s",
        "America/Port_of_Spain":"Port of Spain",
        "Asia/Dacca":"Dhaka",
        "Pacific/Ponape":"Pohnpei",
        "Pacific/Truk":"Chuuk",
        "Atlantic/Faeroe":"Faroe Islands",
        "Pacific/Enderbury":"Kanton",
        "America/Argentina/Buenos_Aires":"Buenos Aires",
        "America/Sao_Paulo":"São Paulo",
    ]
}
func cityName(_ id:String) -> String {
    let city = CityLabels.names[id] ?? String(id.split(separator:"/").last ?? "").replacingOccurrences(of:"_",with:" ")
    guard let region = CityLabels.regions[id], region != city else { return city }
    return city+", "+region
}

func clockText(_ date:Date, _ zone:TimeZone, _ use24:Bool, seconds:Bool = false) -> String {
    var cal = Calendar(identifier:.gregorian)
    cal.timeZone = zone
    let h = cal.component(.hour,from:date)
    let m = cal.component(.minute,from:date)
    let s = cal.component(.second,from:date)
    return String(format:use24 ? "%02d:%02d":"%d:%02d",use24 ? h:(h+11)%12+1,m)
        + (seconds ? String(format:":%02d",s):"") + (use24 ? "":h >= 12 ? " PM":" AM")
}

func cityDay(_ date:Date, _ zone:TimeZone, relativeTo reference:Date? = nil, calendar:Calendar = .current) -> String {
    let formatter = DateFormatter()
    formatter.timeZone = zone
    var cityCalendar = calendar
    cityCalendar.timeZone = zone
    let local = calendar.dateComponents([.year,.month,.day],from:reference ?? date)
    let remote = cityCalendar.dateComponents([.year,.month,.day],from:date)
    if let a = calendar.date(from:local), let b = calendar.date(from:remote) {
        let difference = calendar.dateComponents([.day],from:a,to:b).day
        if difference == 1 || difference == -1 {
            formatter.dateFormat = "MMM d"
            return (difference == 1 ? "Tomorrow":"Yesterday")+" · "+formatter.string(from:date)
        }
    }
    formatter.dateFormat = "EEE, MMM d"
    return formatter.string(from:date)
}

enum ClockLayout: String, CaseIterable {

    case numbered = "Numbered dial", minimal = "Minimal digital"
    var title:String { self == .numbered ? "Face":"Digital" }
    var analog:Bool { self == .numbered }
}
enum ClockDate:CaseIterable,Hashable {
    case hidden, date, weekday
    var fields:Set<String> {
        switch self {
        case .hidden: return []
        case .date: return ["Month","Date"]
        case .weekday: return ["Day","Month","Date"]
        }
    }
    func text(_ date:Date) -> String {
        switch self {
        case .hidden: return ""
        case .date: return date.formatted(.dateTime.month(.abbreviated).day())
        case .weekday: return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
    }
}
extension Ledger {
    var currentFace:ClockLayout {
        switch clockStyle {
        case "Minimal digital","Digital with seconds","Stacked digital","Typography","Retro LCD","Expedition","Solar": return .minimal
        default: return .numbered
        }
    }
    var clockDate:ClockDate {
        let fields = faceCalendar?["Shared"] ?? faceCalendar?[clockStyle ?? currentFace.rawValue]
            ?? ((clockDetails ?? ["Date"]).contains("Date") ? ClockDate.weekday.fields : [])
        return fields.isEmpty ? .hidden : (fields.contains("Day") ? .weekday:.date)
    }
}
extension Store {
    func chooseFace(_ face:ClockLayout) {
        let fields = data.clockDate.fields
        var saved = data.faceCalendar ?? [:]
        saved["Shared"] = fields
        data.faceCalendar = saved
        data.clockStyle = face.rawValue
        persist()
    }
    func stepFace(_ step:Int) { chooseFace(data.currentFace == .numbered ? .minimal:.numbered) }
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
    private var calendarText:String { store.data.clockDate.text(date) }
    private func content(at instant:Date) -> some View {
        DesignerFace(layout:layout,date:instant,use24:store.data.use24,
                     calendarText:calendarText,smooth:smooth)
            .frame(maxWidth:expanded ? .infinity:(compact ? 197:326))
    }
    private var smooth:Bool {
        layout.analog && !thumbnail && !reducedMotion && store.data.sweep == true
    }
    var body: some View {
        painted.modifier(FaceSurface(small:thumbnail,full:expanded))
            .frame(maxWidth:.infinity).accessibilityElement(children:.ignore)
            .accessibilityLabel("Time").accessibilityValue(clockText(date,.current,store.data.use24,seconds:layout.analog)+" "+calendarText)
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
    @Environment(\.calicoColors) private var colors
    let layout:ClockLayout
    let date:Date
    let use24:Bool
    @Environment(\.colorScheme) private var scheme
    let calendarText:String
    let smooth:Bool

    private var drawingHeight:CGFloat {
        layout.analog ? 300 : (calendarText.isEmpty ? 130:164)
    }
    var body: some View {
        Canvas { context, size in
            let scale = min(size.width/300,size.height/drawingHeight)
            context.translateBy(x:(size.width-300*scale)/2,y:(size.height-drawingHeight*scale)/2)
            context.scaleBy(x:scale,y:scale)
            paint(context)
        }.aspectRatio(300/drawingHeight,contentMode:.fit).accessibilityHidden(true)
    }

    private var night:Bool { scheme == .dark }
    private var ink:Color { Look.rgb(night ? 0xF6F6F1 : 0x202423) }
    private var accent:Color { colors.accent }
    private var detail:Color { colors.text }
    private func gradient(_ values:[Int], _ x:CGFloat, _ y:CGFloat, _ endX:CGFloat, _ endY:CGFloat) -> GraphicsContext.Shading {
        .linearGradient(Gradient(colors:values.map { Look.rgb($0) }),
                        startPoint:CGPoint(x:x,y:y),endPoint:CGPoint(x:endX,y:endY))
    }
    private var rim:GraphicsContext.Shading {
        gradient(night ? [0x65717B,0x343D46,0x535E68] : [0xC3CED7,0xE4EAF0,0xB9C5CF],40,32,256,265)
    }
    private var surface:GraphicsContext.Shading {
        gradient(night ? [0x242C33,0x13181D] : [0xFFFFFF,0xF6F9FC],95,10,190,284)
    }
    private func box(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat) -> Path {
        Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:r)
    }
    private func disk(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat) -> Path {
        Path(ellipseIn:CGRect(x:x-r,y:y-r,width:2*r,height:2*r))
    }
    private func caption(_ ctx:GraphicsContext,_ str:String,_ x:CGFloat,_ y:CGFloat,
                         _ size:CGFloat,_ color:Color,_ width:CGFloat,_ weight:Font.Weight = .bold) {
        let text = ctx.resolve(Text(str).font(.system(size:size,weight:weight)).foregroundColor(color))
        let measured = text.measure(in:CGSize(width:900,height:100))
        var c = ctx
        c.translateBy(x:x,y:y)
        let fit = min(1,width/max(1,measured.width))
        c.scaleBy(x:fit,y:fit)
        c.draw(text,at:.zero,anchor:.center)
    }
    private func paint(_ ctx:GraphicsContext) {
        let d = Calendar.current.dateComponents([.hour,.minute,.second],from:date)
        let h = d.hour ?? 0, m = d.minute ?? 0, s = d.second ?? 0
        if layout == .minimal {
            drawDigital(ctx,h:h,m:m,s:s)
        } else {
            let scale:CGFloat = calendarText.isEmpty ? 1 : 0.874
            var dial = ctx
            dial.translateBy(x:150,y:150*scale)
            dial.scaleBy(x:scale,y:scale)
            let hour = CGFloat(h%12)*5 + CGFloat(m)/12 + CGFloat(s)/720
            let minute = CGFloat(m) + CGFloat(s)/60
            let fraction = smooth ? date.timeIntervalSince1970.truncatingRemainder(dividingBy:1) : 0
            drawDial(dial,hour:hour,minute:minute,seconds:CGFloat(s)+CGFloat(fraction))
        }
        if !calendarText.isEmpty {
            caption(ctx,calendarText,150,layout == .minimal ? 146:283,18,detail,244,.semibold)
        }
    }

    private func drawDial(_ ctx:GraphicsContext,hour:CGFloat,minute:CGFloat,seconds:CGFloat) {
        var base = ctx
        base.translateBy(x:-150,y:-150)
        base.fill(disk(150,150,149),with:rim)
        base.fill(disk(150,150,147),with:surface)
        let minor = Look.rgb(night ? 0xAAB6C0:0x87939E)
        for i in 0..<60 {
            let angle = Double(i) * .pi / 30
            var tick = ctx
            tick.rotate(by:.radians(angle))
            if i == 0 {
                for x:CGFloat in [-3.6,3.6] {
                    tick.fill(box(x-2,-138,4,12,2),with:.color(accent))
                }
            } else if i%5 == 0 {
                let w:CGFloat = i%15 == 0 ? 4.5:3.5
                tick.fill(box(-w/2,-138,w,i%15 == 0 ? 12:10,w/2),with:.color(ink))
            } else {
                tick.fill(box(-0.82,-138,1.64,5.4,0.82),with:.color(minor))
            }
            if i%5 == 0 {
                let x = CGFloat(sin(angle)*105), y = CGFloat(-cos(angle)*105)
                caption(ctx,String(i == 0 ? 12:i/5),x,y,i%15 == 0 ? 25:23,ink,40,.semibold)
            }
        }
        drawHand(ctx,hour,66,10.5)
        drawHand(ctx,minute,87,6.5)
        ctx.fill(disk(0,0,8),with:.color(ink))
        var needle = ctx
        needle.rotate(by:.degrees(Double(seconds)*6))
        needle.fill(box(-1,-132,2,159,1),with:.color(accent))
        needle.fill(disk(0,27,3.5),with:.color(accent))
        needle.fill(disk(0,0,5),with:.color(accent))
        needle.fill(disk(0,0,2.3),with:.color(ink))
    }
    private func drawHand(_ ctx:GraphicsContext,_ t:CGFloat,_ length:CGFloat,_ w:CGFloat) {
        var hand = ctx
        hand.rotate(by:.degrees(Double(t)*6))
        hand.fill(box(-w/2,-length,w,length+w/2,w/2),with:.color(ink))
    }

    private func drawDigital(_ ctx:GraphicsContext,h:Int,m:Int,s:Int) {
        let hour = use24 ? h : (h+11)%12+1
        let y:CGFloat = 47
        var time = ctx
        time.translateBy(x:use24 ? 150:129,y:y)
        if use24 { time.scaleBy(x:1.16,y:1.16) }
        let positions:[CGFloat] = [-103,-53,11,61]
        let stroke = StrokeStyle(lineWidth:10,lineCap:.butt,lineJoin:.round)
        for (i,n) in [hour/10,hour%10,m/10,m%10].enumerated() {
            var digit = time
            digit.translateBy(x:positions[i],y:-32)
            digit.stroke(Self.numerals[n],with:.color(ink),style:stroke)
        }
        time.fill(disk(0,-13,5.5),with:.color(accent))
        time.fill(disk(0,13,5.5),with:.color(accent))
        if !use24 { caption(ctx,h<12 ? "AM":"PM",258,y+22,22,detail,36) }
        let base:CGFloat = 111
        let empty = Look.rgb(night ? 0x606B6A:0xBAC2BF)
        for i in 0..<60 {
            let length:CGFloat = i == s ? 16 : (i%5 == 0 ? 11:6)
            let width:CGFloat = i == s ? 3 : (i%5 == 0 ? 2:1.55)
            let x = 27 + 246 * CGFloat(i) / 59
            let mark = box(x-width/2,base-length/2,width,length,width/2)
            ctx.fill(mark,with:.color(i == s ? detail:(i<s ? accent:empty)))
        }
    }

    // Fixed-width outlines keep the time steady as the digits change.
    private static let numerals:[Path] = [
        Path { p in // 0
            p.move(to:CGPoint(x:5,y:23))
            p.addCurve(to:CGPoint(x:21,y:5),control1:CGPoint(x:5,y:11),control2:CGPoint(x:11,y:5))
            p.addCurve(to:CGPoint(x:37,y:23),control1:CGPoint(x:31,y:5),control2:CGPoint(x:37,y:11))
            p.addLine(to:CGPoint(x:37,y:41))
            p.addCurve(to:CGPoint(x:21,y:59),control1:CGPoint(x:37,y:53),control2:CGPoint(x:31,y:59))
            p.addCurve(to:CGPoint(x:5,y:41),control1:CGPoint(x:11,y:59),control2:CGPoint(x:5,y:53))
            p.closeSubpath()
        },
        Path { p in // 1
            p.move(to:CGPoint(x:8,y:15))
            p.addLine(to:CGPoint(x:23,y:5))
            p.addLine(to:CGPoint(x:25,y:5))
            p.addLine(to:CGPoint(x:25,y:64))
        },
        Path { p in // 2
            p.move(to:CGPoint(x:5,y:21))
            p.addCurve(to:CGPoint(x:21,y:5),control1:CGPoint(x:5,y:11),control2:CGPoint(x:11,y:5))
            p.addCurve(to:CGPoint(x:37,y:19),control1:CGPoint(x:31,y:5),control2:CGPoint(x:37,y:10))
            p.addCurve(to:CGPoint(x:25,y:36),control1:CGPoint(x:37,y:26),control2:CGPoint(x:33,y:30))
            p.addLine(to:CGPoint(x:11,y:47))
            p.addCurve(to:CGPoint(x:5,y:59),control1:CGPoint(x:7,y:50),control2:CGPoint(x:5,y:54))
            p.addLine(to:CGPoint(x:41,y:59))
        },
        Path { p in // 3
            p.move(to:CGPoint(x:6,y:18))
            p.addCurve(to:CGPoint(x:22,y:5),control1:CGPoint(x:7,y:9),control2:CGPoint(x:13,y:5))
            p.addCurve(to:CGPoint(x:36,y:18),control1:CGPoint(x:31,y:5),control2:CGPoint(x:36,y:10))
            p.addCurve(to:CGPoint(x:21,y:31),control1:CGPoint(x:36,y:26),control2:CGPoint(x:30,y:31))
            p.addLine(to:CGPoint(x:16,y:31))
            p.move(to:CGPoint(x:21,y:31))
            p.addCurve(to:CGPoint(x:37,y:45),control1:CGPoint(x:32,y:31),control2:CGPoint(x:37,y:36))
            p.addCurve(to:CGPoint(x:21,y:59),control1:CGPoint(x:37,y:54),control2:CGPoint(x:31,y:59))
            p.addCurve(to:CGPoint(x:5,y:45),control1:CGPoint(x:12,y:59),control2:CGPoint(x:6,y:54))
        },
        Path { p in // 4
            p.move(to:CGPoint(x:30,y:64))
            p.addLine(to:CGPoint(x:30,y:5))
            p.addLine(to:CGPoint(x:27,y:5))
            p.addLine(to:CGPoint(x:5,y:40))
            p.addLine(to:CGPoint(x:5,y:44))
            p.addLine(to:CGPoint(x:42,y:44))
        },
        Path { p in // 5
            p.move(to:CGPoint(x:38,y:5))
            p.addLine(to:CGPoint(x:8,y:5))
            p.addLine(to:CGPoint(x:6,y:31))
            p.addCurve(to:CGPoint(x:22,y:24),control1:CGPoint(x:11,y:26),control2:CGPoint(x:16,y:24))
            p.addCurve(to:CGPoint(x:37,y:41),control1:CGPoint(x:32,y:24),control2:CGPoint(x:37,y:31))
            p.addCurve(to:CGPoint(x:21,y:59),control1:CGPoint(x:37,y:52),control2:CGPoint(x:31,y:59))
            p.addCurve(to:CGPoint(x:5,y:46),control1:CGPoint(x:12,y:59),control2:CGPoint(x:6,y:54))
        },
        Path { p in // 6
            p.move(to:CGPoint(x:36,y:17))
            p.addCurve(to:CGPoint(x:22,y:5),control1:CGPoint(x:35,y:10),control2:CGPoint(x:30,y:5))
            p.addCurve(to:CGPoint(x:5,y:27),control1:CGPoint(x:11,y:5),control2:CGPoint(x:5,y:12))
            p.addLine(to:CGPoint(x:5,y:41))
            p.addCurve(to:CGPoint(x:21,y:59),control1:CGPoint(x:5,y:52),control2:CGPoint(x:11,y:59))
            p.addCurve(to:CGPoint(x:37,y:42),control1:CGPoint(x:31,y:59),control2:CGPoint(x:37,y:52))
            p.addCurve(to:CGPoint(x:21,y:26),control1:CGPoint(x:37,y:32),control2:CGPoint(x:31,y:26))
            p.addCurve(to:CGPoint(x:5,y:42),control1:CGPoint(x:11,y:26),control2:CGPoint(x:5,y:33))
        },
        Path { p in // 7
            p.move(to:CGPoint(x:1,y:5))
            p.addLine(to:CGPoint(x:37,y:5))
            p.addLine(to:CGPoint(x:37,y:9))
            p.addLine(to:CGPoint(x:13,y:62))
        },
        Path { p in // 8
            p.move(to:CGPoint(x:21,y:31))
            p.addCurve(to:CGPoint(x:6,y:18),control1:CGPoint(x:11,y:31),control2:CGPoint(x:6,y:26))
            p.addCurve(to:CGPoint(x:21,y:5),control1:CGPoint(x:6,y:10),control2:CGPoint(x:12,y:5))
            p.addCurve(to:CGPoint(x:36,y:18),control1:CGPoint(x:30,y:5),control2:CGPoint(x:36,y:10))
            p.addCurve(to:CGPoint(x:21,y:31),control1:CGPoint(x:36,y:26),control2:CGPoint(x:31,y:31))
            p.addCurve(to:CGPoint(x:5,y:45),control1:CGPoint(x:10,y:31),control2:CGPoint(x:5,y:36))
            p.addCurve(to:CGPoint(x:21,y:59),control1:CGPoint(x:5,y:54),control2:CGPoint(x:11,y:59))
            p.addCurve(to:CGPoint(x:37,y:45),control1:CGPoint(x:31,y:59),control2:CGPoint(x:37,y:54))
            p.addCurve(to:CGPoint(x:21,y:31),control1:CGPoint(x:37,y:36),control2:CGPoint(x:32,y:31))
        },
        Path { p in // 9
            p.move(to:CGPoint(x:6,y:47))
            p.addCurve(to:CGPoint(x:20,y:59),control1:CGPoint(x:7,y:54),control2:CGPoint(x:12,y:59))
            p.addCurve(to:CGPoint(x:37,y:37),control1:CGPoint(x:31,y:59),control2:CGPoint(x:37,y:52))
            p.addLine(to:CGPoint(x:37,y:23))
            p.addCurve(to:CGPoint(x:21,y:5),control1:CGPoint(x:37,y:12),control2:CGPoint(x:31,y:5))
            p.addCurve(to:CGPoint(x:5,y:22),control1:CGPoint(x:11,y:5),control2:CGPoint(x:5,y:12))
            p.addCurve(to:CGPoint(x:21,y:38),control1:CGPoint(x:5,y:32),control2:CGPoint(x:11,y:38))
            p.addCurve(to:CGPoint(x:37,y:22),control1:CGPoint(x:31,y:38),control2:CGPoint(x:37,y:31))
        }
    ]
}

struct ClockAppearanceSettings: View {
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store:Store
    private var dateChoice:Binding<ClockDate> {
        Binding(get:{store.data.clockDate},set:{ format in
            var saved = store.data.faceCalendar ?? [:]
            saved["Shared"] = format.fields
            store.data.faceCalendar = saved
            store.persist()
        })
    }
    private func option(_ face:ClockLayout, at date:Date) -> some View {
        let chosen = store.data.currentFace == face
        return Button { store.chooseFace(face) } label: {
            VStack(spacing:4) {
                ClockFaceView(date:date,compact:true,previewLayout:face,thumbnail:true)
                    .frame(width:110,height:110)
                Text(face.title).font(.subheadline.bold()).foregroundStyle(chosen ? colors.text:ink)
            }.padding(.vertical,10).frame(maxWidth:.infinity)
                    .background(chosen ? colors.highlight(0.12):milk,in:RoundedRectangle(cornerRadius:18))
                .overlay(RoundedRectangle(cornerRadius:18).stroke(chosen ? colors.text:.clear,lineWidth:2))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(face.title).accessibilityAddTraits(chosen ? .isSelected:[])
    }
    private var themePicker:some View {
        Picker("Appearance",selection:Binding(get:{ store.data.appearance },set:{ choice in
            store.data.theme = choice.rawValue
            store.persist()
        })) {
            ForEach(AppTheme.allCases,id:\.self) { theme in
                Text(theme.rawValue).tag(theme)
            }
        }.pickerStyle(.segmented)
    }
    var body: some View {
        TimelineView(.periodic(from:.now,by:1)) { tick in
            VStack(alignment:.leading,spacing:10) {
                Text("Clock style").font(.headline)
                HStack(spacing:10) {
                    option(.numbered,at:tick.date)
                    option(.minimal,at:tick.date)
                }
                Text("Time format").font(.subheadline.bold())
                Picker("Time format",selection:$store.data.use24) {
                    Text("12-hour").tag(false)
                    Text("24-hour").tag(true)
                }.pickerStyle(.segmented).onChange(of:store.data.use24) { _,_ in store.persist() }
                Text("Show date").font(.subheadline.bold())
                Picker("Show date",selection:dateChoice) {
                    ForEach(ClockDate.allCases,id:\.self) { format in
                        Text(format == .hidden ? "Off":format.text(tick.date)).tag(format)
                    }
                }.pickerStyle(.segmented)
                Text("Appearance").font(.subheadline.bold())
                themePicker
                AccentChooser()
            }.foregroundStyle(ink).padding(.vertical,4)
        }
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



struct ClockComparison {
    let reference: Date
    let selected: Date

    init(reference: Date, hours: Double) {
        self.reference = reference
        selected = reference.addingTimeInterval(hours * 3600)
    }

    func localLabel(calendar: Calendar = .current) -> String {
        if selected == reference { return "Your time" }
        if calendar.isDate(selected, inSameDayAs: reference) { return "Today" }
        return selected < reference ? "Yesterday" : "Tomorrow"
    }

    func comparisonCue(calendar: Calendar = .current) -> String {
        guard selected != reference else { return "Slide to adjust" }
        guard calendar.isDate(selected, inSameDayAs: reference) else {
            return localLabel(calendar: calendar)
        }
        let minutes = Int((abs(selected.timeIntervalSince(reference)) / 60).rounded())
        let amount = minutes < 60 ? "\(minutes)m" :
            "\(minutes / 60)" + (minutes % 60 == 0 ? "h" : "\u{00BD}h")
        return amount + (selected > reference ? " ahead" : " behind")
    }

}

// Comparison is temporary and never saved with the user's list of cities.
struct ClockComparisonSession {
    private(set) var hours = 0.0
    private(set) var deadline: ContinuousClock.Instant?
    private var sliding = false
    private var scrolling = false

    mutating func select(_ value: Double, at now: ContinuousClock.Instant = ContinuousClock().now) {
        hours = value
        renew(at: now)
    }

    mutating func setSliding(_ active: Bool, at now: ContinuousClock.Instant = ContinuousClock().now) {
        sliding = active
        renew(at: now)
    }

    mutating func setScrolling(_ active: Bool, at now: ContinuousClock.Instant = ContinuousClock().now) {
        scrolling = active
        renew(at: now)
    }

    private mutating func renew(at now: ContinuousClock.Instant) {
        deadline = hours == 0 || sliding || scrolling ? nil : now.advanced(by: .seconds(120))
    }

    mutating func expireIfNeeded(at now: ContinuousClock.Instant = ContinuousClock().now) {
        if let deadline, now >= deadline { reset() }
    }

    mutating func reset() { self = Self() }
}

// The scroll view and the fixed controls use one instant, even at midnight.
struct ClockComparisonLayout<Content: View>: View {
    @EnvironmentObject private var store: Store
    @Environment(\.scenePhase) private var scenePhase
    @State private var session = ClockComparisonSession()
    let content: (ClockComparison, CGFloat) -> Content

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tick in
            let comparison = ClockComparison(reference: tick.date, hours: session.hours)
            VStack(spacing: 0) {
                GeometryReader { area in
                    content(comparison, area.size.height)
                        .onScrollPhaseChange { _, phase in session.setScrolling(phase != .idle) }
                }
                if !store.data.cities.isEmpty {
                    ComparisonBar(time: comparison, session: $session, use24: store.data.use24)
                        .frame(maxWidth: 610)
                        .padding(.horizontal, 19)
                        .padding(.bottom, 6)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onChange(of: store.data.cities.isEmpty) { _, empty in
            if empty { session.reset() }
        }
        .onDisappear { session.reset() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { session.reset() }
            if phase == .active { session.expireIfNeeded() }
        }
        .task(id: session.deadline) {
            guard let deadline = session.deadline else { return }
            do { try await ContinuousClock().sleep(until: deadline) }
            catch { return }
            session.expireIfNeeded()
        }
    }
}

private struct ComparisonBar: View {
    @Environment(\.calicoColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    let time: ClockComparison
    @Binding var session: ClockComparisonSession
    let use24: Bool
    private var hours: Double { session.hours }

    @ScaledMetric(relativeTo: .title2) private var comparisonSize: CGFloat = 26
    private var heading: some View {
        Text("Compare time zones")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(colors.text)
            .accessibilityAddTraits(.isHeader)
    }

    private var readout: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(clockText(time.selected, .current, use24))
                .font(.system(size: comparisonSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .layoutPriority(1)
            Text(time.comparisonCue())
                .font(.footnote.weight(.medium))
                .foregroundStyle(colors.text)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                .minimumScaleFactor(0.82)
        }
        .accessibilityElement(children: .combine)
    }

    private var slider: some View {
        Slider(value: Binding(get: { session.hours }, set: { session.select($0) }),
               in: -12...12, step: 0.5, onEditingChanged: { session.setSliding($0) })
            .tint(colors.sliderTint)
            .frame(minHeight: 44)
            .accessibilityLabel("Compare time zones")
            .accessibilityValue(clockText(time.selected, .current, use24) + ", " +
                (hours == 0 ? "current time" : time.comparisonCue()))
            .accessibilityHint("Adjust in half-hour steps to compare all cities.")
    }

    private var reset: some View {
        Button { session.reset() } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.uturn.backward").accessibilityHidden(true)
                Text("Back to now")
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(colors.text)
            .padding(.horizontal, 11).padding(.vertical, 6)
            .background(paper, in: Capsule())
            .overlay(Capsule().strokeBorder(colors.text.opacity(0.20)))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows the current time in every city")
        // Reserve the same space when crossing zero so the slider never moves.
        .opacity(hours == 0 ? 0 : 1)
        .disabled(hours == 0)
        .accessibilityHidden(hours == 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                if typeSize <= .large {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            heading
                            readout
                        }
                        .frame(width: 198, alignment: .leading)
                        Spacer(minLength: 0)
                        reset.fixedSize(horizontal: true, vertical: false)
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        heading.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                        reset.fixedSize(horizontal: true, vertical: false)
                    }
                    readout
                }
                VStack(alignment: .leading, spacing: 4) {
                    heading
                    readout
                    reset
                }
            }
            slider
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.top, 9)
        .background(colors.highlight(0.10).opacity(0.72), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

struct Clocks: View {
    @Environment(\.dashboardHeight) private var availableHeight
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store: Store
    let comparison: ClockComparison
    let scrollHeight: CGFloat

    var body: some View {
        let now = comparison.selected
        let cityCount = min(store.data.cities.count, 3)
        // The measured viewport already excludes the fixed comparison bar.
        let headerAndSpacing: CGFloat = availableHeight < 600 ? 92 : 148
        let minimumFaceHeight: CGFloat = availableHeight < 520 ? 142 : 154
        let rowHeight: CGFloat = availableHeight < 520 ? 50 : 56
        let faceHeight = cityCount == 0 ? 326 : max(minimumFaceHeight, scrollHeight - headerAndSpacing - CGFloat(cityCount) * rowHeight)
        VStack(spacing:16) {
            ClockFaceView(date:comparison.reference)
                .frame(maxWidth:326,maxHeight:326)
                .frame(height:faceHeight,alignment:.center)
                .contentShape(Rectangle())
                .simultaneousGesture(DragGesture(minimumDistance:24).onEnded { gesture in
                    let delta = gesture.translation
                    if abs(delta.width) > max(36,abs(delta.height)*1.35) { store.stepFace(delta.width < 0 ? 1:-1) }
                })
                .contextMenu {
                    Button("Full screen") { store.expanded = DisplayTarget(session:nil) }
                    Button("Bedside mode") { store.expanded = DisplayTarget(session:nil,bedside:true) }
                }
            if !store.data.cities.isEmpty {
                VStack(alignment:.leading,spacing:0) {
                    ForEach(store.data.cities,id:\.self) { id in
                        if let zone = TimeZone(identifier:id) {
                            let components = Calendar.current.dateComponents(in:zone,from:now)
                            if id != store.data.cities.first { Divider().padding(.horizontal,16) }
                            HStack(spacing:6) {
                                VStack(alignment:.leading,spacing:2) {
                                    Text(cityName(id)).font(.body.weight(.semibold)).fixedSize(horizontal:false,vertical:true)
                                    Text(cityDay(now,zone,relativeTo:comparison.reference)).font(.caption).foregroundStyle(dim)
                                }
                                Spacer(minLength:0)
                                let daytime = (6..<18).contains(components.hour ?? 0)
                                Image(systemName:daytime ? "sun.max.fill":"moon.fill")
                                    .font(.subheadline).foregroundStyle(colors.text).frame(width:20)
                                    .accessibilityHidden(true)
                                // Reserve two hour digits so the icons stay aligned across noon and midnight.
                                ZStack(alignment:.trailing) {
                                    Text(store.data.use24 ? "00:00":"00:00 AM").hidden().accessibilityHidden(true)
                                    Text(clockText(now,zone,store.data.use24))
                                        .foregroundStyle(comparison.selected == comparison.reference ? ink : colors.text)
                                }.digits(21).layoutPriority(1)
                            }.padding(.horizontal,16).padding(.vertical,availableHeight < 520 ? 5:8).contentShape(Rectangle()).contextMenu {
                                Button("Remove",role:.destructive) {
                                    guard let index = store.data.cities.firstIndex(of:id) else { return }
                                    store.rememberDeletion("City removed",.city(id,index))
                                    store.data.cities.remove(at:index)
                                    store.persist()
                                }
                            }.movableCard(.clock,id)
                        }
                    }
                }.padding(.bottom,2)
                    .clipShape(RoundedRectangle(cornerRadius:24))
                    .background(paper,in:RoundedRectangle(cornerRadius:24))
                    .overlay(RoundedRectangle(cornerRadius:24).strokeBorder(ruleColor))
            } else {
                EmptyToolList(symbol:"globe",title:"Compare time zones",hint:"Tap Add city to see the time somewhere else.")
            }
        }
    }
}

struct CityPicker:View {
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store:Store
    @Environment(\.dismiss) var dismiss
    @State var query = ""
    private var available:[String] {
        let term = query.trimmingCharacters(in:.whitespacesAndNewlines)
        let existing = Set(store.data.cities)
        return TimeZone.knownTimeZoneIdentifiers.filter { !existing.contains($0) }
            .map { (id:$0, name:cityName($0)) }
            .filter { term.isEmpty || $0.name.localizedCaseInsensitiveContains(term) || $0.id.localizedCaseInsensitiveContains(term) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .map { $0.id }
    }
    var body: some View {
        NavigationStack {
            let matches = available
            List(matches,id:\.self) { id in
                Button { store.data.cities.append(id); store.persist(); dismiss() } label: {
                    Text(cityName(id))
                }
            }.searchable(text:$query,prompt:"City, state or country").navigationTitle("Add city")
                .overlay { if matches.isEmpty { ContentUnavailableView.search(text:query) } }
                .toolbar { Button("Cancel") { dismiss() } }
        }
    }
}
struct Counters:View {
    @Environment(\.dashboardHeight) private var availableHeight
    @Environment(\.calicoColors) private var colors
    @EnvironmentObject var store: Store
    @Binding var sheet:Sheet?
    func change(_ id:UUID, _ update:(inout Tally)->Void) {
        guard let i = store.data.counters.firstIndex(where:{$0.id == id}) else { return }
        update(&store.data.counters[i])
        store.pulse(); store.persist()
    }
    var body:some View {
        VStack(spacing:10) {
            if store.data.counters.isEmpty {
                EmptyToolList(symbol:"number",title:"No counters",hint:"Tap Add to start counting.")
            }
            ForEach(store.data.counters) { counter in
                VStack(spacing:6) {
                    HStack {
                        Button { sheet = .counter(counter) } label: {
                            Text(counter.name).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                                .frame(minHeight:44).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityHint("Edit counter")
                        Spacer()
                        if counter.previous != nil {
                            Button { store.data.undoCount(counter.id); store.persist() } label: {
                                Text("Undo").font(.subheadline.weight(.medium)).foregroundStyle(colors.text)
                                    .frame(minWidth:44,minHeight:44)
                            }.accessibilityLabel(counter.resetRecordID != nil ? "Undo reset":"Undo last count")
                        }
                        if counter.value > 0 {
                            Button("Reset") { store.data.resetCount(counter.id); store.persist() }
                                .font(.subheadline.weight(.medium)).foregroundStyle(colors.text).frame(minHeight:44)
                        }
                        Button("Edit") { sheet = .counter(counter) }
                            .foregroundStyle(colors.text).font(.subheadline.weight(.medium)).frame(minWidth:44,minHeight:44)
                            .accessibilityLabel("Edit "+counter.name)
                    }
                    HStack {
                        Button { change(counter.id) { $0.set($0.value-$0.step) } } label: {
                            Image(systemName:"minus").frame(width:62,height:62).crystal()
                        }.disabled(counter.value == 0).opacity(counter.value == 0 ? 0.4:1).accessibilityLabel("Subtract \(counter.step)")
                        Button { change(counter.id) { $0.set($0.value+$0.step) } } label: {
                            Text(String(counter.value)).digits(59,minimum:0.25).contentTransition(.numericText()).frame(maxWidth:.infinity).contentShape(Rectangle())
                        }.disabled(counter.value >= 999999999).accessibilityHint("Add \(counter.step)")
                        Button { change(counter.id) { $0.set($0.value+$0.step) } } label: {
                            Image(systemName:"plus").font(.title2.bold()).frame(width:64,height:64).background(colors.button,in:Circle()).foregroundStyle(colors.label)
                        }.disabled(counter.value >= 999999999).accessibilityLabel("Add \(counter.step)")
                    }
                    if counter.goal > 0 {
                        ProgressView(value:min(1,Double(counter.value)/Double(counter.goal))).tint(colors.accent)
                        Text(counter.value >= counter.goal ? "Goal reached":"\(counter.value) of \(counter.goal)").font(.subheadline).foregroundStyle(colors.text)
                    } else if counter.step != 1 { Text("Step  \(counter.step)").font(.caption).foregroundStyle(dim) }
                }.panel(vertical:availableHeight < 650 ? 8:12).movableCard(.count,counter.id.uuidString)
            }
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


