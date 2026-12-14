import Foundation

public struct Phase: Identifiable, Codable, Equatable {
    public var id = UUID()
    public var name: String
    public var seconds: Int
    public init(_ name: String, _ seconds: Int) {
        self.name = name
        self.seconds = max(1, seconds)
    }
}

public struct Split: Codable, Identifiable {
    public var id = UUID()
    public var label = ""
    public var stamp: Double
    public var duration: Double
}

public enum Tone: String, Codable, CaseIterable {
    case chime = "Chime", bell = "Bell", pulse = "Pulse", silent = "Silent"
}

public struct Session: Codable, Identifiable {
    public var id = UUID()
    public var name: String
    public var steps: [Phase]
    public var rounds: Int
    public var folder = ""
    public var tint = 0
    public var tone = Tone.chime
    var soundFile:String?
    var buzz:String?
    public var talk = false
    public var halfway = false
    public var overtime = false
    public var deadline: Date?
    public var splits: [Split] = []
    public var anchor: Date?
    var quick:Bool?
    var favorite: Bool?
    var cohort: UUID?
    var ghost: UUID?
    var budget: Bool?
    var rest: Int?
    public var bank = 0.0
    public var adjustments: [Int:Double] = [:]
    public var recorded = false
    public var stopwatch: Bool { steps.isEmpty }
    public var count: Int { strideCount * rounds - (hasBreak ? 1:0) }
    public var active: Bool { anchor != nil }
    public var started: Bool { active || bank > 0 || !splits.isEmpty }
    public init(_ name: String, _ steps: [Phase] = [], _ rounds: Int = 1) {
        self.name = name
        self.steps = steps
        self.rounds = max(1,min(64,rounds))
    }
    public static func event(_ name: String, now: Date, at date: Date) -> Session {
        var s = Session(name,[Phase("Event",max(1,Int(ceil(date.timeIntervalSince(now)))))])
        s.anchor = now
        s.deadline = date
        s.overtime = true
        return s
    }
    var hasBreak:Bool { !stopwatch && (rest ?? 0) > 0 && rounds > 1 }
    var strideCount:Int { steps.count + (hasBreak ? 1:0) }
    func phase(_ i:Int) -> Phase {
        let n = i % strideCount
        return n == steps.count ? Phase("Break",rest ?? 1):steps[n]
    }
    public var cycle: Double { Double(steps.reduce(0) { $0 + $1.seconds }) }
    public var total: Double {
        if let end = deadline, let start = anchor { return max(0,end.timeIntervalSince(start)) }
        return cycle * Double(rounds) + (hasBreak ? Double((rest ?? 0)*(rounds-1)):0) + adjustments.values.reduce(0,+)
    }
    public func elapsed(_ now: Date) -> Double {
        bank + (anchor.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }
    func progress(at now:Date) -> Double {
        guard total > 0 else { return 0 }
        return min(1,max(0,elapsed(now)/total))
    }
    func finishTime(at now:Date) -> Date? {
        guard let anchor, !stopwatch, !done(now) else { return nil }
        return deadline ?? anchor.addingTimeInterval(total-bank)
    }
    public func done(_ now: Date) -> Bool { !stopwatch && elapsed(now) + 0.000001 >= total }
    public func lapTime(_ now: Date) -> Double { max(0,elapsed(now) - (splits.last?.stamp ?? 0)) }
    public var best: Double? { splits.map(\.duration).min() }
    public mutating func toggle(_ now: Date) {
        guard deadline == nil, !waiting(now), !done(now) else { return }
        if active { bank = elapsed(now); anchor = nil; cohort = nil } else { anchor = now }
    }
    public mutating func lap(_ now: Date) {
        guard stopwatch, active, lapTime(now) > 0 else { return }
        splits.append(Split(stamp: elapsed(now),duration: lapTime(now)))
    }
    public mutating func reset() {
        guard deadline == nil else { return }
        anchor = nil
        cohort = nil
        bank = 0
        splits = []
        recorded = false
        adjustments = [:]
    }
    public func length(_ i: Int) -> Double {
        if deadline != nil { return total }
        return Double(phase(i).seconds) + (adjustments[i] ?? 0)
    }
    public func position(_ now: Date) -> (index:Int, left:Double) {
        guard !stopwatch else { return (0,0) }
        var remaining = elapsed(now)
        for index in 0..<count {
            let span = length(index)
            if remaining + 0.000001 < span { return (index,span-remaining) }
            remaining -= span
        }
        return (count,0)
    }
    public mutating func adjust(_ amount: Double, at now: Date, skip: Bool = false) {
        guard !stopwatch, started, !waiting(now), deadline == nil, !done(now) else { return }
        let p = position(now)
        guard p.index < count else { return }
        let change = skip ? -p.left : max(min(0,1-p.left),amount)
        adjustments[p.index,default:0] += change
        if !skip || budget != true || p.index+1 == count { cohort = nil }
        if skip && budget == true && p.index+1 < count {
            let extra = p.left / Double(count-p.index-1)
            for i in (p.index+1)..<count { adjustments[i,default:0] += extra }
        }
    }
    public func cues(_ now: Date, limit: Int = 32) -> [(String, Date)] {
        guard !stopwatch, let origin = anchor, !done(now) else { return [] }
        let start = origin.addingTimeInterval(-bank)
        var events: [(String,Date)] = []
        if waiting(now) { events.append(("Start "+name+" now",origin)) }
        var end = 0.0
        for index in 0..<count {
            end += length(index)
            let date = start.addingTimeInterval(end)
            if date > now, index+1 < count, events.count < limit {
                events.append((phase(index+1).name + " · Round " + String((index+1)/strideCount+1),date))
            }
        }
        let mid = start.addingTimeInterval(total/2)
        // A phase announcement at halfway already marks the transition.
        if halfway && mid > now && !events.contains(where:{ abs($0.1.timeIntervalSince(mid)) < 0.001 }) {
            events.append(("Halfway",mid))
        }
        events.append(("Finished",deadline ?? start.addingTimeInterval(total)))
        return events.sorted { $0.1 < $1.1 }
    }
}

public struct Tally: Codable, Identifiable {
    public var id = UUID()
    public var name: String
    public var value = 0
    public var step = 1
    public var goal = 0
    var favorite:Bool?
    public var previous: Int?
    var highWater:Int?
    var previousHigh:Int?
    var resetRecordID:UUID?
    public init(_ name:String) { self.name = name }
    public mutating func set(_ next:Int) {
        let updated = min(999999999,max(0,next))
        guard value != updated else { return }
        resetRecordID = nil
        previous = value
        previousHigh = max(value,highWater ?? 0)
        highWater = max(updated,previousHigh ?? 0)
        value = updated
    }
    public mutating func undo() {
        if let previous {
            value = previous
            highWater = previousHigh ?? previous
            previousHigh = nil
            self.previous = nil
        }
    }
}

public struct Record: Identifiable, Codable {
    public var id = UUID()
    public var name: String
    public var date: Date
    public var duration: Double
    public var action: String
    public var splits: [Split]
    var countValue:Int?
    var renamedAt:Date?

