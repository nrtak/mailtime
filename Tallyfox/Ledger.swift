import Foundation

enum HomeBlock: String {
    case bills = "Up next", people = "People", groups = "Groups", goal = "Savings goal", recent = "Recent activity"
}
enum QuickAction: String, CaseIterable {
    case split = "Split a bill", receipt = "Itemize", due = "Add bill", payment = "Payment", group = "New group", plan = "Edit plan"
    var symbol: String {
        switch self {
        case .split: return "divide.circle"
        case .receipt: return "viewfinder"
        case .due: return "calendar.badge.plus"
        case .payment: return "arrow.left.arrow.right"
        case .group: return "person.3"
        case .plan: return "target"
        }
    }
}
enum MenuPreset: String, CaseIterable, Identifiable {
    case everyday, roommates, couples, friends, coworkers, travel
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var subtitle: String {
        switch self {
        case .everyday: return "Bills, people and everyday splits"
        case .roommates: return "Rent, utilities and shared bills"
        case .couples: return "Shared goals and household spending"
        case .friends: return "Dinner receipts and group outings"
        case .coworkers: return "Lunch splits and reimbursements"
        case .travel: return "Trip groups and recent expenses"
        }
    }
    var symbol: String {
        switch self {
        case .everyday: return "square.grid.2x2.fill"
        case .roommates: return "house.fill"
        case .couples: return "heart.fill"
        case .friends: return "person.2.fill"
        case .coworkers: return "briefcase.fill"
        case .travel: return "airplane"
        }
    }
    var role: String {
        switch self {
        case .roommates: return "Roommate"
        case .couples: return "Partner"
        case .coworkers: return "Coworker"
        default: return "Friend"
        }
    }
    var actions: [QuickAction] {
        switch self {
        case .everyday: return [.split,.receipt]
        case .roommates: return [.due,.split]
        case .couples: return [.split,.plan]
        case .friends: return [.receipt,.split]
        case .coworkers: return [.split,.payment]
        case .travel: return [.group,.split]
        }
    }
    var blocks: [HomeBlock] {
        switch self {
        case .everyday: return [.bills,.people]
        case .roommates: return [.bills,.groups]
        case .couples: return [.goal,.bills]
        case .friends: return [.people,.groups]
        case .coworkers: return [.people,.recent]
        case .travel: return [.groups,.recent]
        }
    }
    var tabs: [MainTab] {
        switch self {
        case .roommates: return [.home,.bills,.add,.people,.together]
        case .couples: return [.home,.together,.add,.bills,.people]
        case .friends,.travel: return [.home,.people,.add,.together,.bills]
        default: return [.home,.people,.add,.bills,.together]
        }
    }
    var addOrder: [QuickAction] { actions + QuickAction.allCases.filter { !actions.contains($0) } }
}
enum MainTab: String, CaseIterable {
    case home = "Home", people = "People", add = "Add", bills = "Bills", together = "Together"
    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .people: return "person.2.fill"
        case .add: return "plus.circle.fill"
        case .bills: return "calendar"
        case .together: return "heart.fill"
        }
    }
}

