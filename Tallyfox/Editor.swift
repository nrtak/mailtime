import SwiftUI
import PhotosUI
import Vision
import ImageIO
import ActivityKit

struct Editor: View {
    @EnvironmentObject var s: Store
    @Environment(\.dismiss) var dismiss
    @State private var draft: SplitDraft
    @State private var prepared = false
    @State private var message = ""
    @State private var duplicate = false
    @State private var saveTemplate = false
    @State private var guest = false
    @State private var photo: PhotosPickerItem?
    @State private var reading = false
    @State private var receiptReview = false
    @State private var table = false
    private let automatic: Bool
    init(itemized:Bool = false, person:String? = nil, group:CircleGroup? = nil, template:SplitDraft? = nil, edit:Entry? = nil) {
        var d = edit?.source ?? template ?? SplitDraft()
        d.original = edit?.id
        if template != nil { d.id = uid(); d.date = Date(); d.attachment = nil }
        if let person { d.members = [myself,person] }
        if let group { d.group = group.id; d.members = [myself] + group.members }
        if itemized { d.method = .items; d.dishes = [Dish()] }
        automatic = person == nil && group == nil && template == nil && edit == nil
        _draft = State(initialValue:d)
    }
    private var book: Ledger { s.book }
    private var preview: Result<Entry,Error> { Result { try draft.make(scale:book.scale) } }
    private var candidates: [Person] {
        let g = book.groups.first { $0.id == draft.group }
        let scores = book.recent.flatMap { $0.balances.keys.sorted() }
        return book.people.filter { p in
            (g?.members.contains(p.id) ?? true) && (!p.archived || draft.members.contains(p.id))
        }.sorted { (scores.firstIndex(of:$0.id) ?? Int.max) < (scores.firstIndex(of:$1.id) ?? Int.max) }
    }
    private func prepare() {
        guard !prepared else { return }
        prepared = true
        if automatic && s.data.demo {
            draft.members = [myself] + book.available.prefix(2).map(\.id)
            if draft.method == .items && draft.members.count == 3 {
                draft.title = "Dinner at Nori"
                draft.dishes = [Dish(name:"Salmon bowl",price:"24",owners:[myself]),
                               Dish(name:"Udon",price:"16",owners:[draft.members[1]]),
                               Dish(name:"Sushi set",price:"32",owners:[draft.members[2]])]
                draft.tax = "6"; draft.tip = "12"
            }
        } else if automatic, let first = candidates.first { draft.members.append(first.id) }
        if draft.original == nil && draft.method == .equal { fairSplit() }
    }
    private func fairSplit() {
        if draft.members.count == 2, let p = book.people.first(where:{$0.id == draft.members[1]}), p.percent != 50 {
            draft.method = .percent
            draft.portions = [myself:String(p.percent),p.id:String(100-p.percent)]
        }
    }
    private func setMembers(_ ids:[String]) {
        draft.members = ids
        if !ids.contains(draft.payer) { draft.payer = myself }
        for i in draft.dishes.indices { draft.dishes[i].owners.removeAll { !ids.contains($0) } }
        if draft.method != .items { draft.method = .equal; draft.portions = [:]; fairSplit() }
    }
    var body: some View {
        Form {
            Section {
                TextField("What was it for?",text:$draft.title)
                if draft.method != .items {
                    HStack {
                        Text(book.currency).foregroundStyle(.secondary)
                        TextField("0.00",text:$draft.amount).keyboardType(.numbersAndPunctuation).font(.title2.bold())
                        Button { draft.amount += "+" } label: { Image(systemName:"plus.circle") }.buttonStyle(.borderless)
                        Button { draft.amount += "-" } label: { Image(systemName:"minus.circle") }.buttonStyle(.borderless)
                    }
                }
            }
            participants
            Section {
                Picker("Split",selection:Binding(get:{ draft.method },set:{ method in
                    draft.portions = [:]
                    draft.method = method
                })) {
                    ForEach(Method.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                if draft.method == .percent || draft.method == .exact {
                    ForEach(draft.members,id:\.self) { p in
                        HStack {
                            Text(book.name(p)); Spacer()
                            TextField("0",text:Binding(get:{ draft.portions[p] ?? "" },set:{ draft.portions[p] = $0 })).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                            Text(draft.method == .percent ? "%" : book.currency).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if draft.method == .items { receipt }
            funding
            breakdown
            details
            Section { Button("Save split") { save() }.disabled(reading) }
        }
        .navigationTitle(draft.original != nil ? "Edit split" : (draft.method == .items ? "Dinner & receipt" : "Split a bill"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Save") { save() }.disabled(reading) }
        .onAppear { prepare() }
        .onChange(of:draft.method) { old,new in
            if new == .items && draft.dishes.isEmpty { draft.dishes = [Dish()] }
        }
        .onChange(of:photo) { _,item in if let item { importPhoto(item) } }
        .sheet(isPresented:$guest) {
            NavigationStack {
                PersonEditor { id in draft.group = nil; setMembers(draft.members+[id]) }
            }
        }
        .sheet(isPresented:$table) { NavigationStack { DinnerTable(draft:$draft) } }
        .confirmationDialog("This looks like an existing expense.",isPresented:$duplicate,titleVisibility:.visible) {
            Button("Save another copy") { save(confirmed:true) }
        }
        .issue($message)
    }
    private var participants: some View {
        Section {
            if !book.groups.isEmpty {
                Picker("Group",selection:Binding(get:{draft.group ?? ""},set:{ id in
                    draft.group = id.isEmpty ? nil : id
                    if let g = book.groups.first(where:{$0.id == id}) { setMembers([myself]+g.members) }
                })) {
                    Text("No group").tag("")
                    ForEach(book.groups.filter { !$0.archived || $0.id == draft.group }) { Text($0.name).tag($0.id) }
                }
            }
            ScrollView(.horizontal,showsIndicators:false) {
                HStack {
                    ForEach(candidates) { p in
                        let on = draft.members.contains(p.id)
                        Button {
                            setMembers(on ? draft.members.filter { $0 != p.id } : draft.members+[p.id])
                        } label: {
                            HStack { if on { Image(systemName:"checkmark") }; Text(p.name) }
                                .font(.subheadline.weight(.medium)).padding(.horizontal,13).frame(minHeight:44)
                                .background(on ? s.accent.opacity(0.15) : Color.secondary.opacity(0.08),in:Capsule())
                        }.buttonStyle(.plain).accessibilityValue(on ? "Selected" : "Not selected")
                    }
                }
            }
            Button("Add a guest",systemImage:"person.badge.plus") { guest = true }
        } header: { Text("Split with you") }
    }
    private var funding: some View {
        Section("Who paid?") {
            Toggle("Multiple payers",isOn:$draft.multiple)
            if draft.multiple {
                ForEach(draft.members,id:\.self) { p in
                    LabeledContent(book.name(p)) {
                        TextField("0.00",text:Binding(get:{ draft.payments[p] ?? "" },set:{ draft.payments[p] = $0 })).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                }
            } else {
                Picker("Paid by",selection:$draft.payer) {
                    ForEach(draft.members,id:\.self) { Text(book.name($0)).tag($0) }
                }
            }
        }
    }
    private var breakdown: some View {
        Section("Review") {
            switch preview {
            case .success(let e):
                LabeledContent("Total",value:book.cash(e.total)).bold()
                ForEach(draft.members,id:\.self) { p in LabeledContent(book.name(p),value:book.cash(e.owed[p,default:0])) }
                ForEach(e.transfers) { t in
                    LabeledContent(book.name(t.from)+" → "+book.name(t.to),value:book.cash(t.value)).foregroundStyle(.secondary)
                }
            case .failure(let issue): Text(issue.localizedDescription).foregroundStyle(.secondary)
            }
        }
    }
    private var details: some View {
        Section("Details") {
            DatePicker("Date",selection:$draft.date,in:...Date(),displayedComponents:.date)
            Picker("Category",selection:$draft.category) {
                ForEach(["Dining","Groceries","Home","Travel","Fun","Transport","Other"],id:\.self) { Text($0) }
            }
            Picker("Ownership",selection:$draft.bucket) {
                ForEach(["Mine","Yours","Ours"],id:\.self) { Text($0) }
            }
            TextField("Memo",text:$draft.memo,axis:.vertical)
            if draft.method != .items { PhotosPicker("Attach photo",selection:$photo,matching:.images) }
            if draft.attachment != nil { Button("Remove photo",role:.destructive) { draft.attachment = nil } }
            Toggle("Save as template",isOn:$saveTemplate)
        }
    }
    @ViewBuilder private var receipt: some View {
        Section {
            PhotosPicker(selection:$photo,matching:.images) {
                Label(reading ? "Reading receipt…" : "Read receipt photo",systemImage:"doc.viewfinder")
            }.disabled(reading)
            if receiptReview { Text("Check all items, tax and tip against your photo.").foregroundStyle(.orange) }
            Button("Open dinner table",systemImage:"person.3") { table = true }
                .disabled(draft.members.count < 2 || draft.dishes.isEmpty)
        }
        Section("Items") {
            ForEach($draft.dishes) { $dish in
                VStack(alignment:.leading,spacing:8) {
                    HStack {
                        TextField("Item",text:$dish.name)
                        TextField("Price",text:$dish.price).keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(maxWidth:108)
                    }
                    Menu {
                        Button("Everyone") { dish.owners = draft.members }
                        ForEach(draft.members,id:\.self) { id in
                            Button { dish.toggle(id) } label: { Label(book.name(id),systemImage:dish.owners.contains(id) ? "checkmark.circle.fill" : "circle") }
                        }
                    } label: {
                        Text(dish.owners.isEmpty ? "Unclaimed" : dish.owners.map(book.name).joined(separator:", "))
                            .font(.subheadline).foregroundStyle(dish.owners.isEmpty ? Color.orange : s.accent)
                    }.menuActionDismissBehavior(.disabled)
                }
            }.onDelete { draft.dishes.remove(atOffsets:$0) }
            Button("Add item",systemImage:"plus") { draft.dishes.append(Dish()) }
            LabeledContent("Subtotal",value:book.cash(draft.receiptSubtotal(scale:book.scale)))
            LabeledContent("Tax") { TextField("0",text:$draft.tax).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
            LabeledContent("Tip") { TextField("0",text:$draft.tip).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
        }
    }
    private func importPhoto(_ item:PhotosPickerItem) {
        reading = true
        let scan = draft.method == .items
        Task {
            defer { reading = false }
            do {
                guard let bytes = try await item.loadTransferable(type:Data.self) else { throw Problem("Couldn’t read that image.") }
                let result = try await Task.detached(priority:.userInitiated) { try Receipt.read(bytes,scan:scan) }.value
                draft.attachment = result.image.base64EncodedString()
                if scan {
                    guard !result.dishes.isEmpty else { throw Problem("Photo attached. No complete prices found. Enter the items manually.") }
                    draft.dishes = result.dishes
                    draft.tax = result.tax
                    draft.tip = result.tip
                    receiptReview = true
                }
            } catch { message = error.localizedDescription }
        }
    }
    private func save(confirmed:Bool = false) {
        do {
            var entry = try draft.make(scale:book.scale)
            if let original = draft.original {
                entry.id = original
                entry.disputed = book.entries.first { $0.id == original }?.disputed ?? false
            }
            if !confirmed && book.conflict(entry) { duplicate = true; return }
            if s.update({ ledger in
                ledger.store(entry)
                if saveTemplate {
                    var t = draft
                    t.attachment = nil; t.original = nil; t.id = uid()
                    ledger.templates.append(t)
                }
            }) { dismiss() }
        } catch { message = error.localizedDescription }
    }
}

extension Dish {
    mutating func toggle(_ id:String) {
        if owners.contains(id) { owners.removeAll { $0 == id } } else { owners.append(id) }
    }
}
struct DinnerTable: View {
    @EnvironmentObject var s:Store
    @Environment(\.dismiss) var dismiss
    @Binding var draft:SplitDraft
    @State private var current = myself
    @State private var activity: Activity<DinnerAttributes>?
    var body: some View {
        let open = draft.dishes.filter { $0.owners.isEmpty }
        let unclaimed = open.reduce(0) { $0 + (Cash.parse($1.price,scale:s.book.scale) ?? 0) }
        List {
            Section {
                Picker("Whose turn?",selection:$current) {
                    ForEach(draft.members,id:\.self) { Text(s.book.name($0)).tag($0) }
                }
                LabeledContent("Unclaimed · \(open.count)",value:s.book.cash(unclaimed))
                    .foregroundStyle(open.isEmpty ? Color.teal : .orange)
            } footer: { Text("Pass this device to each guest. Tap items to claim or share them.") }
            if ActivityAuthorizationInfo().areActivitiesEnabled {
                Button(activity == nil ? "Show progress on Lock Screen" : "End Live Activity") {
                    if activity != nil { endActivity() }
                    else {
                        do {
                            activity = try Activity.request(attributes:DinnerAttributes(session:uid()),content:progress(),pushType:nil)
                        } catch { s.error = error.localizedDescription }
                    }
                }
            }
            TableInvite(draft:$draft)
            ForEach($draft.dishes) { $dish in
                Button { dish.toggle(current) } label: {
                    HStack {
                        Image(systemName:dish.owners.contains(current) ? "checkmark.circle.fill" : "circle")
                        VStack(alignment:.leading) {
                            Text(dish.name.isEmpty ? "Item" : dish.name)
                            Text(dish.owners.isEmpty ? "Unclaimed" : dish.owners.map(s.book.name).joined(separator:", ")).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(); Text(s.book.cash(Cash.parse(dish.price,scale:s.book.scale) ?? 0))
                    }
                }
            }
            if let bill = try? draft.make(scale:s.book.scale) {
                Section("Including tax and tip") { ForEach(draft.members,id:\.self) { LabeledContent(s.book.name($0),value:s.book.cash(bill.owed[$0,default:0])) } }
            }
        }.navigationTitle("Dinner table").toolbar { Button("Done") { dismiss() } }
        .onChange(of:draft.dishes) { _,_ in
            let content = progress()
            if let activity { Task { await activity.update(content) } }
        }
        .onDisappear { endActivity() }
    }
    func progress() -> ActivityContent<DinnerAttributes.ContentState> {
        let value = DinnerAttributes.ContentState(remaining:draft.dishes.filter { $0.owners.isEmpty }.count,total:draft.dishes.count)
        return ActivityContent(state:value,staleDate:Date().addingTimeInterval(1200))
    }
    func endActivity() {
        if let current = activity {
            activity = nil
            Task { await current.end(nil,dismissalPolicy:.immediate) }
        }
    }
}
struct Receipt {
    var image:Data
    var dishes:[Dish] = []
    var tax = ""
    var tip = ""
    static func read(_ data:Data,scan:Bool) throws -> Receipt {
        let options:[CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:1800,kCGImageSourceCreateThumbnailWithTransform:true]
        guard let source = CGImageSourceCreateWithData(data as CFData,nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary),
              let bytes = UIImage(cgImage:image).jpegData(compressionQuality:0.78) else { throw Problem("Choose a receipt photo.") }
        var receipt = Receipt(image:bytes)
        guard scan else { return receipt }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage:image,options:[:]).perform([request])
        var rows:[[VNRecognizedTextObservation]] = []
        for item in (request.results ?? []).sorted(by:{ $0.boundingBox.midY > $1.boundingBox.midY }) {
            if let first = rows.last?.first, abs(first.boundingBox.midY-item.boundingBox.midY) < first.boundingBox.height*0.52 {
                let i = rows.count-1
                rows[i].append(item)
            } else { rows.append([item]) }
        }
        for row in rows {
            let text = row.sorted { $0.boundingBox.minX < $1.boundingBox.minX }.compactMap { $0.topCandidates(1).first?.string }.joined(separator:" ")
            guard let range = text.range(of:#"\s+[$£€¥]?[0-9]+(?:[.,][0-9]{2})?\s*$"#,options:.regularExpression) else { continue }
            let price = String(text[range].filter { "0123456789.,".contains($0) })
            let label = String(text[..<range.lowerBound]).clean
            let key = label.lowercased()
            guard !label.isEmpty, let n = Cash.parse(price), n > 0 else { continue }
            if key.contains("tax") { receipt.tax = price }
            else if key == "tip" || key.contains("gratuity") { receipt.tip = price }
            else if !["total","cash","paid","change","balance","card","discount","tender","visa","suggested"].contains(where:{key.contains($0)}) {
                receipt.dishes.append(Dish(name:label,price:price))
            }
        }
        return receipt
    }
}
