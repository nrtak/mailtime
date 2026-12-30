import SwiftUI

struct PeopleScreen: View {
    @EnvironmentObject var s:Store
    @State private var query = ""
    @State private var archive = false
    var body: some View {
        List {
            Section("Groups") {
                ForEach(s.book.groups.filter { ($0.archived == archive) && matches($0.name) }) { group in
                    NavigationLink { GroupDetail(id:group.id) } label: { Label(group.name,systemImage:"person.3") }
                }
                if !archive { NavigationLink("Create group") { GroupEditor() } }
            }
            Section("People") {
                ForEach(s.book.people.filter { $0.archived == archive && matches($0.name) }) { p in
                    NavigationLink { PersonDetail(id:p.id) } label: { PersonRow(p:p) }
                }
                if !archive { NavigationLink("Add a person") { PersonEditor() } }
            }
            Toggle("Show archived only",isOn:$archive)
        }.searchable(text:$query,prompt:"Find a person or group").navigationTitle("People")
        .toolbar { NavigationLink { PersonEditor() } label: { Label("Add a person",systemImage:"person.badge.plus") } }
    }
    func matches(_ name:String) -> Bool { query.isEmpty || name.localizedCaseInsensitiveContains(query) }
}
struct PersonEditor: View {
    @EnvironmentObject var s:Store
    @Environment(\.dismiss) var dismiss
    @State private var p:Person
    @State private var initialized = false
    @State private var message = ""
    private let completion: ((String)->Void)?
    init(person:Person? = nil,completion:((String)->Void)? = nil) {
        _p = State(initialValue:person ?? Person(name:"",role:completion == nil ? "Friend" : "Guest"))
        self.completion = completion
    }
    var body: some View {
        Form {
            TextField("Name or nickname",text:$p.name)
            Picker("Relationship",selection:$p.role) {
                ForEach(["Friend","Partner","Roommate","Family","Coworker","Guest"],id:\.self) { Text($0) }
            }
            Section("Default split for two") {
                Stepper("You \(p.percent)% · Them \(100-p.percent)%",value:$p.percent,in:0...100)
                Slider(value:Binding(get:{ Double(p.percent) },set:{ p.percent = Int($0) }),in:0...100,step:1)
            }
            Toggle("Friendly message wording",isOn:$p.gentle)
            if s.book.people.contains(where:{$0.id == p.id}) { Toggle("Archived",isOn:$p.archived) }
            Text("This name stays in your ledger. Adding someone won’t send them anything.").foregroundStyle(.secondary).font(.footnote)
            Button("Save") {
                p.name = p.name.clean
                if p.name.isEmpty || p.name.lowercased() == "you" || s.book.people.contains(where:{$0.id != p.id && $0.name.lowercased() == p.name.lowercased()}) {
                    message = "Choose a distinct name or add a last initial.";return
                }
                if p.archived && s.book.balance(p.id) != 0 { message = "Settle the remaining balance before archiving.";return }
                if s.update({ book in
                    if let i = book.people.firstIndex(where:{$0.id == p.id}) { book.people[i] = p }
                    else { book.people.append(p) }
                }) { completion?(p.id); dismiss() }
            }
        }.navigationTitle("Person").issue($message)
        .onAppear {
            if !initialized && completion == nil && !s.book.people.contains(where:{$0.id == p.id}) {
                p.role = s.data.menu.role
            }
            initialized = true
        }
    }
}
struct PersonDetail: View {
    @EnvironmentObject var s:Store
    let id:String
    @State private var amount = ""
    @State private var lastPayment:String?
    @State private var problem = ""
    @State private var duplicate = false
    @FocusState private var editing:Bool