    // Only the name is editable. Preserve the original snapshot and its identity.
    mutating func mergeName(from other:Record) {
        guard id == other.id, let stamp = other.renamedAt,
              stamp > (renamedAt ?? .distantPast) else { return }
        name = other.name
        renamedAt = stamp
    }
    var tags:String?
    public var notes: String?
    public var plan: Double?
    public var detail: String?
}

public struct Ledger: Codable {
    public var sessions: [Session] = [
        Session("Stopwatch"),
        Session("Focus",[Phase("Focus",1500)]),
        Session("Tea",[Phase("Steep",180)]),
        Session("Intervals",[Phase("Work",40),Phase("Rest",20)],8)
    ]
    public var counters = [Tally("Reps"),Tally("Glasses of water")]
    public var cities = ["Asia/Tokyo","Europe/London","America/New_York"]
    public var history: [Record] = []
    var syncFolder:Data?
    var removedRecords:Set<UUID>?
    var groups:[TimerGroup]?
    var theme:String?
    var accentName:String?
    var face:String?
    var clockStyle:String?
    var clockColor:String?
    var lastTimer:Session?
    var lastFinish:Date?
    var clockFinish:String?
    var clockLighting:String?
    var sweep:Bool?
    var dialNumbers:String?
    var dialMarkers:String?
    var handStyle:String?
    var photoClock:Bool?
    var quickTone:Tone?
    var faceColors:[String:String]?
    var starredFaces:Set<String>?
    var faceSchedule:[String:String]?
    var automaticFaces:Bool?
    var clockDetails:Set<String>?
    var faceCalendar:[String:Set<String>]?
    var extraCity:String?
    var localSky:Bool?
    var accent:Int?
    var confirmOff:Bool?
    var showLive: Bool?
    var alarms: [Wake]?
    var sleepPlan:SleepPlan?
    var saved: [Record]?
    mutating func keep(_ entry: Record) {
        var copy = entry
        copy.id = UUID()
        saved = [copy] + (saved ?? [])
    }
    public var remember = true
    public var use24 = false
    public var stayAwake = false
    public var haptics = true
    public init() {
        sessions[1].folder = "Work"
        sessions[2].folder = "Kitchen"
        sessions[3].folder = "Training"
        for i in 1...3 { sessions[i].tint = (i-1)%4 }
        counters[1].goal = 8
    }
    mutating func consolidateWatches(at now:Date) {
        let watches = sessions.filter { $0.stopwatch }
        var primary = watches.first(where:{ $0.active }) ?? watches.first(where:{ $0.started }) ?? watches.first ?? Session("Stopwatch")
        primary.name = "Stopwatch"
        for s in watches where s.id != primary.id && (s.started || !s.splits.isEmpty) {
            keep(Record(name:s.name,date:now,duration:s.elapsed(now),action:"Stopwatch",splits:s.splits))
        }
        sessions.removeAll { $0.stopwatch }
        sessions.insert(primary,at:0)
    }
    private mutating func addHistory(_ entry:Record) {
        history.insert(entry,at:0)
        history.sort { $0.date > $1.date }
        if history.count > 300 { history.removeLast(history.count-300) }
    }
    mutating func resetCount(_ id:UUID, at date:Date = Date()) {
        guard let i = counters.firstIndex(where:{ $0.id == id }), counters[i].value != 0 else { return }
        let tally = counters[i]
        counters[i].set(0)
        guard remember else { return }
        var row = Record(name:tally.name,date:date,duration:0,action:"Counter",splits:[])
        row.countValue = tally.value
        addHistory(row)
        counters[i].resetRecordID = row.id
    }
    mutating func undoCount(_ id:UUID) {
        guard let i = counters.firstIndex(where:{ $0.id == id }), counters[i].previous != nil else { return }
        if let rowID = counters[i].resetRecordID {
            history.removeAll { $0.id == rowID }
            counters[i].resetRecordID = nil
        }
        counters[i].undo()
    }
    @discardableResult public mutating func archive(_ s: Session, at date: Date) -> UUID? {
        if !s.stopwatch, s.deadline == nil, !s.recorded, s.started, s.done(date) {
            let end = date.addingTimeInterval(s.total-s.elapsed(date))
            if end >= (lastFinish ?? .distantPast) {
                var template = s
                template.reset()
                lastTimer = template
                lastFinish = end
            }
        }
        guard remember, s.started, !s.waiting(date), !s.recorded else { return nil }
        let finished = s.done(date)
        let end = finished && s.active ? date.addingTimeInterval(s.total-s.elapsed(date)) : date
        let entry = Record(name:s.name,date:end,duration:finished ? s.total : s.elapsed(date),
                           action:s.stopwatch ? "Stopwatch" : (finished ? "Completed":"Cancelled"),splits:s.splits)
        addHistory(entry)
        return entry.id
    }
    @discardableResult public mutating func reconcile(_ now: Date) -> Bool {
        let ids = sessions.indices.filter { !sessions[$0].recorded && sessions[$0].started && sessions[$0].done(now) }
        for i in ids {
            let s = sessions[i]
            archive(s,at:now)
            sessions[i].recorded = true
        }
        return !ids.isEmpty
    }
}

public func display(_ time: Double, fractions: Bool = false) -> String {
    let hundredths = Int(max(0,time) * 100 + 0.0001)
    let s = fractions ? hundredths / 100 : Int(ceil(max(0,time)))
    let hours = s/3600
    let prefix = hours >= 24 ? "\(hours/24)d " : ""
    return prefix + (hours > 0 ? String(format:"%02d:",hours%24) : "") +
        String(format:"%02d:%02d",(s/60)%60,s%60) + (fractions ? String(format:".%02d",hundredths%100) : "")
}


struct TimerGroup:Identifiable,Codable {
    var id = UUID()
    var name:String
    var members:Set<UUID>
    var simultaneous:Bool
}

struct QuickEntry {
    let name: String
    let seconds: Int
    private static let suffix = try? NSRegularExpression(pattern:#"(?:^|\s)((?:[0-9]{1,6}h\s*)?(?:[0-9]{1,6}m\s*)?(?:[0-9]{1,6}s)?|[0-9]{1,6})$"#,options:.caseInsensitive)
    private static let units = try? NSRegularExpression(pattern:#"([0-9]+)([hms])"#,options:.caseInsensitive)

    init?(_ input: String) {
        let text = input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 120,
              let match = Self.suffix?.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)),
              let range = Range(match.range(at:1),in:text) else { return nil }
        let title = text[..<range.lowerBound].trimmingCharacters(in:.whitespacesAndNewlines)
        guard title.range(of:#"(?:^|\s)[0-9]+[hms]\s*$"#,options:[.regularExpression,.caseInsensitive]) == nil else { return nil }
        let duration = String(text[range]).lowercased()
        if let n = quickSeconds(duration) { seconds = n }
        else {
            let raw = duration as NSString
            var sum = 0
            for part in Self.units?.matches(in:duration,range:NSRange(location:0,length:raw.length)) ?? [] {
                guard let n = Int(raw.substring(with:part.range(at:1))) else { return nil }
                let unit = raw.substring(with:part.range(at:2))
                sum += n * (unit == "h" ? 3600 : unit == "m" ? 60 : 1)
            }
            guard (1...359999).contains(sum) else { return nil }
            seconds = sum
        }
        name = title
    }
}

func quickSeconds(_ input:String) -> Int? {
    guard (1...6).contains(input.count), input.allSatisfy({ $0.isASCII && $0.isNumber }),
          let n = Int(input), n > 0, n%100 < 60, (n/100)%100 < 60 else { return nil }
    return n/10000*3600 + (n/100)%100*60 + n%100
}

extension Ledger {
    mutating func shift(_ group:UUID, by delta:Double, now:Date) -> Bool {
        let indices = sessions.indices.filter { sessions[$0].cohort == group }
        guard indices.count >= 2, indices.allSatisfy({ i in
            let s = sessions[i]
            return s.active && !s.done(now) && (s.waiting(now)
                ? s.anchor!.addingTimeInterval(delta) >= now
                : min(s.total-s.elapsed(now),s.length(s.count-1))+delta >= 1)
        }) else { return false }
        for i in indices {
            if sessions[i].waiting(now) {
                let start = sessions[i].anchor!.addingTimeInterval(delta)
                sessions[i].anchor = start
            } else {
                let last = sessions[i].count-1
                sessions[i].adjustments[last,default:0] += delta
            }
        }
        return true
    }
}