let myself = "me"
func uid() -> String { UUID().uuidString }
extension String {
    var clean: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
enum Cash {
    static let limit = 99_999_999
    static func parse(_ text: String, scale: Int = 2) -> Int? {
        let raw = text.clean.replacingOccurrences(of: ",", with: ".")
        guard !raw.isEmpty, raw != ".", raw.count < 14,
              raw.allSatisfy({ "0123456789.".contains($0) }) else { return nil }
        let parts = raw.components(separatedBy: ".")
        guard parts.count <= 2, scale > 0 || parts.count == 1 else { return nil }
        let fraction = parts.count == 2 ? parts[1] : ""
        guard fraction.count <= scale else { return nil }
        let digits = parts[0] + fraction + String(repeating: "0", count: scale - fraction.count)
        guard let value = Int(digits), value <= limit else { return nil }
        return value
    }
    static func input(_ value: Int, scale: Int = 2) -> String {
        scale == 0 ? String(value) : String(format: "%d.%02d", value / 100, value % 100)
    }
    static func allocate(_ amount: Int, weights: [Int]) -> [Int] {
        let total = weights.reduce(0,+)
        guard amount >= 0, total > 0, weights.allSatisfy({ $0 >= 0 }) else {
            return Array(repeating: 0, count: weights.count)
        }
        let products = weights.map { amount * $0 }
        var parts = products.map { $0 / total }
        let order = weights.indices.sorted { a,b in
            let x = products[a] % total, y = products[b] % total
            return x == y ? a < b : x > y
        }
        for k in order.prefix(amount - parts.reduce(0,+)) { parts[k] += 1 }
        return parts
    }
    static func expression(_ s: String, scale: Int) -> Int? {
        // Cash.parse trims around each operand. Never join separate amounts.
        let positive = s.replacingOccurrences(of: "−", with: "-")
        var total = 0, sign = 1, digits = ""
        for c in positive + "+" {
            if c == "+" || c == "-" {
                guard let n = parse(digits, scale: scale) else { return nil }
                total += sign * n
                sign = c == "+" ? 1 : -1
                digits = ""
            } else { digits.append(c) }
        }
        return (0...limit).contains(total) ? total : nil
    }
}

struct Person: Identifiable, Codable, Hashable {
    var id = uid()
    var name: String
    var role = "Friend"
    var percent = 50
    var gentle = true
    var archived = false
}
struct CircleGroup: Identifiable, Codable {
    var id = uid()
    var name: String
    var members: [String]
    var archived = false
}
struct Dish: Codable, Identifiable, Equatable {
    var id = uid()
    var name = ""
    var price = ""
    var owners: [String] = []
}
enum Method: String, Codable, CaseIterable {
    case equal = "Equal", percent = "Percent", exact = "Exact", items = "Items"
}
struct SplitDraft: Codable, Identifiable {
    var id = uid()
    var title = ""
    var members: [String] = [myself]
    var payer = myself
    var amount = ""
    var method = Method.equal
    var portions: [String:String] = [:]
    var multiple = false
    var payments: [String:String] = [:]
    var dishes: [Dish] = []
    var tax = ""
    var tip = ""
    var group: String?
    var bucket = "Ours"
    var date = Date()
    var memo = ""
    var category = "Dining"
    var attachment: String?
    var original: String?
    func receiptSubtotal(scale: Int) -> Int {
        dishes.reduce(0) { $0 + (Cash.parse($1.price, scale: scale) ?? 0) }
    }
    func make(scale: Int) throws -> Entry {
        let m = members
        guard m.count >= 2, Set(m).count == m.count, m.contains(myself), m.contains(payer) else {
            throw Problem("Choose at least one other person and a payer.")
        }
        var shares = [Int](repeating: 0, count: m.count)
        let total: Int
        if method == .items {
            guard !dishes.isEmpty else { throw Problem("Add an item first.") }
            for dish in dishes {
                guard !dish.name.clean.isEmpty, let price = Cash.parse(dish.price,scale:scale), price > 0 else {
                    throw Problem("Give each item a name and price.")
                }
                guard !dish.owners.isEmpty, Set(dish.owners).isSubset(of: Set(m)) else {
                    throw Problem("Assign every item before saving.")
                }
                let part = Cash.allocate(price,weights:m.map { dish.owners.contains($0) ? 1 : 0 })
                for i in m.indices { shares[i] += part[i] }
            }
            guard let taxValue = Cash.parse(tax.isEmpty ? "0" : tax,scale:scale),
                  let tipValue = Cash.parse(tip.isEmpty ? "0" : tip,scale:scale) else {
                throw Problem("Check the tax and tip.")
            }
            total = shares.reduce(0,+) + taxValue + tipValue
            guard total <= Cash.limit else { throw Problem("Total exceeds the supported amount.") }
            let fees = Cash.allocate(taxValue + tipValue,weights:shares)
            for i in m.indices { shares[i] += fees[i] }
        } else {
            guard let n = Cash.expression(amount,scale:scale), n > 0 else { throw Problem("Enter a positive bill total.") }
            total = n
            switch method {
            case .equal: shares = Cash.allocate(total,weights:m.map { _ in 1 })
            case .percent, .exact:
                let values = m.compactMap { Cash.parse(portions[$0] ?? "", scale: method == .percent ? 2 : scale) }
                guard values.count == m.count else { throw Problem("Fill in each person’s share.") }
                if method == .percent {
                    guard values.reduce(0,+) == 10000 else { throw Problem("Percentages must total 100%.") }
                    shares = Cash.allocate(total,weights:values)
                } else {
                    guard values.reduce(0,+) == total else { throw Problem("Shares must match the total.") }
                    shares = values
                }
            case .items: break
            }
        }
        var paid: [String:Int] = [payer:total]
        if multiple {
            paid = [:]
            for p in m {
                let raw = payments[p] ?? ""
                guard let value = Cash.parse(raw.isEmpty ? "0" : raw,scale:scale) else { throw Problem("Check each contribution.") }
                paid[p] = value
            }
            guard paid.values.reduce(0,+) == total else { throw Problem("Contributions must match the bill total.") }
        }
        var snapshot = self
        snapshot.original = nil
        return Entry(title:title.clean.isEmpty ? category : title.clean,date:date,paid:paid,
                     owed:Dictionary(uniqueKeysWithValues:zip(m,shares)),group:group,source:snapshot)
    }
}
struct Problem: LocalizedError {
    let message: String
    init(_ message:String) { self.message = message }
    var errorDescription: String? { message }
}
struct Transfer: Identifiable {
    var from: String
    var to: String
    var value: Int
    var id: String { from + ":" + to }
}
func settle(_ balances: [String:Int]) -> [Transfer] {
    var result: [Transfer] = []
    var net = balances
    while let from = net.keys.sorted().min(by:{ net[$0,default:0] < net[$1,default:0] }),
          let to = net.keys.sorted().max(by:{ net[$0,default:0] < net[$1,default:0] }),
          let debit = net[from], let credit = net[to], debit < 0, credit > 0 {
        let amount = min(-debit,credit)
        result.append(Transfer(from:from,to:to,value:amount))
        net[from,default:0] += amount
        net[to,default:0] -= amount
    }
    return result
}
enum RecordKind: String,Codable { case expense, loan, payment }
struct Entry: Identifiable,Codable {
    var id = uid()
    var title: String
    var date: Date
    var paid: [String:Int]
    var owed: [String:Int]
    var group: String?
    var kind = RecordKind.expense
    var source: SplitDraft?
    var pending = false
    var disputed = false
    var removed = false
    var scheduled = false
    var total: Int { paid.values.reduce(0,+) }
    var active: Bool { !pending && !removed && !disputed }
    var balances: [String:Int] {
        var n = paid
        for (id,v) in owed { n[id,default:0] -= v }
        return n
    }
    var transfers: [Transfer] { settle(balances) }
    func touches(_ p:String) -> Bool { paid[p] != nil || owed[p] != nil }
}
struct Revision: Identifiable,Codable {
    var id = uid()
    var before: Entry
    var time = Date()
    var label: String
}
struct Due: Identifiable,Codable {
    var id = uid()
    var title: String
    var value: Int
    var date: Date
    var monthly = false
    var anchor = 0
    var paid: Date?
    var parent: String?
    var person: String?
    var incoming = false
    var reminder = false
    var linkedPayment: String?
    func following() -> Due? {
        guard monthly, person == nil else { return nil }
        let c = Calendar.current
        let target = anchor == 0 ? c.component(.day,from:date) : anchor
        guard let month = c.dateInterval(of:.month,for:date)?.end,
              let days = c.range(of:.day,in:.month,for:month),
              let next = c.date(byAdding:.day,value:min(target,days.count)-1,to:month) else { return nil }
        return Due(title:title,value:value,date:next,monthly:true,anchor:target,parent:id,reminder:reminder)
    }
}
struct Ledger: Codable {
    var people: [Person] = []
    var groups: [CircleGroup] = []
    var entries: [Entry] = []
    var changes: [Revision] = []
    var bills: [Due] = []
    var templates: [SplitDraft] = []
    var currency = "USD"
    var budget = 0
    var goal = ""
    var target = 0
    var saved = 0
    var settlementDay = 28
    var scale: Int { currency == "JPY" ? 0 : 2 }
    var available: [Person] { people.filter { !$0.archived } }
    var upcoming: [Due] {
        var left = direct
        let sorted = bills.filter { $0.paid == nil }.sorted { $0.date < $1.date }
        return sorted.compactMap { original -> Due? in
            guard let id = original.person else { return original }
            var due = original
            let net = left[id,default:0]
            due.value = min(due.value, due.incoming ? net : -net)
            guard due.value > 0 else { return nil }
            left[id] = net + (due.incoming ? -due.value : due.value)
            return due
        }
    }
    var recent: [Entry] { entries.filter { !$0.removed }.sorted { $0.date > $1.date } }
    func name(_ id:String) -> String { id == myself ? "You" : people.first { $0.id == id }?.name ?? "Guest" }
    func cash(_ n:Int) -> String {
        (Decimal(abs(n)) / Decimal(scale == 0 ? 1 : 100)).formatted(.currency(code:currency))
    }
    var direct: [String:Int] {
        var totals:[String:Int] = [:]
        for entry in entries where entry.active && entry.touches(myself) {
            for t in entry.transfers {
                if t.to == myself { totals[t.from,default:0] += t.value }
                if t.from == myself { totals[t.to,default:0] -= t.value }
            }
        }
        return totals
    }
    func balance(_ id:String) -> Int { direct[id,default:0] }
    func homeBlocks(for menu:MenuPreset) -> [HomeBlock] {
        guard direct.values.contains(where:{ $0 != 0 }) else { return menu.blocks }
        return [.people] + menu.blocks.filter { $0 != .people && ($0 != .bills || !bills.isEmpty) }
    }
    func pendingPayments(_ id:String) -> [Entry] {
        recent.filter { $0.kind == .payment && $0.pending && !$0.disputed && $0.touches(id) && $0.touches(myself) }
    }
    func availablePayment(_ person:String, net:Int) -> Int {
        let payer = net < 0 ? myself : person
        let held = pendingPayments(person).filter { $0.paid[payer] != nil && $0.total <= abs(net) }
            .reduce(0) { $0 + $1.total }
        return max(0,abs(net) - held)
    }

