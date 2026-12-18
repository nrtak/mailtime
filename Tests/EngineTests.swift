import XCTest
@testable import StopwatchPlus

final class EngineTests:XCTestCase {
    func testTimeConfirmationAcrossMidnightAndNoon() throws {
        var cal = Calendar(identifier:.gregorian)
        cal.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT:0))
        let now = try XCTUnwrap(cal.date(from:DateComponents(year:2026,month:12,day:14,hour:23,minute:50,second:34)))
        var timer = Session("Focus",[Phase("Focus",1500)])
        timer.toggle(now)
        let end = try XCTUnwrap(timer.finishTime(at:now))
        let notice = RingConfirmation(source:timer.id,page:.timers,date:end,title:"Timer ends")
        XCTAssertEqual(notice.message(at:now,use24:false,calendar:cal),"Timer ends tomorrow at 12:15:34 AM")
        XCTAssertEqual(notice.message(at:now,use24:true,calendar:cal),"Timer ends tomorrow at 00:15:34")
        let midnight = cal.startOfDay(for:end)
        let alarm = RingConfirmation(source:UUID(),page:.alarms,date:midnight,title:"Alarm rings")
        XCTAssertEqual(alarm.message(at:now,use24:false,calendar:cal),"Alarm rings tomorrow at 12:00 AM")
        let noon = RingConfirmation(source:UUID(),page:.alarms,date:midnight.addingTimeInterval(43200),title:"Alarm rings")
        XCTAssertEqual(noon.message(at:midnight,use24:false,calendar:cal),"Alarm rings today at 12:00 PM")
    }

    func testSkyBlueDefaultAndSavedAccents() {
        XCTAssertEqual(CalicoColors.named(nil).name, "Sky Blue")
        XCTAssertEqual(CalicoColors.named("Light Blue").name, "Sky Blue")
        XCTAssertEqual(CalicoColors.named("Unknown").name, "Sky Blue")
        XCTAssertEqual(CalicoColors.named("Green").name, "Green")
        XCTAssertEqual(Set(CalicoColors.options.map(\.name)).count, 8)
        for option in CalicoColors.options {
            XCTAssertEqual(CalicoColors.named(option.name).name, option.name)
        }
    }

    let zero = Date(timeIntervalSinceReferenceDate:600000000)
    func at(_ t:Double)->Date { zero.addingTimeInterval(t) }
    func testProgressAndEndTimeFollowPauseAndResume() {
        var timer = Session("Tea",[Phase("Steep",180)])
        timer.toggle(zero)
        XCTAssertEqual(timer.progress(at:at(45)),0.25)
        XCTAssertEqual(timer.finishTime(at:at(45)),at(180))
        timer.toggle(at(45))
        XCTAssertEqual(timer.progress(at:at(100)),0.25)
        XCTAssertNil(timer.finishTime(at:at(100)))
        timer.toggle(at(120))
        XCTAssertEqual(timer.finishTime(at:at(125)),at(255))
        XCTAssertEqual(timer.progress(at:at(260)),1)
        XCTAssertNil(timer.finishTime(at:at(260)))
    }
    func testWakeCountdownAndWeekends() {
        var wake = Wake()
        wake.weekdays = [5,6]
        XCTAssertEqual(wake.summary,"Weekends")
        XCTAssertEqual(Wake.countdown(to:at(3600),from:zero),"1h")
        XCTAssertEqual(Wake.countdown(to:at(3601),from:zero),"1h 1m")
        XCTAssertEqual(Wake.countdown(to:at(59),from:zero),"1m")
    }
    func testWakeUsesStandardTones() throws {
        XCTAssertEqual(WakeSound.allCases.map(\.rawValue),["System","Classic","Chime","Pulse","Bell","Sunrise"])
        var plan = SleepPlan()
        var alarm = Wake()
        XCTAssertEqual(plan.sound,.system)
        XCTAssertEqual(alarm.alarmSound,.system)
        XCTAssertNil(plan.filename)
        for sound in WakeSound.allCases {
            plan.sound = sound
            alarm.sound = sound
            let restored = try JSONDecoder().decode(Wake.self,from:JSONEncoder().encode(alarm))
            XCTAssertEqual(restored.alarmSound,sound)
            let sleep = try JSONDecoder().decode(SleepPlan.self,from:JSONEncoder().encode(plan))
            XCTAssertEqual(sleep.sound,sound)
            XCTAssertEqual(plan.filename,restored.alarmSound.filename)
            if sound == .system { XCTAssertNil(plan.filename) }
            else {
                XCTAssertEqual(plan.filename,"Alarm" + sound.rawValue + ".wav")
                XCTAssertNotNil(Bundle.main.url(forResource:try XCTUnwrap(plan.filename),withExtension:nil))
            }
        }
    }
    func testLegacySleepSoundsKeepAlarmIdentityAndSchedule() throws {
        for enabled in [true,false] {
            var plan = SleepPlan()
            plan.wake.enabled = enabled
            plan.wake.hour = 6
            plan.wake.minute = 35
            var json = try XCTUnwrap(JSONSerialization.jsonObject(with:JSONEncoder().encode(plan)) as? [String:Any])
            for old in ["Ocean Waves","Jungle Dawn","Forest Birds","Soft Rain","Beach","System"] {
                json["sound"] = old
                let decoded = try JSONDecoder().decode(SleepPlan.self,from:JSONSerialization.data(withJSONObject:json))
                XCTAssertEqual(decoded.sound,.system)
                XCTAssertEqual(decoded.wake.id,plan.wake.id)
                XCTAssertEqual(decoded.wake.hour,6)
                XCTAssertEqual(decoded.wake.minute,35)
                XCTAssertEqual(decoded.wake.enabled,enabled)
                XCTAssertEqual(decoded.needsSoundUpdate == true,enabled && old != "System")
            }
        }
    }
    func testSleepIsSeparateAndOneShot() {
        var ledger = Ledger()
        var plan = SleepPlan()
        XCTAssertEqual(plan.wake.hour,7)
        XCTAssertFalse(plan.wake.enabled)
        XCTAssertTrue(plan.wake.weekdays.isEmpty)
        let normal = Wake()
        ledger.alarms = [normal]
        plan.wake.enabled = true
        ledger.sleepPlan = plan
        XCTAssertEqual(ledger.allAlarms.count,2)
        XCTAssertEqual(ledger.alarms?.first?.id,normal.id)
        XCTAssertNotEqual(plan.wake.id,normal.id)
        XCTAssertNotNil(plan.wake.next(zero))
        ledger.sleepPlan?.wake.enabled = false
        XCTAssertNil(ledger.sleepPlan?.wake.next(zero))
        XCTAssertEqual(ledger.alarms?.first?.enabled,true)
    }
    func testRepeatUsesMostRecentFinishWithoutHistory() {
        var ledger = Ledger()
        ledger.remember = false
        var short = Session("Short",[Phase("Brew",60)])
        var long = Session("Long",[Phase("Focus",60),Phase("Rest",30)],2)
        short.toggle(zero)
        long.toggle(zero)
        ledger.sessions = [long,short]
        XCTAssertTrue(ledger.reconcile(at(220)))
        XCTAssertEqual(ledger.lastTimer?.name,"Long")
        XCTAssertEqual(ledger.lastTimer?.total,180)
        XCTAssertEqual(ledger.lastTimer?.started,false)
        XCTAssertTrue(ledger.history.isEmpty)
    }
    func testCounterHighRestoresWithUndo() {
        var tally = Tally("Study")
        tally.set(5)
        tally.set(10)
        tally.undo()
        XCTAssertEqual(tally.highWater,5)
        tally.set(0)
        XCTAssertEqual(tally.highWater,5)
    }
    func testNoOpAtCounterLimitsPreservesUndo() {
        var tally = Tally("Reps")
        tally.set(8); tally.set(0); tally.set(-1); tally.undo()
        XCTAssertEqual(tally.value,8)
        tally.set(999999999); tally.set(1000000000); tally.undo()
        XCTAssertEqual(tally.value,8)
    }
    func testPausedSkipArchivesOnceAtCompletion() {
        var ledger = Ledger()
        var timer = Session("Intervals",[Phase("A",3),Phase("B",7)])
        timer.toggle(zero); timer.toggle(at(4.25))
        timer.adjust(0,at:at(20),skip:true)
        ledger.sessions = [timer]
        XCTAssertTrue(ledger.reconcile(at(20)))
        XCTAssertFalse(ledger.reconcile(at(21)))
        XCTAssertEqual(ledger.history.first?.date,at(20))
        XCTAssertEqual(ledger.history.first?.duration,4.25)
    }
    func testBudgetFinalSkipLeavesSharedFinish() {
        var timer = Session("Quick",[Phase("A",5),Phase("B",10)])
        timer.cohort = UUID(); timer.budget = true
        timer.toggle(zero); timer.adjust(0,at:at(2.125),skip:true)
        XCTAssertEqual(timer.total,15)
        XCTAssertNotNil(timer.cohort)
        XCTAssertEqual(timer.position(at(2.125)).index,1)
        timer.adjust(0,at:at(4.5),skip:true)
        XCTAssertTrue(timer.done(at(4.5)))
        XCTAssertNil(timer.cohort)
    }
    func testNamedQuickEntry() {
        let examples = [("12m","",720),("Tea 3m","Tea",180),("1h 15m","",4500),("Laundry 1h30m","Laundry",5400),("1530","",930),("Tea 2 45S","Tea 2",45)]
        for (input,name,seconds) in examples {
            XCTAssertEqual(QuickEntry(input)?.seconds,seconds,input)
            XCTAssertEqual(QuickEntry(input)?.name,name,input)
        }
        for input in ["","Tea","0s","60","2m 1h","100h","-3m","3.5m"] { XCTAssertNil(QuickEntry(input),input) }
    }
    func testCancelBeforeScheduledStartHasNoHistory() {
        var ledger = Ledger()
        var future = Session("Vegetables",[Phase("Steam",600)])
        future.anchor = at(3600)
        XCTAssertEqual(future.cues(zero).first?.0,"Start Vegetables now")
        ledger.archive(future,at:zero)
        XCTAssertTrue(ledger.history.isEmpty)
    }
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
    func testPhaseAndHalfwayAtSameTimeGiveOneCue() {
        var timer = Session("Intervals",[Phase("Run",30),Phase("Rest",30)])
        timer.halfway = true
        timer.toggle(zero)
        let cues = timer.cues(at(1))
        XCTAssertEqual(cues.map { $0.1 },[at(30),at(60)])
        XCTAssertTrue(cues.first?.0.hasPrefix("Rest") == true)
        XCTAssertEqual(cues.last?.0,"Finished")
        timer.toggle(at(10))
        XCTAssertTrue(timer.cues(at(20)).isEmpty)
        timer.toggle(at(25))
        XCTAssertEqual(timer.cues(at(25)).map { $0.1 },[at(45),at(75)])
    }
    func testHalfwayKeptBetweenPhases() {
        var timer = Session("Intervals",[Phase("Run",40),Phase("Rest",20)])
        timer.halfway = true
        timer.toggle(zero)
        XCTAssertEqual(timer.cues(at(1)).map { $0.1 },[at(30),at(40),at(60)])
        XCTAssertEqual(timer.cues(at(30)).map { $0.1 },[at(40),at(60)])
        XCTAssertTrue(timer.cues(at(60)).isEmpty)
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
    func testConsolidatingStopwatches() {
        var l = Ledger()
        var first = Session("Main"), second = Session("Training")
        first.toggle(zero)
        first.lap(at(2))
        first.toggle(at(4))
        second.toggle(at(5))
        l.sessions = [first,second,Session("Timer",[Phase("Tea",60)])]
        l.consolidateWatches(at:at(10))
        l.consolidateWatches(at:at(11))
        XCTAssertEqual(l.sessions.count,2)
        XCTAssertEqual(l.sessions.first?.id,second.id)
        XCTAssertEqual(l.saved?.count,1)
        XCTAssertEqual(l.saved?.first?.splits.count,1)
        XCTAssertEqual(l.saved?.first?.duration,4)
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


extension EngineTests {
    func testQuickDigits() {
        XCTAssertEqual(quickSeconds("1530"),930)
        XCTAssertEqual(quickSeconds("123456"),45296)
        for bad in ["60","006000","0000","","-12","1234567"] { XCTAssertNil(quickSeconds(bad)) }
    }
    func testBudgetAndBreaks() {
        var s = Session("Plan",[Phase("A",60),Phase("B",40)],2)
        s.rest = 10
        XCTAssertEqual(s.count,5)
        XCTAssertEqual(s.total,210)
        XCTAssertEqual(s.phase(2).name,"Break")
        s.budget = true
        s.toggle(zero)
        s.adjust(0,at:at(20),skip:true)
        XCTAssertEqual(s.position(at(20)).index,1)
        XCTAssertEqual(s.length(1),50)
        XCTAssertEqual(s.total,210)
    }
    func testGroupShiftAndStart() throws {
        var data = Ledger()
        data.sessions = [Session("A",[Phase("A",60)]),Session("B",[Phase("B",120)])]
        let ids = Set(data.sessions.map(\.id))
        XCTAssertTrue(data.coordinate(ids,by:at(120),now:zero))
        let group = try XCTUnwrap(data.sessions.first?.cohort)
        XCTAssertFalse(data.shift(group,by:-70,now:at(5)))
        XCTAssertEqual(data.sessions[0].anchor,at(60))
        XCTAssertTrue(data.shift(group,by:30,now:at(10)))
        let finishes = try data.sessions.map { session in
            try XCTUnwrap(session.cues(at(10)).first { $0.0 == "Finished" }?.1)
        }
        XCTAssertEqual(finishes,[at(150),at(150)])
        for i in data.sessions.indices { data.sessions[i].reset() }
        XCTAssertTrue(data.coordinate(ids,by:zero,now:zero,together:true))
        XCTAssertEqual(data.sessions.map(\.anchor),[zero,zero])
    }
    func testCSV() {
        let entry = Record(name:"=bad,\"x\"",date:zero,duration:1,action:"Timer",splits:[])
        XCTAssertTrue(Record.csv([entry]).contains("\"'=bad,\"\"x\"\"\""))
    }
}



extension EngineTests {
    func testClockUsesLocalComponents() throws {
        var local = Calendar(identifier:.gregorian)
        local.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT:19800))
        XCTAssertEqual(dialSeconds(Date(timeIntervalSince1970:7),calendar:local),19807)
    }
    func testNextWeeklyAlarm() throws {
        var utc = Calendar(identifier:.gregorian)
        utc.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT:0))
        let monday = try XCTUnwrap(utc.date(from:DateComponents(year:2026,month:12,day:7,hour:7,minute:0)))
        var wake = Wake()
        wake.weekdays = [0]
        XCTAssertEqual(wake.next(monday,calendar:utc),monday.addingTimeInterval(7*86400))
        wake.enabled = false
        XCTAssertNil(wake.next(monday,calendar:utc))
    }
}

