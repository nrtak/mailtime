import XCTest
@testable import CalicoLedger

final class LedgerTests:XCTestCase {
    func testRestoringPaymentAfterReplacementDoesNotReverseDebt() throws {
        var book = Ledger.dinnerExample()
        let alex = book.people[0].id
        let first = try book.payment(person:alex,amount:3000,fromMe:false)
        book.store(first)
        try book.undoPayment(first.id)
        let second = try book.payment(person:alex,amount:3000,fromMe:false)
        book.store(second)
        XCTAssertThrowsError(try book.updateStatus(first.id,action:"Restored") { $0.removed = false })
        XCTAssertEqual(book.balance(alex),0)
        XCTAssertEqual(book.entries.first { $0.id == first.id }?.removed,true)
        try book.undoPayment(second.id)
        try book.updateStatus(first.id,action:"Restored") { $0.removed = false }
        XCTAssertEqual(book.balance(alex),0)
        try book.validateRestore()
    }

    func testResolvingDisputedPaymentRespectsPendingAmount() throws {
        var book = Ledger.example()
        let partner = book.people[1].id
        let payment = try book.payment(person:partner,amount:4000,fromMe:true)
        book.store(payment)
        try book.updateStatus(payment.id,action:"Review") { $0.disputed = true }
        let held = try book.payment(person:partner,amount:1000,fromMe:true,pending:true)
        book.store(held)
        XCTAssertEqual(book.availablePayment(partner,net:book.balance(partner)),3250)
        XCTAssertThrowsError(try book.updateStatus(payment.id,action:"Resolve") { $0.disputed = false })
        let rest = try book.payment(person:partner,amount:3250,fromMe:true)
        book.store(rest)
        try book.confirmPayment(held.id)
        XCTAssertEqual(book.balance(partner),0)
    }

    func testDinnerPaymentsUpdateHomeAndCanBeUndone() throws {
        var ledger = Ledger.dinnerExample()
        let alex = ledger.people[0].id
        XCTAssertEqual(ledger.balance(alex), 3000)
        XCTAssertEqual(ledger.direct.values.reduce(0,+), 9000)
        XCTAssertEqual(ledger.homeBlocks(for: .everyday).first, .people)
        let partial = try ledger.payment(person: alex, amount: 2000, fromMe: false, group: ledger.paymentGroup(alex))
        XCTAssertEqual(partial.group, ledger.groups.first?.id)
        ledger.store(partial)
        XCTAssertEqual(ledger.balance(alex), 1000)
        XCTAssertEqual(ledger.direct.values.reduce(0,+), 7000)
        XCTAssertThrowsError(try ledger.payment(person: alex, amount: 1001, fromMe: false))
        let rest = try ledger.payment(person: alex, amount: 1000, fromMe: false, group: ledger.paymentGroup(alex))
        ledger.store(rest)
        XCTAssertEqual(ledger.balance(alex), 0)
        XCTAssertEqual(ledger.direct.values.reduce(0,+), 6000)
        try ledger.undoPayment(rest.id)
        XCTAssertEqual(ledger.balance(alex), 1000)
        XCTAssertThrowsError(try ledger.undoPayment(rest.id))
        try ledger.validateRestore()
    }

    func testPendingOutgoingPaymentCountsOnlyOnceAfterConfirmation() throws {
        var ledger = Ledger.example()
        let partner = ledger.people[1].id
        XCTAssertEqual(ledger.balance(partner), -4250)
        XCTAssertThrowsError(try ledger.payment(person: partner, amount: 1250, fromMe: false))
        let item = try ledger.payment(person: partner, amount: 1250, fromMe: true,
                                      pending: true, group: ledger.paymentGroup(partner))
        ledger.store(item)
        XCTAssertEqual(ledger.balance(partner), -4250)
        XCTAssertThrowsError(try ledger.payment(person: partner, amount: 4250, fromMe: true))
        try ledger.confirmPayment(item.id)
        XCTAssertEqual(ledger.balance(partner), -3000)
        XCTAssertThrowsError(try ledger.confirmPayment(item.id))
        XCTAssertEqual(ledger.balance(partner), -3000)
    }

    func testMenuPresetsKeepAllTabsAndActionsAvailable() {
        for menu in MenuPreset.allCases {
            XCTAssertEqual(MenuPreset(rawValue: menu.rawValue), menu)
            XCTAssertEqual(menu.tabs.count, MainTab.allCases.count)
            XCTAssertEqual(Set(menu.tabs), Set(MainTab.allCases))
            XCTAssertEqual(menu.tabs.first, .home)
            XCTAssertEqual(menu.tabs.dropFirst(2).first, .add)
            XCTAssertEqual(Set(menu.blocks).count, 2)
            XCTAssertEqual(Set(menu.actions).count, 2)
            XCTAssertEqual(Array(menu.addOrder.prefix(2)), menu.actions)
            XCTAssertEqual(menu.addOrder.count, QuickAction.allCases.count)
            XCTAssertEqual(Set(menu.addOrder), Set(QuickAction.allCases))
        }
    }