    var body: some View {
        let net = s.book.balance(id)
        let name = s.book.name(id)
        let waiting = s.book.pendingPayments(id)
        let available = s.book.availablePayment(id,net:net)
        List {
            Section {
                LabeledContent(net > 0 ? "Owes you" : (net < 0 ? "You owe" : "Settled")) {
                    Text(s.cash(net)).foregroundStyle(s.actionInk)
                }
                .font(.title2.bold()).monospacedDigit().foregroundStyle(s.actionInk)
                .listRowBackground(s.card)
                if let lastPayment, let saved = s.book.entries.first(where: { $0.id == lastPayment && $0.active }) {
                    HStack {
                        Label("Recorded \(s.cash(saved.total))",systemImage:"checkmark.circle.fill")
                            .foregroundStyle(.teal)
                        Spacer()
                        Button("Undo") {
                            if s.update({ try $0.undoPayment(lastPayment) }) {
                                self.lastPayment = nil
                                amount = ""
                            }
                        }.buttonStyle(.borderless)
                    }
                }
            }
            if !waiting.isEmpty {
                Section("Awaiting confirmation") { Records(entries:waiting) }
            }
            if available > 0 && !s.data.hidden {
                Section {
                    HStack {
                        TextField("Amount",text:$amount)
                            .keyboardType(.decimalPad).focused($editing)
                            .accessibilityLabel("Payment amount in \(s.book.currency)")
                        if available <= Cash.limit {
                            Button(available == abs(net) ? "Full amount" : "Use available") {
                                amount = Cash.input(available,scale:s.book.scale)
                            }.buttonStyle(.borderless)
                        }
                    }
                    if let n = Cash.parse(amount,scale:s.book.scale), n > 0, n <= available {
                        LabeledContent("Remaining",value:s.cash(abs(net)-n))
                    }
                    Button { record(net,allowDuplicate:false) } label: {
                        Text("Record payment").font(.headline).foregroundStyle(s.actionInk)
                            .frame(maxWidth:.infinity,minHeight:48)
                            .background(s.actionFill,in:.rect(cornerRadius:16))
                            .opacity(amount.clean.isEmpty ? 0.55 : 1)
                    }.buttonStyle(.plain).disabled(amount.clean.isEmpty)
                } header: {
                    Text(net > 0 ? "Received from \(name)" : "Paid to \(name)")
                } footer: {
                    Text("Only records the payment. No money moves.")
                }
            }
            Section {
                NavigationLink("Split a bill") { Editor(person:id) }
                if net != 0 && !s.data.hidden {
                    let gentle = s.book.people.first(where:{ $0.id == id })?.gentle == true
                    let greeting = gentle ? "Hi \(name), " : ""
                    let message = net > 0 ? "your remaining share is \(s.cash(net))." : "I still owe you \(s.cash(net))."
                    ShareLink(item:greeting + message + (gentle ? " Thanks!" : "")) {
                        Label(net > 0 ? "Remind" : "Share balance",systemImage:"square.and.arrow.up")
                    }
                }
            }
            Section("History") { Records(entries:s.book.recent.filter { $0.touches(id) && (!$0.pending || $0.disputed) }) }
        }
        .navigationTitle(name)
        .toolbar {
            Menu {
                if let p = s.book.people.first(where:{ $0.id == id }) {
                    NavigationLink("Edit person") { PersonEditor(person:p) }
                }
                if net != 0 {
                    NavigationLink("Set a repayment date") { DueEditor(person:id) }
                    NavigationLink("More payment options") { TransferEditor(person:id,payment:true) }
                }
                NavigationLink("Record a loan") { TransferEditor(person:id) }
            } label: { Label("More",systemImage:"ellipsis.circle") }
        }
        .issue($problem)
        .confirmationDialog("A matching payment exists today. Record another?",isPresented:$duplicate,titleVisibility:.visible) {
            Button("Record another payment") { record(net,allowDuplicate:true) }
        }
    }

