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
    public func done(_ now: Date) -> Bool { !stopwatch && elapsed(now) >= total }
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
            if remaining < span { return (index,span-remaining) }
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
        if !skip || budget != true { cohort = nil }
        if skip && budget == true && p.index+1 < count {
            let extra = p.left / Double(count-p.index-1)
            for i in (p.index+1)..<count { adjustments[i,default:0] += extra }
        }
    }
    public func cues(_ now: Date, limit: Int = 32) -> [(String, Date)] {
        guard !stopwatch, let origin = anchor, !done(now) else { return [] }
        let start = origin.addingTimeInterval(-bank)
        var events: [(String,Date)] = []
        if waiting(now) { events.append(("Start now",origin)) }
        var end = 0.0
        for index in 0..<count {
            end += length(index)
            let date = start.addingTimeInterval(end)
            if date > now, index+1 < count, events.count < limit {
                events.append((phase(index+1).name + " · Round " + String((index+1)/strideCount+1),date))
            }
        }
        let mid = start.addingTimeInterval(total/2)
        if halfway && mid > now { events.append(("Halfway",mid)) }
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
    public init(_ name:String) { self.name = name }
    public mutating func set(_ next:Int) {
        previous = value
        value = min(999999999,max(0,next))
    }
    public mutating func undo() {
        if let previous { value = previous; self.previous = nil }
    }
}

public struct Record: Identifiable, Codable {
    public var id = UUID()
    public var name: String
    public var date: Date
    public var duration: Double
    public var action: String
    public var splits: [Split]
    var tags:String?
    public var notes: String?
    public var plan: Double?
    public var detail: String?
}

public struct Ledger: Codable {
    public var sessions: [Session] = [
        Session("Main"), Session("Training"),
        Session("Focus session",[Phase("Focus",1500)]),
        Session("Tea steep",[Phase("Steep",180)]),
        Session("Workout intervals",[Phase("Work",40),Phase("Rest",20)],8)
    ]
    public var counters = [Tally("Reps"),Tally("Glasses of water")]
    public var cities = ["Asia/Tokyo","Europe/London","America/New_York"]
    public var history: [Record] = []
    var syncFolder:Data?
    var removedRecords:Set<UUID>?
    var groups:[TimerGroup]?
    var theme:String?
    var face:String?
    var accent:Int?
    var confirmOff:Bool?
    var showLive: Bool?
    var alarms: [Wake]?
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
        sessions[2].folder = "Work"
        sessions[3].folder = "Kitchen"
        sessions[4].folder = "Training"
        for i in 2...4 { sessions[i].tint = (i-2)%4 }
        counters[1].goal = 8
    }
    public mutating func archive(_ s: Session, at date: Date) {
        guard remember, s.started, !s.recorded else { return }
        let finished = s.done(date)
        let end = finished ? date.addingTimeInterval(s.total-s.elapsed(date)) : date
        history.insert(Record(name:s.name,date:end,duration:finished ? s.total : s.elapsed(date),
                              action:s.stopwatch ? "Stopwatch" : (finished ? "Completed":"Cancelled"),splits:s.splits),at:0)
        history = Array(history.prefix(300))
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