    func testRounding() {
        XCTAssertEqual(Cash.allocate(10000,weights:[1,1,1]),[3334,3333,3333])
        for i in 1...2000 {
            let shares = Cash.allocate(i*101,weights:[i,0,i+1,i%2])
            XCTAssertEqual(shares.reduce(0,+),i*101)
            XCTAssertEqual(shares[1],0)
        }
        XCTAssertNil(Cash.parse("10.055"))
        XCTAssertNil(Cash.parse("1.50",scale:0))
        XCTAssertEqual(Cash.expression("4.90+2.30-1",scale:2),620)
        XCTAssertEqual(Cash.expression(" 4.90 + 2.30 − 1 ",scale:2),620)
        XCTAssertNil(Cash.expression("10 20",scale:2))
    }
    func testMixedPayers() throws {
        var d = SplitDraft(members:[myself,"a","b"],amount:"100",method:.percent)
        d.portions = [myself:"50","a":"35","b":"15"]
        d.multiple = true
        d.payments = [myself:"60","a":"40"]
        let bill = try d.make(scale:2)
        XCTAssertEqual(bill.balances,[myself:1000,"a":500,"b":-1500])
        XCTAssertEqual(bill.transfers.reduce(0) { $0+$1.value },1500)
        d.payments["a"] = "39"
        XCTAssertThrowsError(try d.make(scale:2))
        d.method = .exact
        d.portions["b"] = "14.99"
        XCTAssertThrowsError(try d.make(scale:2))
    }
    func testSharedReceipt() throws {
        var d = SplitDraft(members:[myself,"a","b"],method:.items)
        d.dishes = [Dish(name:"Salmon",price:"24",owners:[myself]),Dish(name:"Udon",price:"16",owners:["a"]),Dish(name:"Sushi",price:"32",owners:[])]
        d.tax = "6"; d.tip = "12"
        XCTAssertThrowsError(try d.make(scale:2))
        d.dishes[2].owners = ["b",myself]
        let e = try d.make(scale:2)
        XCTAssertEqual(e.owed,[myself:5000,"a":2000,"b":2000])
        XCTAssertEqual(e.total,9000)
    }
    func testPendingAndForecast() throws {
        var l = Ledger.example()
        let p = l.people[0].id
        let partial = Entry(title:"Payment",date:Date(),paid:[p:4000],owed:[myself:4000],kind:.payment,pending:true)
        let stale = Entry(title:"Payment",date:Date(),paid:[p:8000],owed:[myself:8000],kind:.payment,pending:true)
        l.store(partial);l.store(stale)
        XCTAssertEqual(l.balance(p),10000)
        try l.confirmPayment(partial.id)
        XCTAssertEqual(l.balance(p),6000)
        XCTAssertThrowsError(try l.confirmPayment(stale.id))
        let due = try XCTUnwrap(l.upcoming.first { $0.person == p })
        XCTAssertEqual(due.value,6000)
        try l.mark(due.id)
        XCTAssertEqual(l.balance(p),0)
        XCTAssertFalse(l.upcoming.contains { $0.person == p })
        try l.mark(due.id)
        XCTAssertEqual(l.balance(p),6000)
    }
    func testRecurrenceAndUndo() throws {
        let c = Calendar.current
        let jan = try XCTUnwrap(c.date(from:DateComponents(year:2028,month:1,day:31)))
        let due = Due(title:"Rent",value:40000,date:jan,monthly:true)
        let feb = try XCTUnwrap(due.following())
        XCTAssertEqual(c.component(.day,from:feb.date),29)
        let march = try XCTUnwrap(feb.following())
        XCTAssertEqual(c.component(.day,from:march.date),31)
        var l = Ledger()
        l.bills = [due]
        try l.mark(due.id)
        let next = try XCTUnwrap(l.upcoming.first)
        try l.mark(next.id)
        XCTAssertThrowsError(try l.mark(due.id))
        try l.mark(next.id);try l.mark(due.id)
        XCTAssertEqual(l.bills.count,1)
        XCTAssertNil(l.bills.first?.paid)
    }
    func testRoundTrip() throws {
        let l = Ledger.example()
        let data = try JSONEncoder().encode(l)
        let decoded = try JSONDecoder().decode(Ledger.self,from:data)
        try decoded.validateRestore()
        XCTAssertEqual(decoded.direct,l.direct)
        XCTAssertEqual(decoded.suggested().map(\.value),l.suggested().map(\.value))
    }
    func testScheduledUndoCannotRemoveAnUnrelatedExpense() throws {
        var book = Ledger.example()
        let due = try XCTUnwrap(book.bills.firstIndex { $0.person != nil })
        let expense = try XCTUnwrap(book.entries.first { $0.kind == .expense })
        let id = book.bills[due].id
        try book.mark(id)
        try book.validateRestore()
        let balance = book.direct
        book.bills[due].linkedPayment = expense.id
        XCTAssertThrowsError(try book.validateRestore())
        XCTAssertThrowsError(try book.mark(id))
        XCTAssertEqual(book.direct,balance)
        XCTAssertEqual(book.entries.first { $0.id == expense.id }?.active,true)
    }

    func testBadBackups() {
        var l = Ledger.example()
        l.people.append(l.people[0])
        XCTAssertThrowsError(try l.validateRestore())
        l = Ledger.example()
        l.entries[0].paid = [myself:1]
        XCTAssertThrowsError(try l.validateRestore())
    }
}