extension EngineTests {
    func testHistoryRetentionUsesActualFinishDates() {
        var ledger = Ledger()
        ledger.history = (0..<300).map { i in
            Record(name:"Run",date:at(Double(400-i)),duration:1,action:"Stopwatch",splits:[])
        }
        var older = Session("Old",[Phase("Timer",20)])
        older.toggle(zero)
        var newer = Session("New",[Phase("Timer",420)])
        newer.toggle(zero)
        ledger.sessions = [newer,older]
        XCTAssertTrue(ledger.reconcile(at(500)))
        XCTAssertEqual(ledger.history.first?.name,"New")
        XCTAssertEqual(ledger.history.last?.date,at(102))
        XCTAssertEqual(ledger.history.count,300)
        XCTAssertFalse(ledger.reconcile(at(501)))
    }

    func testResetTracksItsOwnRecord() {
        var ledger = Ledger()
        var watch = Session("Stopwatch")
        watch.toggle(zero)
        let recent = ledger.archive(watch,at:at(90))
        let older = ledger.archive(watch,at:at(20))
        XCTAssertEqual(ledger.history.first?.id,recent)
        XCTAssertEqual(ledger.history.last?.id,older)
        XCTAssertNotEqual(recent,older)
        ledger.remember = false
        XCTAssertNil(ledger.archive(watch,at:at(120)))
    }

