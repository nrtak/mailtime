import SwiftUI

struct Timers: View {
    @EnvironmentObject var store: Store
    @Binding var sheet: Sheet?
    @Binding var folder: String
    @Binding var focused: UUID?

    var body: some View {
        let all = store.data.sessions.filter { !$0.stopwatch }
        let folders = Set(all.map(\.folder)).subtracting(["All",""]).sorted()
        let list = all.filter { folder == "All" || !folders.contains(folder) || $0.folder == folder }
        VStack(spacing:16) {
            if let current = list.first(where: { $0.id == focused }) ?? list.first {
                TimerHero(timer:current)
                if current.started && !current.waiting(Date()) { SaveButton(session:current,sheet:$sheet) }
            }
            HStack {
                Text("My timers").font(.title2.bold()).tracking(-0.6)
                Spacer()
                Button {
                    sheet = .session(Session("",[Phase("Timer",300)]))
                } label: {
                    Label("New timer",systemImage:"plus").font(.subheadline.bold()).frame(minHeight:44)
                }.foregroundStyle(sea)
            }.padding(.top,6)
            if let first = list.first {
                VStack(spacing:0) {
                    ForEach(list) { timer in
                        if timer.id != first.id { Divider() }
                        TimerRow(timer:timer,selected:timer.id == (list.first(where:{$0.id == focused}) ?? first).id,
                                 select:{ focused = timer.id }, edit:{ sheet = .session($0) })
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius:18))
                .overlay(RoundedRectangle(cornerRadius:18).stroke(ruleColor))
            }
            Button { sheet = .together } label: {
                Label("Finish Together",systemImage:"clock.badge.checkmark")
                    .font(.headline).frame(maxWidth:.infinity,minHeight:48)
                    .background(milk,in:RoundedRectangle(cornerRadius:16))
            }.foregroundStyle(sea)
            HStack {
                Menu {
                    ForEach(["All"] + folders,id:\.self) { name in
                        Button(name) { folder = name }
                    }
                } label: {
                    Label(folders.contains(folder) ? folder:"Folders",systemImage:"folder")
                        .font(.subheadline.weight(.medium)).frame(minHeight:44)
                }
                Spacer()
                Menu {
                    ForEach([1,5,10,15],id:\.self) { n in
                        Button("\(n) min") {
                            var t = Session("\(n) min",[Phase("Quick",n*60)])
                            t.toggle(Date())
                            folder = "All"
                            focused = t.id
                            store.save(t)
                        }
                    }
                } label: { Label("Quick start",systemImage:"bolt").font(.subheadline.bold()).frame(minHeight:44) }
            }.foregroundStyle(sea)
        }
    }
}

