import XCTest
@testable import StopwatchPlus

final class EngineTests:XCTestCase {
    let zero = Date(timeIntervalSinceReferenceDate:600000000)
    func at(_ t:Double)->Date { zero.addingTimeInterval(t) }
    func testPauseAndRestore() throws {
        var a = Session("A")
        a.toggle(zero)
        a.lap(at(2.5))
        a.toggle(at(4))
        let json = try JSONEncoder().encode(a)
        var b = try JSONDecoder().decode(Session.self,from:json)
        XCTAssertEqual(b.elapsed(at(20)),4)
        b.toggle(at(20))
        b.lap(at(23))
        XCTAssertEqual(b.splits[1].duration,4.5)
        XCTAssertEqual(b.best,2.5)
    }
    func testParallel() {
        var a = Session("A",[Phase("Run",20)])
        var b = Session("B",[Phase("Rest",10)])
        a.toggle(zero); b.toggle(zero); b.toggle(at(2))
        XCTAssertTrue(a.done(at(25)))
        XCTAssertEqual(b.position(at(25)).left,8)
    }
    func testRoundBoundary() {
        var s = Session("A",[Phase("Work",20),Phase("Rest",10)],8)
        s.toggle(zero)
        XCTAssertEqual(s.position(at(20)).index,1)
        XCTAssertEqual(s.position(at(30)).index,2)
        XCTAssertEqual(s.position(at(238)).left,2)
        XCTAssertTrue(s.done(at(240)))
    }
    func testChangeAndSkip() {
        var s = Session("A",[Phase("Work",20),Phase("Rest",10)],2)
        s.toggle(zero); s.adjust(60,at:at(12))
        XCTAssertEqual(s.position(at(12)).left,68)
        s.adjust(-15,at:at(13))
        XCTAssertEqual(s.position(at(13)).left,52)
        s.adjust(0,at:at(15),skip:true)
        XCTAssertEqual(s.position(at(15)).left,10)
        // 15 seconds elapsed, 10 seconds of rest and one 30-second round.
        XCTAssertEqual(s.total,55)
        s.reset()
        XCTAssertEqual(s.total,60)
    }
    func testFinalAlertAlwaysKept() {
        var a = Session("A",[Phase("A",5),Phase("B",2)],64)
        a.halfway = true; a.toggle(zero)
        XCTAssertEqual(a.cues(at(1),limit:3).last?.1,at(448))
        a.toggle(at(8))
        XCTAssertTrue(a.cues(at(20)).isEmpty)
        a.toggle(at(18))
        XCTAssertEqual(a.cues(at(18)).last?.1,at(458))
    }
    func testEventHistory() {
        let e = Session.event("Flight",now:zero,at:at(90))
        var l = Ledger()
        l.sessions = [e]
        XCTAssertTrue(l.reconcile(at(200)))
        XCTAssertFalse(l.reconcile(at(201)))
        XCTAssertEqual(l.history.count,1)
        XCTAssertEqual(l.history.first?.date,at(90))
    }
    func testCountAndUndo() {
        var c = Tally("Reps")
        c.set(-2); XCTAssertEqual(c.value,0)
        c.set(12); c.set(0); c.undo()
        XCTAssertEqual(c.value,12)
    }
    func testFormat() {
        XCTAssertEqual(display(at(72.59).timeIntervalSince(zero),fractions:true),"01:12.59")
        XCTAssertEqual(display(2.01),"00:03")
        XCTAssertEqual(display(3624.17,fractions:true),"01:00:24.17")
        XCTAssertEqual(display(86405),"1d 00:00:05")
    }

    func testManualSaveWithoutHistory() throws {
        var data = Ledger()
        data.remember = false
        var session = Session("Sprints")
        session.toggle(zero)
        session.lap(at(3))
        let copy = session.snapshot(at:at(7))
        data.keep(copy)
        session.reset()
        data.history.removeAll()
        let saved = try JSONDecoder().decode(Ledger.self,from:JSONEncoder().encode(data))
        XCTAssertEqual(saved.saved?.first?.duration,7)
        XCTAssertEqual(saved.saved?.first?.splits.first?.duration,3)
        XCTAssertTrue(saved.history.isEmpty)
    }
    func testSharedFinishAndCues() throws {
        var l = Ledger()
        let a = Session("Tea",[Phase("Steep",180)])
        let b = Session("Pasta",[Phase("Cook",600)])
        l.sessions = [a,b]
        XCTAssertFalse(l.coordinate([a.id,b.id],by:at(599),now:zero))
        XCTAssertTrue(l.sessions.allSatisfy { !$0.started })
        XCTAssertTrue(l.coordinate([a.id,b.id],by:at(600),now:zero))
        XCTAssertEqual(l.sessions[0].anchor,at(420))
        XCTAssertEqual(l.sessions[0].cues(zero).first?.1,at(420))
        XCTAssertTrue(l.sessions[0].waiting(at(400)))
        XCTAssertEqual(l.sessions[1].anchor,zero)
        XCTAssertEqual(l.sessions[0].position(at(510)).left,90)
        XCTAssertTrue(l.sessions.allSatisfy { $0.done(at(600)) })
        XCTAssertEqual(l.sessions[0].cues(zero).last?.1,at(600))
    }
    func testRejectBusyTimer() {
        var l = Ledger()
        l.sessions[2].toggle(zero)
        let ids = Set([l.sessions[2].id,l.sessions[3].id])
        XCTAssertFalse(l.coordinate(ids,by:at(5000),now:zero))
        XCTAssertFalse(l.sessions[3].started)
    }
    func testTimerSnapshot() {
        var timer = Session("Tea",[Phase("Steep",180)])
        timer.toggle(zero)
        timer.toggle(at(20))
        let record = timer.snapshot(at:at(40))
        XCTAssertEqual(record.duration,20)
        XCTAssertEqual(record.plan,180)
        XCTAssertEqual(timer.position(at(50)).left,160)
    }
    func testAlarmWeekdaysAndStorage() throws {
        var wake = Wake()
        XCTAssertEqual(wake.summary,"Once")
        wake.weekdays = Set(0...4)
        XCTAssertEqual(wake.summary,"Weekdays")
        var data = Ledger()
        data.alarms = [wake]
        let saved = try JSONDecoder().decode(Ledger.self,from:JSONEncoder().encode(data))
        XCTAssertEqual(saved.alarms?.first?.weekdays,Set(0...4))
    }
    func testPreviousLedgerDecodes() throws {
        let data = try JSONEncoder().encode(Ledger())
        let old = try JSONDecoder().decode(Ledger.self,from:data)
        XCTAssertNil(old.alarms)
        XCTAssertNil(old.saved)
    }
}