    func testSavedNameMergeKeepsLatestEditAndNotes() throws {
        var local = Record(name:"Run",date:zero,duration:42,action:"Stopwatch",splits:[])
        local.notes = "First lap"
        var remote = try JSONDecoder().decode(Record.self,from:JSONEncoder().encode(local))
        XCTAssertNil(remote.renamedAt)
        remote.name = "Morning"
        remote.notes = nil
        remote.renamedAt = at(20)
        local.mergeName(from:remote)
        XCTAssertEqual(local.name,"Morning")
        XCTAssertEqual(local.notes,"First lap")
        remote.name = "Old"
        remote.renamedAt = at(5)
        local.mergeName(from:remote)
        XCTAssertEqual(local.name,"Morning")
        remote.id = UUID()
        remote.renamedAt = at(50)
        local.mergeName(from:remote)
        XCTAssertEqual(local.name,"Morning")
    }

    func testCounterResetUndoDoesNotRemoveUnrelatedHistory() {
        var ledger = Ledger()
        let id = ledger.counters[0].id
        ledger.counters[0].set(999999999)
        ledger.resetCount(id,at:zero)
        var watch = Session("Stopwatch")
        watch.toggle(zero)
        ledger.archive(watch,at:at(2))
        ledger.undoCount(id)
        XCTAssertEqual(ledger.counters[0].value,999999999)
        XCTAssertEqual(ledger.history.map { $0.action },["Stopwatch"])
    }

