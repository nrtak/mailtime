import SwiftUI
import Charts

struct DueRow:View {
    @EnvironmentObject var s:Store
    let b:Due
    var body: some View {
        let late = b.paid == nil && b.date < Calendar.current.startOfDay(for:Date())
        HStack(spacing:12) {
            VStack(spacing:1) {
                Text(b.date.formatted(.dateTime.month(.abbreviated)).uppercased()).font(.caption2.bold())
                Text(b.date.formatted(.dateTime.day())).font(.headline)
            }.foregroundStyle(late ? Color.red : s.accent).frame(width:45,height:48)
                .background((late ? Color.red : s.accent).opacity(0.09),in:.rect(cornerRadius:12))
            VStack(alignment:.leading,spacing:2) {
                Text(b.title).font(.headline)
                Text(b.paid != nil ? "Paid" : (late ? "Overdue" : (b.person.map(s.book.name) ?? (b.monthly ? "Monthly" : "One time")))).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment:.trailing) {
                Text(s.cash(b.value)).font(.subheadline.bold()).monospacedDigit()
                if b.incoming { Text(b.paid == nil ? "Expected" : "Received").font(.caption).foregroundStyle(.teal) }
            }
        }
    }
}
struct BillsScreen:View {
    @EnvironmentObject var s:Store
    @State private var range = 7
    @State private var start = Date()
    @State private var calendar = false
    @State private var paid = false
    private let c = Calendar.current
    private var future: [Due] {
        let first = c.startOfDay(for:Date())
        let end = c.date(byAdding:.day,value:range,to:first) ?? first
        return s.book.upcoming.filter { $0.date >= first && $0.date < end }
    }
    var body: some View {
        let bills = paid ? s.book.bills.filter { $0.paid != nil }.sorted { $0.date > $1.date } : s.book.upcoming
        let displayed = calendar ? bills.filter { c.isDate($0.date,inSameDayAs:start) } : bills
        List {
            Section {
                Picker("Forecast",selection:$range) {
                    Text("Next 7 days").tag(7); Text("Next 30 days").tag(30)
                }.pickerStyle(.segmented)
                HStack {
                    forecast("Due",future.filter { !$0.incoming })
                    Divider()
                    forecast("Expected",future.filter(\.incoming))
                }.padding(.vertical,5)
            } footer: { Text("Upcoming dates only. Expected repayments don’t count as received.") }
            Section {
                Toggle("Calendar",isOn:$calendar)
                if calendar { MonthGrid(selection:$start,dates:bills.map(\.date)) }
                Picker("Status",selection:$paid) { Text("Upcoming").tag(false); Text("Paid").tag(true) }.pickerStyle(.segmented)
            }
            Section(calendar ? start.formatted(date:.long,time:.omitted) : (paid ? "Paid" : "Schedule")) {
                if displayed.isEmpty { Text("No bills here").foregroundStyle(.secondary) }
                ForEach(displayed) { b in NavigationLink { BillDetail(id:b.id) } label: { DueRow(b:b) } }
            }
        }.navigationTitle("Bills").toolbar { NavigationLink { DueEditor() } label: { Label("New bill",systemImage:"plus") } }
    }
    private func forecast(_ title:String,_ items:[Due]) -> some View {
        VStack(alignment:.leading) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(s.cash(items.reduce(0) { $0+$1.value })).font(.title3.bold()).minimumScaleFactor(0.5).lineLimit(1)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
struct MonthGrid:View {
    @EnvironmentObject var s:Store
    @Binding var selection:Date
    let dates:[Date]
    let c = Calendar.current
    var body: some View {
        let first = c.dateInterval(of:.month,for:selection)?.start ?? selection
        let count = c.range(of:.day,in:.month,for:selection)?.count ?? 30
        let offset = (c.component(.weekday,from:first) - c.firstWeekday + 7) % 7
        VStack {
            HStack {
                Button { move(-1) } label: { Image(systemName:"chevron.left") }.accessibilityLabel("Previous month")
                Spacer()
                Text(selection.formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                Button { move(1) } label: { Image(systemName:"chevron.right") }.accessibilityLabel("Next month")
            }
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:0),count:7),spacing:2) {
                ForEach(0..<7,id:\.self) { i in
                    Text(c.veryShortStandaloneWeekdaySymbols[(c.firstWeekday-1+i)%7]).font(.caption).foregroundStyle(.secondary)
                }
                ForEach(0..<(offset+count),id:\.self) { i in
                    if i < offset { Color.clear.frame(height:38) }
                    else if let d = c.date(byAdding:.day,value:i-offset,to:first) {
                        let hasBill = dates.contains { c.isDate($0,inSameDayAs:d) }
                        Button { selection = d } label: {
                            VStack(spacing:2) {
                                Text(String(i-offset+1)).font(.subheadline)
                                Circle().fill(hasBill ? s.accent : Color.clear).frame(width:5,height:5)
                            }.frame(maxWidth:.infinity,minHeight:38).background(c.isDate(d,inSameDayAs:selection) ? s.accent.opacity(0.16) : .clear,in:Circle())
                        }.accessibilityLabel(d.formatted(date:.complete,time:.omitted) + (hasBill ? ", bills scheduled" : ""))
                    }
                }
            }
            Button("Today") { selection = Date() }
        }.buttonStyle(.borderless)
    }
    func move(_ n:Int) { selection = c.date(byAdding:.month,value:n,to:selection) ?? selection }
}
struct DueEditor: View {
    @EnvironmentObject var s:Store
    @Environment(\.dismiss) var dismiss
    @State private var due:Due
    @State private var amount = ""
    @State private var problem = ""
    @State private var installments = 1
    let editing:Bool
    init(person:String? = nil,original:Due? = nil) {
        editing = original != nil
        _due = State(initialValue:original ?? Due(title:person == nil ? "" : "Repayment",value:0,date:Date(),person:person))
    }
    var body: some View {
        Form {
            TextField("Description",text:$due.title)
            TextField(installments > 1 ? "Total across installments" : "Your amount",text:$amount).keyboardType(.decimalPad)
            DatePicker("Due",selection:$due.date,displayedComponents:.date)
            if due.person == nil && installments == 1 { Toggle("Repeat monthly",isOn:$due.monthly) }
            if !editing && !due.monthly {
                Stepper("Monthly installments · \(installments)",value:$installments,in:1...36)
            }
            if let p = due.person {
                LabeledContent(due.incoming ? "Expected from" : "Pay to",value:s.book.name(p))
                Text("The balance changes only when you record the payment.").font(.footnote)
            }
            if !s.data.demo {
                Section {
                    Toggle("Remind me on the due date",isOn:$due.reminder)
                } footer: { Text("Reminders run at 9 AM local time for upcoming dates.") }
            }
            Button("Save") {
                guard let n = Cash.parse(amount,scale:s.book.scale), n >= installments, !due.title.clean.isEmpty else { problem = "Enter a description and at least one minor currency unit per installment.";return }
                if let person = due.person {
                    let net = s.book.balance(person)
                    let planned = s.book.upcoming.filter { $0.id != due.id && $0.person == person && $0.incoming == due.incoming }.reduce(0) { $0+$1.value }
                    guard (due.incoming ? net : -net) - planned >= n else { problem = "This exceeds the amount still available to schedule. Check existing repayment dates.";return }
                }
                due.value = n
                due.anchor = Calendar.current.component(.day,from:due.date)
                if s.update({ l in
                    if let index = l.bills.firstIndex(where:{$0.id==due.id}) { l.bills[index] = due }
                    else if installments == 1 { l.bills.append(due) }
                    else {
                        let values = Cash.allocate(n,weights:Array(repeating:1,count:installments))
                        for j in values.indices {
                            var part = due
                            part.id = uid(); part.title += " · \(j+1)/\(values.count)"
                            part.date = Calendar.current.date(byAdding:.month,value:j,to:due.date) ?? due.date
                            part.value = values[j]
                            l.bills.append(part)
                        }
                    }
                }) { dismiss() }
            }
        }.navigationTitle(editing ? "Edit bill" : "Schedule").onAppear {
            if let p = due.person, !editing {
                let value = s.book.balance(p)
                due.incoming = value > 0
                let planned = s.book.upcoming.filter { $0.person == p && $0.incoming == due.incoming }
                    .reduce(0) { $0 + $1.value }
                due.value = max(0,abs(value)-planned)
            }
            if due.value > 0 { amount = Cash.input(due.value,scale:s.book.scale) }
        }.issue($problem)
    }
}
struct BillDetail:View {
    @EnvironmentObject var s:Store
    @Environment(\.dismiss) var dismiss
    @State private var ask = false
    let id:String
    var body: some View {
        if let b = s.book.upcoming.first(where:{$0.id == id}) ?? s.book.bills.first(where:{$0.id == id}) {
            List {
                DueRow(b:b)
                LabeledContent("Due",value:b.date.formatted(date:.long,time:.omitted))
                if let paid = b.paid { LabeledContent("Recorded",value:paid.formatted()) }
                if b.paid == nil {
                    NavigationLink("Edit") { DueEditor(original:b) }
                    Button("Remove scheduled bill",role:.destructive) { ask = true }
                }
                Button(b.paid == nil ? (b.incoming ? "Record received" : "Mark paid") : "Undo payment") {
                    if s.update({try $0.mark(id)}) { dismiss() }
                }
                Text("Records a payment without transferring money.").font(.footnote).foregroundStyle(.secondary)
            }.navigationTitle(b.title).confirmationDialog("Remove this scheduled bill?",isPresented:$ask) {
                Button("Remove",role:.destructive) {
                    if s.update({ $0.bills.removeAll { $0.id == id } }) { dismiss() }
                }
            }
        }
    }
}
struct Together:View {
    @EnvironmentObject var s:Store
    @State private var edit = false
    @State private var household = true
    @State private var month = Date()
    private var selected: [Entry] {
        let home = s.book.groups.first { $0.name.lowercased() == "household" }
        return s.book.recent.filter { e in
            e.active && e.kind == .expense && Calendar.current.isDate(e.date,equalTo:month,toGranularity:.month)
                && (!household || (home != nil && e.group == home?.id))
        }
    }
    private var categories: [String:Int] {
        Dictionary(grouping:selected,by:{ $0.source?.category ?? "Other" }).mapValues { items in items.reduce(0) { $0+$1.total } }
    }
    var body: some View {
        let l = s.book
        let spent = selected.reduce(0) { $0+$1.total }
        List {
            if let home = l.groups.first(where:{$0.name.lowercased()=="household"}) {
                NavigationLink("Household") { GroupDetail(id:home.id) }
            } else { NavigationLink("Set up household") { GroupEditor(group:CircleGroup(name:"Household",members:[])) } }
            Section("Spending") {
                Picker("Scope",selection:$household) {
                    Text("Household").tag(true);Text("All splits").tag(false)
                }.pickerStyle(.segmented)
                HStack {
                    Button { advance(-1) } label: { Image(systemName:"chevron.left") }.accessibilityLabel("Earlier month")
                    Spacer()
                    Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
                    Spacer()
                    Button { advance(1) } label: { Image(systemName:"chevron.right") }.accessibilityLabel("Later month")
                }.buttonStyle(.borderless)
                LabeledContent("Total bills split",value:s.cash(spent))
                if household && l.budget > 0 {
                    if !s.data.hidden { ProgressView(value:Double(min(spent,l.budget)),total:Double(l.budget)) }
                    LabeledContent(spent > l.budget ? "Over budget" : "Remaining",value:s.cash(l.budget-spent))
                }
                if !s.data.hidden && !categories.isEmpty {
                    Chart(categories.keys.sorted(),id:\.self) { category in
                        BarMark(x:.value("Amount",Double(categories[category,default:0]) / (l.scale == 0 ? 1 : 100)),y:.value("Category",category))
                    }.frame(height:max(92,CGFloat(categories.count)*38))
                }
                ForEach(["Mine","Yours","Ours"],id:\.self) { bucket in
                    LabeledContent(bucket,value:s.cash(selected.filter { $0.source?.bucket == bucket }.reduce(0) { $0+$1.total }))
                }
            }
            Section("Savings goal") {
                if l.target > 0 {
                    LabeledContent(l.goal,value:s.cash(l.saved)+" / "+s.cash(l.target))
                    if !s.data.hidden { ProgressView(value:Double(min(l.saved,l.target)),total:Double(l.target)) }
                }
                Button("Edit plan") { edit = true }
            }
            Section("Settle on day \(l.settlementDay) of each month") { NavigationLink("Review all balances") { List { Settlement() }.navigationTitle("Settlement") } }
        }.navigationTitle("Together").sheet(isPresented:$edit) { NavigationStack { PlanEditor() } }
    }
    func advance(_ n:Int) { month = Calendar.current.date(byAdding:.month,value:n,to:month) ?? month }
}
struct PlanEditor: View {
    @EnvironmentObject var s:Store
    @Environment(\.dismiss) var dismiss
    @State private var goal = ""
    @State private var target = ""
    @State private var budget = ""
    @State private var saved = ""
    @State private var day = 28
    @State private var message = ""
    var body: some View {
        Form {
            Section("Monthly household budget") { TextField("Amount",text:$budget).keyboardType(.decimalPad) }
            Section("Goal") {
                TextField("Goal name",text:$goal)
                LabeledContent("Target") { TextField("0",text:$target).keyboardType(.decimalPad) }
                LabeledContent("Saved") { TextField("0",text:$saved).keyboardType(.decimalPad) }
            }
            Stepper("Settlement day · \(day)",value:$day,in:1...28)
            Button("Save") {
                let numbers = [budget,target,saved].compactMap { Cash.parse($0.isEmpty ? "0" : $0,scale:s.book.scale) }
                guard numbers.count == 3, (numbers[1] > 0 ? !goal.clean.isEmpty : numbers[2] == 0) else { message = "Check your amounts, goal name and target.";return }
                if s.update({ l in
                    l.goal = goal; l.budget = numbers[0]; l.target = numbers[1]; l.saved = numbers[2]; l.settlementDay = day
                }) { dismiss() }
            }
        }.navigationTitle("Plan").onAppear {
            let l = s.book
            goal = l.goal; day = l.settlementDay
            target = Cash.input(l.target,scale:l.scale); budget = Cash.input(l.budget,scale:l.scale); saved = Cash.input(l.saved,scale:l.scale)
        }.issue($message)
    }
}