private struct TimerHero: View {
    @EnvironmentObject var store:Store
    let timer: Session
    var body:some View {
        TimelineView(.periodic(from:.now,by:0.25)) { tick in
            let now = tick.date
            let pos = timer.position(now)
            let done = timer.done(now) || pos.index >= timer.count
            let event = timer.deadline != nil
            let routine = timer.count > 1
            let progress = (timer.total-timer.elapsed(now))/max(0.001,timer.total)
            let overtime = done && timer.overtime
            let shown = overtime ? floor(timer.elapsed(now)-timer.total) : (timer.started ? pos.left:timer.total)
            let waiting = timer.waiting(now)
            let status = waiting ? "SCHEDULED":done ? "FINISHED":timer.active ? "RUNNING":timer.started ? "PAUSED":"READY"
            VStack(alignment:.leading,spacing:18) {
                HStack(spacing:7) {
                    Circle().fill(orange).frame(width:8,height:8)
                    Text(event ? "EVENT":routine ? "INTERVALS":"COUNTDOWN")
                    Spacer()
                    Text(status).opacity(0.8)
                }.font(.caption.bold()).tracking(0.9).foregroundStyle(.white.opacity(0.91))
                HStack(spacing:8) {
                    VStack(alignment:.leading,spacing:6) {
                        Text(timer.name).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        Text((overtime ? "+":"")+display(shown)).digits(56).tracking(-2.4)
                        if waiting, let start = timer.anchor {
                            Text("Starts in "+display(start.timeIntervalSince(now))).font(.caption).monospacedDigit()
                        } else if let end = timer.deadline {
                            Text(end.formatted(date:.abbreviated,time:.shortened)).font(.caption)
                        } else if routine && timer.started && !done {
                            Text("\(timer.steps[pos.index % timer.steps.count].name) · \(pos.index/timer.steps.count+1) of \(timer.rounds) · \(display(timer.total-timer.elapsed(now))) left")
                                .font(.caption).foregroundStyle(.white.opacity(0.84))
                        }
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    GaugeDial(fraction:max(0,min(1,progress))).frame(width:90,height:90)
                }.foregroundStyle(.white)
                if waiting {
                    Button("Cancel scheduled start") { store.reset(timer) }.foregroundStyle(.white).frame(minHeight:42)
                } else if !event || done {
                    HStack(spacing:10) {
                        let title = done ? (event ? "Dismiss":"Restart"):timer.active ? "Pause":timer.started ? "Resume":"Start"
                        Button {
                            if done { store.reset(timer,restart:!event) }
                            else { store.change(timer) { $0.toggle(Date()) } }
                        } label: {
                            Label(title,systemImage:done ? (event ? "checkmark":"arrow.clockwise"):timer.active ? "pause.fill":"play.fill")
                                .font(.headline).foregroundStyle(ink).frame(maxWidth:.infinity,minHeight:48)
                                .background(orange,in:RoundedRectangle(cornerRadius:15))
                        }
                        if !event {
                            Button { store.reset(timer) } label: {
                                Image(systemName:"arrow.counterclockwise").foregroundStyle(.white)
                                    .frame(width:48,height:48).background(.white.opacity(0.11),in:RoundedRectangle(cornerRadius:15))
                            }.accessibilityLabel("Reset").disabled(!timer.started)
                        }
                    }
                }
                if timer.started && !event && !done && !waiting {
                    HStack {
                        Button("−15s") { store.change(timer) { $0.adjust(-15,at:Date()) } }
                        Spacer()
                        Button("+1m") { store.change(timer) { $0.adjust(60,at:Date()) } }
                        if routine {
                            Spacer()
                            Button("Skip") { store.change(timer) { $0.adjust(0,at:Date(),skip:true) } }
                        }
                        Spacer()
                        Button("Cancel") { store.reset(timer) }
                    }.foregroundStyle(.white).font(.subheadline.bold()).frame(minHeight:34)
                }
            }.padding(19).background(pine,in:RoundedRectangle(cornerRadius:25))
        }
    }
}

private struct GaugeDial:View {
    let fraction:Double
    var body:some View {
        ZStack(alignment:.bottom) {
            Canvas { ctx,size in
                let r = min(size.width,size.height)/2 - 3
                let mid = CGPoint(x:size.width/2,y:size.height/2)
                func point(_ f:Double,_ distance:CGFloat) -> CGPoint {
                    let a = (-225+270*f)*Double.pi/180
                    return CGPoint(x:mid.x+CGFloat(cos(a))*distance,y:mid.y+CGFloat(sin(a))*distance)
                }
                for i in 0...36 {
                    let f = Double(i)/36
                    var path = Path()
                    path.move(to:point(f,r-(i%3 == 0 ? 8:4)))
                    path.addLine(to:point(f,r))
                    ctx.stroke(path,with:.color(orange.opacity(f <= fraction ? 1:0.24)),lineWidth:1.6)
                }
                var hand = Path()
                hand.move(to:point(fraction,-6))
                hand.addLine(to:point(fraction,r-11))
                ctx.stroke(hand,with:.color(orange),lineWidth:2.3)
                ctx.fill(Path(ellipseIn:CGRect(x:mid.x-3.5,y:mid.y-3.5,width:7,height:7)),with:.color(orange))
            }
            Text("\(Int(ceil(fraction*100)))%").font(.caption2.bold()).foregroundStyle(.white.opacity(0.8)).padding(.bottom,5)
        }
    }
}

private struct TimerRow: View {
    @EnvironmentObject var store:Store
    let timer:Session
    let selected:Bool
    let select:()->Void
    let edit:(Session)->Void
    var symbol:String {
        if timer.deadline != nil { return "calendar" }
        if timer.count > 1 { return "waveform.path.ecg" }
        if timer.name == "Tea steep" { return "cup.and.saucer" }
        return "viewfinder.circle"
    }
    func subtitle(_ now:Date) -> String {
        if timer.waiting(now), let start = timer.anchor { return "Starts in "+display(start.timeIntervalSince(now)) }
        if timer.done(now) { return "Finished" }
        if timer.started { return display(timer.total-timer.elapsed(now)) + (timer.active ? " · Running":" · Paused") }
        if timer.count > 1 {
            let parts = timer.steps.map { shortDuration($0.seconds) }.joined(separator:" / ")
            return "\(timer.rounds) rounds · "+parts
        }
        return shortDuration(Int(timer.total))+" · Ready"
    }
    func shortDuration(_ n:Int) -> String {
        if n%3600 == 0 { return "\(n/3600)h" }
        if n%60 == 0 { return "\(n/60)m" }
        return n < 60 ? "\(n)s":display(Double(n))
    }
    var body:some View {
        TimelineView(.periodic(from:.now,by:1)) { tick in
            let done = timer.done(tick.date)
            let event = timer.deadline != nil
            let color = palette[timer.tint]
            HStack(spacing:3) {
                Button(action:select) {
                    HStack(spacing:11) {
                        Image(systemName:symbol).font(.headline)
                            .foregroundStyle(timer.tint == 0 ? Color.brown:color)
                            .frame(width:40,height:40).background(color.opacity(0.14),in:RoundedRectangle(cornerRadius:12))
                        VStack(alignment:.leading,spacing:4) {
                            Text(timer.name).font(.body.bold()).lineLimit(1)
                            Text(subtitle(tick.date)).font(.caption).foregroundStyle(dim).lineLimit(1).monospacedDigit()
                        }.frame(maxWidth:.infinity,alignment:.leading)
                    }.contentShape(Rectangle())
                }
                if (!event || done) && !timer.waiting(tick.date) {
                    Button {
                        select()
                        if done { store.reset(timer,restart:!event) }
                        else { store.change(timer) { $0.toggle(Date()) } }
                    } label: {
                        Image(systemName:done ? (event ? "checkmark":"arrow.clockwise"):timer.active ? "pause.fill":"play.fill")
                            .font(.subheadline).frame(width:39,height:39).background(ink.opacity(0.05),in:Circle()).frame(width:44,height:44)
                    }.accessibilityLabel(done ? (event ? "Dismiss":"Restart"):timer.active ? "Pause":"Start")
                }
                Menu {
                    if !timer.started { Button("Edit") { edit(timer) } }
                    if !event {
                        Button("Duplicate") {
                            var copy = timer
                            copy.reset()
                            copy.id = UUID()
                            copy.name += " copy"
                            edit(copy)
                        }
                    }
                    Button("Delete",role:.destructive) { store.reset(timer,delete:true) }
                } label: { Image(systemName:"ellipsis").frame(width:40,height:44) }.accessibilityLabel("Timer options")
            }.padding(.leading,12).padding(.trailing,4).padding(.vertical,12).background(selected ? milk:Color.white)
        }
    }
}