    func testClockTextAtNoonAndMidnight() throws {
        let zone = try XCTUnwrap(TimeZone(secondsFromGMT:0))
        let midnight = Date(timeIntervalSince1970:0)
        XCTAssertEqual(clockText(midnight,zone,false),"12:00 AM")
        XCTAssertEqual(clockText(midnight.addingTimeInterval(43200),zone,false),"12:00 PM")
        XCTAssertEqual(clockText(midnight,zone,true),"00:00")
    }
}

extension EngineTests {
    func testAppPrivacyResources() throws {
        let app = Bundle.main
        XCTAssertNil(app.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription"))
        let usage = try XCTUnwrap(app.object(forInfoDictionaryKey: "NSAlarmKitUsageDescription") as? String)
        XCTAssertFalse(usage.isEmpty)
        let url = try XCTUnwrap(app.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), options: [], format: nil)
        let info = try XCTUnwrap(plist as? [String: Any])
        XCTAssertEqual(info["NSPrivacyTracking"] as? Bool, false)
        let entries = try XCTUnwrap(info["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let defaults = try XCTUnwrap(entries.first {
            ($0["NSPrivacyAccessedAPIType"] as? String) == "NSPrivacyAccessedAPICategoryUserDefaults"
        })
        let reasons = try XCTUnwrap(defaults["NSPrivacyAccessedAPITypeReasons"] as? [String])
        XCTAssertTrue(reasons.contains("CA92.1"))
    }