    private func record(_ net:Int,allowDuplicate:Bool) {
        guard let n = Cash.parse(amount,scale:s.book.scale), n > 0 else {
            problem = "Enter a positive payment amount."; return
        }
        do {
            let record = try s.book.payment(person:id,amount:n,fromMe:net < 0,group:s.book.paymentGroup(id))
            if !allowDuplicate && s.book.conflict(record) { duplicate = true; return }
            if s.update({ $0.store(record) }) {
                editing = false
                amount = ""
                lastPayment = record.id
            }
        } catch { problem = error.localizedDescription }
    }
}
struct GroupEditor: View {
    @EnvironmentObject var s:Store
    @Environment(\.dismiss) var dismiss
    @State var group = CircleGroup(name:"",members:[])
    @State private var issueText = ""
    var body: some View {
        Form {
            TextField("Group name",text:$group.name)
            Section("Members including you") {
                ForEach(s.book.available) { p in
                    Button {
                        if group.members.contains(p.id) { group.members.removeAll{$0==p.id} }
                        else { group.members.append(p.id) }
                    } label: { Label(p.name,systemImage:group.members.contains(p.id) ? "checkmark.circle.fill" : "circle") }
                }
                NavigationLink("Add a person") { PersonEditor() }
            }
            Toggle("Archived",isOn:$group.archived)
            Button("Save group") {
                group.name = group.name.clean
                guard !group.name.isEmpty,!group.members.isEmpty,!s.book.groups.contains(where:{$0.id != group.id && $0.name.lowercased() == group.name.lowercased()}) else {
                    issueText = "Enter a unique group name and choose a member.";return
                }
                if s.update({ l in
                    if let i = l.groups.firstIndex(where:{$0.id==group.id}) { l.groups[i] = group } else { l.groups.append(group) }
                }) { dismiss() }
            }
        }.navigationTitle("Group").issue($issueText)
    }
}
struct GroupDetail:View {
    @EnvironmentObject var s:Store
    let id:String
    var body: some View {
        if let g = s.book.groups.first(where:{$0.id == id}) {
            List {
                Section {
                    Text(([myself]+g.members).map(s.book.name).joined(separator:" · "))
                    NavigationLink("Split a group bill") { Editor(group:g) }
                    NavigationLink("Itemize a receipt") { Editor(itemized:true,group:g) }
                }
                Settlement(group:id)
                Section("Group history") { Records(entries:s.book.recent.filter { $0.group == id }) }
            }.navigationTitle(g.name).toolbar { NavigationLink("Edit") { GroupEditor(group:g) } }
        }
    }
}
struct Settlement:View {
    @EnvironmentObject var s:Store
    var group:String? = nil
    var body: some View {
        let plan = s.book.suggested(group:group)
        Section {
            if plan.isEmpty { Text("All settled") }
            ForEach(plan) { t in
                LabeledContent(s.book.name(t.from)+" → "+s.book.name(t.to),value:s.cash(t.value))
            }
        } header: { Text("Suggested settlement") } footer: {
            Text("These suggestions combine balances. They don’t change the original entries or move money.")
        }
    }
}
struct TransferEditor:View {
    @EnvironmentObject var s:Store
    @Environment(\.dismiss) var dismiss
    @State private var person:String
    @State private var payment:Bool
    @State private var fromMe = true
    @State private var title = ""
    @State private var amount = ""
    @State private var pending = false
    @State private var group = ""
    @State private var problem = ""
    @State private var duplicate = false
    init(person:String = "",payment:Bool = false) {
        _person = State(initialValue:person);_payment = State(initialValue:payment)
    }
    func fill() {
        group = ""
        if payment {
            group = s.book.paymentGroup(person) ?? ""
            let n = s.book.balance(person)
            fromMe = n < 0
            let available = s.book.availablePayment(person,net:n)
            amount = available == 0 || available > Cash.limit ? "" : Cash.input(available,scale:s.book.scale)
        } else { amount = "" }
    }
    var body: some View {
        Form {
            Picker("Type",selection:$payment) { Text("Loan").tag(false);Text("Payment").tag(true) }.pickerStyle(.segmented)
            Picker("Person",selection:$person) {
                Text("Select").tag("")
                ForEach(s.book.people) { Text($0.name).tag($0.id) }
            }
            NavigationLink("Add friend") { PersonEditor { person = $0 } }
            if !person.isEmpty {
                Picker("From",selection:$fromMe) { Text("You").tag(true);Text(s.book.name(person)).tag(false) }
                Picker("Group",selection:$group) {
                    Text("None").tag("")
                    ForEach(s.book.groups.filter { $0.members.contains(person) }) { Text($0.name).tag($0.id) }
                }
                if !payment { TextField("What was it for?",text:$title) }
                TextField("Amount",text:$amount).keyboardType(.decimalPad)
                if payment {
                    Toggle("Awaiting confirmation",isOn:$pending)
                    Text("Only confirmed payments affect balances. Confirm manually after checking with the other person.").font(.footnote)
                }
                Button("Save") { save(false) }
            }
        }.navigationTitle(payment ? "Payment" : "Loan").onAppear { if amount.isEmpty { fill() } }
        .onChange(of:person) { _,_ in fill() }.onChange(of:payment) { _,_ in fill() }.issue($problem)
        .confirmationDialog("A matching record exists.",isPresented:$duplicate,titleVisibility:.visible) {
            Button("Record again") { save(true) }
        }
    }
    func save(_ allow:Bool) {
        guard !person.isEmpty, let n = Cash.parse(amount,scale:s.book.scale), n>0 else { problem = "Enter an amount.";return }
        let e:Entry
        let selectedGroup = group.isEmpty ? nil : group
        if payment {
            do {
                e = try s.book.payment(person:person,amount:n,fromMe:fromMe,pending:pending,group:selectedGroup)
            } catch { problem = error.localizedDescription; return }
        } else {
            let from = fromMe ? myself : person, to = fromMe ? person : myself
            e = Entry(title:title.clean.isEmpty ? "Loan" : title.clean,
                      date:Date(),paid:[from:n],owed:[to:n],group:selectedGroup,kind:.loan)
        }
        if !allow && s.book.conflict(e) { duplicate = true;return }
        if s.update({$0.store(e)}) { dismiss() }
    }
}
struct Records:View {
    @EnvironmentObject var s:Store
    let entries:[Entry]
    var body: some View {
        if entries.isEmpty { Text("No records yet").foregroundStyle(.secondary) }
        ForEach(entries) { e in
            NavigationLink { EntryScreen(id:e.id) } label: {
                HStack {
                    VStack(alignment:.leading) {
                        Text(e.title)
                        Text(e.removed ? "Removed" : (e.disputed ? "In review" : (e.pending ? "Pending" : e.date.formatted(date:.abbreviated,time:.omitted)))).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer();Text(s.cash(e.total)).monospacedDigit()
                }
            }
        }
    }
}
struct History: View {
    @EnvironmentObject var s:Store
    @State private var search = ""
    @State private var deleted = false
    var body: some View {
        List {
            Toggle("Show removed records",isOn:$deleted)
            Records(entries:s.book.entries.filter { e in
                e.removed == deleted && (search.isEmpty || e.title.localizedCaseInsensitiveContains(search) ||
                e.balances.keys.contains { s.book.name($0).localizedCaseInsensitiveContains(search) })
            }.sorted { $0.date > $1.date })
        }.searchable(text:$search).navigationTitle("History")
    }
}
struct EntryScreen:View {
    @EnvironmentObject var s:Store
    @State private var confirm = false
    let id:String
    var body: some View {
        if let e = s.book.entries.first(where:{$0.id == id}) {
            let linked = s.book.bills.first { $0.linkedPayment == id }
            List {
                LabeledContent(e.date.formatted(date:.abbreviated,time:.omitted),value:s.cash(e.total))
                Section("Paid by") {
                    ForEach(e.paid.keys.sorted(),id:\.self) { p in LabeledContent(s.book.name(p),value:s.cash(e.paid[p,default:0])) }
                }
                Section(e.kind == .expense ? "Shares" : "Received by") {
                    ForEach(e.owed.keys.sorted(),id:\.self) { p in LabeledContent(s.book.name(p),value:s.cash(e.owed[p,default:0])) }
                }
                if let d = e.source {
                    Text(d.category+" · "+d.bucket)
                    if !d.memo.isEmpty { Text(d.memo) }
                    if d.method == .items {
                        ForEach(d.dishes) { dish in
                            LabeledContent(dish.name,value:dish.owners.map(s.book.name).joined(separator:", "))
                        }
                    }
                    if !s.data.hidden, let a = d.attachment, let data = Data(base64Encoded:a), let image = UIImage(data:data) {
                        Image(uiImage:image).resizable().scaledToFit()
                    }
                }
                if let linked { NavigationLink("View scheduled payment") { BillDetail(id:linked.id) } }
                else if e.scheduled { Text("This scheduled payment was undone.") }
                else if e.removed {
                    Button("Restore") { modify(e,"Restored") { $0.removed = false } }
                } else {
                    if e.pending && !e.disputed { Button("Confirm payment") { s.update { try $0.confirmPayment(id) } } }
                    if e.source != nil { NavigationLink("Edit split") { Editor(edit:e) } }
                    Button(e.disputed ? "Resolve and include" : "Flag for review") { modify(e,"Review status") { $0.disputed.toggle() } }
                    if e.disputed { Text("Excluded from balances until resolved.").font(.footnote) }
                    Button("Remove record",role:.destructive) { confirm = true }
                }
                Section("Edit history") {
                    ForEach(s.book.changes.filter { $0.before.id == id }.reversed()) { revision in
                        VStack(alignment:.leading) {
                            Text(revision.label+" · "+revision.time.formatted())
                            Text("Before · "+revision.before.title+" · "+s.cash(revision.before.total)).font(.caption)
                            if linked == nil && !e.scheduled && e.kind == .expense {
                                Button("Restore this version") { s.update { $0.store(revision.before,action:"Reverted") } }
                            }
                        }
                    }
                }
            }.navigationTitle(e.title).confirmationDialog("Remove and recalculate balances?",isPresented:$confirm,titleVisibility:.visible) {
                Button("Remove",role:.destructive) { modify(e,"Removed") { $0.removed = true } }
            }
        }
    }
    func modify(_ entry:Entry,_ label:String,_ action:(inout Entry)->Void) {
        s.update { try $0.updateStatus(entry.id,action:label,action) }
    }
}