    // A single group can be inferred only when it accounts for the whole balance.
    func paymentGroup(_ id:String) -> String? {
        var totals:[String:Int] = [:]
        for entry in entries where entry.active && entry.touches(id) && entry.touches(myself) {
            for t in entry.transfers {
                if t.from == id && t.to == myself { totals[entry.group ?? "",default:0] += t.value }
                if t.from == myself && t.to == id { totals[entry.group ?? "",default:0] -= t.value }
            }
        }
        let open = totals.filter { $0.value != 0 }
        guard open.count == 1, let key = open.keys.first, !key.isEmpty,
              groups.contains(where: { $0.id == key && $0.members.contains(id) }) else { return nil }
        return key
    }

    func payment(person:String, amount:Int, fromMe:Bool, pending:Bool = false, group:String? = nil) throws -> Entry {
        let net = balance(person)
        guard person != myself, people.contains(where:{ $0.id == person }),
              amount > 0, amount <= Cash.limit, amount <= (fromMe ? -net : net) else {
            throw Problem("Check the payment amount and who paid. The balance may have changed.")
        }
        if let group, !groups.contains(where:{ $0.id == group && $0.members.contains(person) }) {
            throw Problem("Choose a group that includes this person.")
        }
        let payer = fromMe ? myself : person
        guard amount <= availablePayment(person,net:net) else {
            throw Problem("Part of this balance is awaiting confirmation. Review pending payments first.")
        }
        return Entry(title:"Payment",date:Date(),paid:[payer:amount],owed:[(fromMe ? person : myself):amount],
                     group:group,kind:.payment,pending:pending)
    }
    func suggested(group:String? = nil) -> [Transfer] {
        var net:[String:Int] = [:]
        for e in entries where e.active && (group == nil || e.group == group) {
            for (p,n) in e.balances { net[p,default:0] += n }
        }
        return settle(net)
    }
    func conflict(_ entry:Entry) -> Bool {
        entries.contains { $0.id != entry.id && !$0.removed && $0.kind == entry.kind &&
            Calendar.current.isDate($0.date,inSameDayAs:entry.date) && $0.total == entry.total &&
            $0.title.lowercased() == entry.title.lowercased() && $0.paid == entry.paid && $0.owed == entry.owed }
    }
    private func matchesSchedule(_ entry:Entry, due:Due) -> Bool {
        guard let person = due.person, due.paid != nil, due.linkedPayment == entry.id,
              entry.scheduled, entry.kind == .payment, entry.active else { return false }
        let payer = due.incoming ? person : myself
        let receiver = due.incoming ? myself : person
        return entry.paid == [payer:due.value] && entry.owed == [receiver:due.value]
    }
    func validateRestore() throws {
        let invalid = Problem("This backup contains inconsistent records.")
        let peopleIDs = Set(people.map(\.id))
        let valid = peopleIDs.union([myself])
        let groupIDs = Set(groups.map(\.id))
        let recordIDs = Set(entries.map(\.id))
        func bounded(_ n:Int) -> Bool { (0...Cash.limit).contains(n) }
        func reasonable(_ date:Date) -> Bool { abs(date.timeIntervalSince1970) < 10_000_000_000 }
        guard people.count <= 5000, entries.count <= 200000, bills.count <= 100000,
              ["USD","EUR","CAD","GBP","AUD","JPY"].contains(currency),
              [budget,target,saved].allSatisfy(bounded), (1...28).contains(settlementDay),
              peopleIDs.count == people.count, !peopleIDs.contains(myself),
              people.allSatisfy({ !$0.name.clean.isEmpty && (0...100).contains($0.percent) }),
              groups.count == groupIDs.count, recordIDs.count == entries.count,
              Set(bills.map(\.id)).count == bills.count, Set(templates.map(\.id)).count == templates.count,
              Set(changes.map(\.id)).count == changes.count else { throw invalid }
        for g in groups {
            let members = Set(g.members)
            guard members.count == g.members.count, members.isSubset(of:peopleIDs) else { throw invalid }
        }
        let scheduled = Dictionary(uniqueKeysWithValues:entries.filter { $0.scheduled && $0.active }.map { ($0.id,$0) })
        var linked = Set<String>()
        for due in bills {
            guard bounded(due.value), due.value > 0, reasonable(due.date), (0...31).contains(due.anchor),
                  (due.person.map { peopleIDs.contains($0) } ?? true) else { throw invalid }
            if let id = due.linkedPayment {
                guard linked.insert(id).inserted, let entry = scheduled[id],
                      matchesSchedule(entry,due:due) else { throw invalid }
            } else if due.paid != nil && due.person != nil { throw invalid }
        }
        guard linked.count == scheduled.count else { throw invalid }
        for entry in entries + changes.map(\.before) {
            guard reasonable(entry.date), Set(entry.paid.keys).isSubset(of:valid), Set(entry.owed.keys).isSubset(of:valid),
                  entry.paid.values.allSatisfy(bounded), entry.owed.values.allSatisfy(bounded),
                  bounded(entry.total), entry.total > 0, entry.total == entry.owed.values.reduce(0,+),
                  (entry.group.map { groupIDs.contains($0) } ?? true) else { throw invalid }
            if let source = entry.source {
                let check = try source.make(scale:scale)
                guard check.owed == entry.owed, check.paid == entry.paid else { throw invalid }
            }
        }
        for template in templates {
            guard Set(template.members).isSubset(of:valid) else { throw invalid }
            _ = try template.make(scale:scale)
        }
    }
    mutating func store(_ entry:Entry, action:String = "Edited") {
        if let i = entries.firstIndex(where:{ $0.id == entry.id }) {
            changes.append(Revision(before:entries[i],label:action))
            entries[i] = entry
        } else { entries.insert(entry,at:0) }
    }
    mutating func undoPayment(_ id:String) throws {
        guard var record = entries.first(where:{ $0.id == id }), record.kind == .payment,
              record.active, !record.scheduled else { throw Problem("Payment unavailable.") }
        record.removed = true
        store(record,action:"Undid payment")
    }
    mutating func updateStatus(_ id:String, action:String, _ change:(inout Entry)->Void) throws {
        guard var record = entries.first(where:{ $0.id == id }), !record.scheduled else {
            throw Problem("Record unavailable.")
        }
        let excluded = record.removed || record.disputed
        change(&record)
        if record.kind == .payment && excluded && !record.removed && !record.disputed {
            guard record.paid.count == 1, record.owed.count == 1,
                  let payer = record.paid.keys.first, let receiver = record.owed.keys.first,
                  payer != receiver, payer == myself || receiver == myself else {
                throw Problem("Payment unavailable.")
            }
            // Recheck today's balance, including payments already awaiting confirmation.
            _ = try payment(person:payer == myself ? receiver : payer,
                            amount:record.total,fromMe:payer == myself)
        }
        store(record,action:action)
    }
    mutating func confirmPayment(_ id:String) throws {
        guard var e = entries.first(where:{$0.id == id}), e.kind == .payment, e.pending,
              !e.removed, !e.disputed, e.paid.count == 1, e.owed.count == 1,
              let payer = e.paid.keys.first, let receiver = e.owed.keys.first,
              payer != receiver, payer == myself || receiver == myself,
              e.total > 0, e.owed[receiver] == e.total else { throw Problem("Payment unavailable.") }
        // A payment's balancing transfer runs in the opposite direction to the money.
        let maxPayment = payer == myself ? -balance(receiver) : balance(payer)
        guard e.total <= maxPayment else { throw Problem("Balance changed. Record the correct amount instead.") }
        e.pending = false
        store(e,action:"Confirmed")
    }
    mutating func mark(_ id:String) throws {
        guard let i = bills.firstIndex(where:{$0.id==id}) else { return }
        let b = bills[i]
        if b.paid != nil {
            guard !bills.contains(where: { $0.parent == id && $0.paid != nil }) else { throw Problem("Undo the newer payment first.") }
            if b.person != nil || b.linkedPayment != nil {
                guard let linked = b.linkedPayment, var entry = entries.first(where:{$0.id==linked}),
                      matchesSchedule(entry,due:b) else {
                    throw Problem("This bill no longer matches its payment. No records were changed.")
                }
                entry.removed = true
                store(entry,action:"Undid scheduled payment")
            }
            bills[i].paid = nil
            bills[i].linkedPayment = nil
            bills.removeAll { $0.parent == id }
        } else {
            if let p = b.person {
                guard let active = upcoming.first(where:{$0.id==id}) else {
                    throw Problem("The balance has changed. Adjust this scheduled amount before recording payment.")
                }
                var record = try payment(person:p,amount:active.value,fromMe:!b.incoming,group:paymentGroup(p))
                bills[i].value = active.value
                record.title = b.title
                record.scheduled = true
                bills[i].linkedPayment = record.id
                store(record)
            }
            bills[i].paid = Date()
            if let next = b.following() { bills.append(next) }
        }
    }
    static func dinnerExample() -> Ledger {
        var l = Ledger()
        l.people = ["Alex","Sarah","Mike"].map { Person(name:$0) }
        let group = CircleGroup(name:"Dinner",members:l.people.map(\.id))
        l.groups = [group]
        let bill = SplitDraft(title:"Dinner for four",members:[myself] + group.members,
                              payer:myself,amount:"120",group:group.id)
        if let entry = try? bill.make(scale:2) { l.store(entry) }
        return l
    }
    static func example() -> Ledger {
        var l = Ledger()
        let a = Person(name:"Maya Chen"), b = Person(name:"Alex Rivera",role:"Partner",percent:60), c = Person(name:"Jordan Park")
        l.people = [a,b,c]
        let home = CircleGroup(name:"Household",members:[b.id]), trip = CircleGroup(name:"Weekend trip",members:[a.id,b.id,c.id])
        l.groups = [home,trip]
        func date(_ n:Int) -> Date { Calendar.current.date(byAdding:.day,value:n,to:Date()) ?? Date() }
        for (p,title,value,who,group,cat,n) in [(a.id,"Cabin deposit",30000,myself,trip.id,"Travel",-6),
                                                (b.id,"Groceries",8500,b.id,home.id,"Groceries",-4),
                                                (c.id,"Concert tickets",13600,myself,"","Fun",-2)] {
            var draft = SplitDraft(title:title,members:[myself,p],payer:who,amount:Cash.input(value))
            draft.group = group.isEmpty ? nil : group
            draft.category = cat
            draft.date = date(n)
            if let e = try? draft.make(scale:2) { l.store(e) }
        }
        l.store(Entry(title:"Payment",date:date(-1),paid:[a.id:5000],owed:[myself:5000],group:trip.id,kind:.payment))
        l.bills = [Due(title:"Electricity",value:4800,date:date(1),monthly:true),
                   Due(title:"Gym membership",value:3500,date:date(4),monthly:true),
                   Due(title:"Cabin repayment",value:10000,date:date(6),person:a.id,incoming:true)]
        l.goal = "Japan trip"; l.saved = 180000; l.target = 300000; l.budget = 60000
        return l
    }
}