    func testSundayWakeKeepsLocalHourAcrossDaylightSavingChanges() throws {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        var wake = Wake()
        wake.weekdays = [6]
        wake.hour = 7
        wake.minute = 15
        for (month, day, hours) in [(3, 7, 23), (10, 31, 25)] {
            let start = try XCTUnwrap(local.date(from: DateComponents(year: 2026, month: month, day: day, hour: 7, minute: 15)))
            let next = try XCTUnwrap(wake.next(start, calendar: local))
            XCTAssertEqual(next.timeIntervalSince(start), Double(hours * 3600))
            XCTAssertEqual(local.component(.hour, from: next), 7)
            XCTAssertEqual(local.component(.minute, from: next), 15)
        }
    }

    func testTimerSurvivesOvernightReloadWithOneFinishCue() throws {
        var timer = Session("Overnight", [Phase("Rest", 8 * 3600)])
        timer.toggle(zero)
        let restored = try JSONDecoder().decode(Session.self, from: JSONEncoder().encode(timer))
        let before = at(8 * 3600 - 1)
        let end = at(8 * 3600)
        XCTAssertEqual(restored.id, timer.id)
        XCTAssertEqual(restored.finishTime(at: before), end)
        XCTAssertEqual(restored.cues(before).map { $0.1 }, [end])
        XCTAssertTrue(restored.done(end))
        XCTAssertTrue(restored.cues(end).isEmpty)
    }

    func testReloadKeepsSavedCopySeparateFromHistory() throws {
        var ledger = Ledger()
        let record = Record(name: "Morning", date: zero, duration: 60, action: "Stopwatch", splits: [])
        ledger.history = [record]
        ledger.keep(record)
        let restored = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        let saved = try XCTUnwrap(restored.saved?.first)
        XCTAssertEqual(saved.name, record.name)
        XCTAssertEqual(saved.id, ledger.saved?.first?.id)
        XCTAssertNotEqual(saved.id, record.id)
        XCTAssertEqual(restored.history.map { $0.id }, [record.id])
    }
}

extension EngineTests {
    func testComparisonUsesOneInstantAndKeepsClockLive() throws {
        let reference = Date(timeIntervalSince1970: 0)
        let time = ClockComparison(reference: reference, hours: 5.5)
        let tokyo = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let honolulu = try XCTUnwrap(TimeZone(identifier: "Pacific/Honolulu"))
        let india = try XCTUnwrap(TimeZone(identifier: "Asia/Kolkata"))
        XCTAssertEqual(time.reference, reference)
        XCTAssertEqual(clockText(time.selected, tokyo, true), "14:30")
        XCTAssertEqual(clockText(time.selected, honolulu, false), "7:30 PM")
        XCTAssertEqual(clockText(time.selected, india, true), "11:00")
    }

    func testComparisonDateLabelsAcrossMidnightAndReset() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let midnight = Date(timeIntervalSince1970: 0)
        let earlier = ClockComparison(reference: midnight, hours: -0.5)
        XCTAssertEqual(earlier.localLabel(calendar: utc), "Yesterday")
        let today = ClockComparison(reference: midnight, hours: 12)
        XCTAssertEqual(today.localLabel(calendar: utc), "Today")
        let evening = midnight.addingTimeInterval(23.5 * 3600)
        let later = ClockComparison(reference: evening, hours: 0.5)
        XCTAssertEqual(later.localLabel(calendar: utc), "Tomorrow")
        let live = ClockComparison(reference: evening.addingTimeInterval(60), hours: 0)
        XCTAssertEqual(live.selected, live.reference)
        XCTAssertEqual(live.localLabel(calendar: utc), "Your time")
    }

    func testComparisonCityDayUsesLocalToday() throws {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let reference = Date(timeIntervalSince1970: 0)
        let west = try XCTUnwrap(TimeZone(secondsFromGMT: -10 * 3600))
        let east = try XCTUnwrap(TimeZone(secondsFromGMT: 14 * 3600))
        let early = ClockComparison(reference: reference, hours: 2)
        let late = ClockComparison(reference: reference, hours: 12)
        XCTAssertTrue(cityDay(early.selected, west, relativeTo: reference, calendar: local).hasPrefix("Yesterday"))
        XCTAssertTrue(cityDay(late.selected, east, relativeTo: reference, calendar: local).hasPrefix("Tomorrow"))
        XCTAssertFalse(cityDay(late.selected, west, relativeTo: reference, calendar: local).hasPrefix("Yesterday"))
    }
}

extension EngineTests {
    func testComparisonPromptAndDirection() throws {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let noon = Date(timeIntervalSince1970: 43200)
        for (hours, expected) in [(0.0, "Slide to adjust"), (4, "4h ahead"), (-1, "1h behind"),
                                  (0.5, "30m ahead"), (-2.5, "2\u{00BD}h behind"),
                                  (12, "Tomorrow")] {
            let comparison = ClockComparison(reference: noon, hours: hours)
            XCTAssertEqual(comparison.comparisonCue(calendar: utc), expected)
        }
        let midnight = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(ClockComparison(reference: midnight, hours: -0.5).comparisonCue(calendar: utc), "Yesterday")
    }

    func testBackToNowRestoresComparisonPrompt() {
        var session = ClockComparisonSession()
        session.select(4)
        session.reset()
        XCTAssertEqual(session.hours, 0)
        XCTAssertNil(session.deadline)
        XCTAssertEqual(ClockComparison(reference: Date(), hours: session.hours).comparisonCue(), "Slide to adjust")
    }

    func testComparisonExpiresOnlyAfterTwoIdleMinutes() {
        var session = ClockComparisonSession()
        let start = ContinuousClock().now
        session.select(4, at: start)
        session.expireIfNeeded(at: start.advanced(by: .seconds(119)))
        XCTAssertEqual(session.hours, 4)
        session.select(-2, at: start.advanced(by: .seconds(119)))
        session.expireIfNeeded(at: start.advanced(by: .seconds(120)))
        XCTAssertEqual(session.hours, -2)
        session.expireIfNeeded(at: start.advanced(by: .seconds(239)))
        XCTAssertEqual(session.hours, 0)
        XCTAssertNil(session.deadline)
    }

    func testComparisonWaitsForSliderAndScrollingToFinish() {
        var session = ClockComparisonSession()
        let start = ContinuousClock().now
        session.setSliding(true, at: start)
        session.select(3.5, at: start)
        session.expireIfNeeded(at: start.advanced(by: .seconds(160)))
        XCTAssertEqual(session.hours, 3.5)
        session.setSliding(false, at: start.advanced(by: .seconds(161)))
        session.setScrolling(true, at: start.advanced(by: .seconds(200)))
        session.expireIfNeeded(at: start.advanced(by: .seconds(400)))
        XCTAssertEqual(session.hours, 3.5)
        session.setScrolling(false, at: start.advanced(by: .seconds(410)))
        session.expireIfNeeded(at: start.advanced(by: .seconds(529)))
        XCTAssertEqual(session.hours, 3.5)
        session.expireIfNeeded(at: start.advanced(by: .seconds(530)))
        XCTAssertEqual(session.hours, 0)
    }
}
