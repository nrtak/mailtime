import SwiftUI
import LocalAuthentication
import UserNotifications
import UniformTypeIdentifiers

struct Archive: Codable {
    var selectedMenu: String?
    var menu: MenuPreset { selectedMenu.flatMap(MenuPreset.init(rawValue:)) ?? .everyday }
    var demo = true
    var example = Ledger.example()
    var personal = Ledger()
    var hidden = false
    var lock = false
    var theme = 0
    var tint = 3 // Keep the existing saved accent identifiers.
    var ledger: Ledger {
        get { demo ? example : personal }
        set { if demo { example = newValue } else { personal = newValue } }
    }
}

@MainActor final class Store: ObservableObject {
    @Published private(set) var data = Archive()
    @Published var error: String?
    @Published var locked = false
    @Published var authenticating = false
    private var failed = false
    private let file = URL.applicationSupportDirectory.appending(path:"CalicoSplit-v2.json")
    var book: Ledger { data.ledger }
    var isOrange: Bool { data.tint == 3 }
    var accent: Color { [Color.blue,.indigo,.teal,TallyfoxOrange.link,.pink][data.tint] }
    var actionFill: Color { isOrange ? TallyfoxOrange.fill : accent }
    var actionInk: Color { isOrange ? TallyfoxOrange.ink : .white }
    var card: LinearGradient {
        isOrange ? TallyfoxOrange.card : LinearGradient(colors:[Color(red:0.065,green:0.16,blue:0.39),accent],
                                                     startPoint:.topLeading,endPoint:.bottomTrailing)
    }
    func cash(_ n: Int) -> String { data.hidden ? "••••" : book.cash(n) }
    init() {
        do {
            try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
            if FileManager.default.fileExists(atPath:file.path) {
                data = try JSONDecoder().decode(Archive.self,from:Data(contentsOf:file))
                // Existing ledgers keep their previous layout without repeating setup.
                if data.selectedMenu == nil { data.selectedMenu = MenuPreset.everyday.rawValue }
                locked = data.lock
            }
        } catch {
            failed = true
            self.error = "Couldn’t open local records. Reopen after unlocking your device. Saving is paused to protect existing data."
        }
    }
    @discardableResult func change(_ update: (inout Archive) throws -> Void) -> Bool {
        guard !failed else { error = "Saving is paused. Reopen the app."; return false }
        do {
            var next = data
            try update(&next)
            try JSONEncoder().encode(next).write(to:file,options:[.atomic,.completeFileProtection])
            let reschedule = next.personal.upcoming.map(\.id) != data.personal.upcoming.map(\.id) ||
                next.personal.bills.map(\.paid) != data.personal.bills.map(\.paid) ||
                next.personal.bills.map(\.date) != data.personal.bills.map(\.date) ||
                next.personal.bills.map(\.reminder) != data.personal.bills.map(\.reminder)
            data = next
            if reschedule { schedule() }
            return true
        } catch { self.error = error.localizedDescription; return false }
    }
    @discardableResult func update(_ action:(inout Ledger) throws -> Void) -> Bool {
        change { try action(&$0.ledger) }
    }
    func authenticate(enable:Bool? = nil) {
        guard !authenticating else { return }
        authenticating = true
        Task {
            defer { authenticating = false }
            do {
                let ok = try await LAContext().evaluatePolicy(.deviceOwnerAuthentication,localizedReason:"Access your Tallyfox ledger")
                if ok {
                    if let enable { change { $0.lock = enable } }
                    locked = false
                }
            } catch { self.error = error.localizedDescription }
        }
    }
    private var refresh: Task<Void,Never>?
    private func schedule() {
        refresh?.cancel()
        let reminders = data.personal.upcoming.filter(\.reminder)
        refresh = Task {
            let center = UNUserNotificationCenter.current()
            let pending = await center.pendingNotificationRequests()
            guard !Task.isCancelled else { return }
            center.removePendingNotificationRequests(withIdentifiers:pending.map(\.identifier).filter { $0.hasPrefix("calico.") })
            guard !reminders.isEmpty else { return }
            do {
                guard try await center.requestAuthorization(options:[.alert,.sound]) else {
                    error = "Allow notifications in Settings to receive bill reminders."; return
                }
                var count = 0
                for due in reminders {
                    if count >= 60 { break }
                    guard !Task.isCancelled else { return }
                    var d = Calendar.current.dateComponents([.year,.month,.day],from:due.date)
                    d.hour = 9
                    guard let when = Calendar.current.date(from:d), when > Date() else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = TallyfoxBrand.shortName
                    content.body = "You have a payment to review today."
                    content.sound = .default
                    try await center.add(UNNotificationRequest(identifier:"calico."+due.id,content:content,trigger:UNCalendarNotificationTrigger(dateMatching:d,repeats:false)))
                    count += 1
                }
            } catch { self.error = error.localizedDescription }
        }
    }
}

@main struct TallyfoxApp: App {
    @StateObject private var store = Store()
    var body: some Scene {
        WindowGroup {
            Root().environmentObject(store)
                .preferredColorScheme(store.data.theme == 1 ? .light : (store.data.theme == 2 ? .dark : nil))
                .tint(store.accent)
        }
    }
}
struct Root: View {
    @EnvironmentObject var s: Store
    @Environment(\.scenePhase) var phase
    @State private var tab = MainTab.home
    @State private var add = false
    @ObservedObject private var launch = RouteStore.shared
    var body: some View {
        Group {
            if s.locked {
                Button { s.authenticate() } label: { Label("Unlock Tallyfox",systemImage:"lock.fill") }.buttonStyle(.borderedProminent)
            } else if s.data.selectedMenu == nil {
                WelcomeScreen()
            } else {
                TabView(selection:Binding(get:{tab},set:{ destination in
                    if destination == .add { add = true } else { tab = destination }
                })) {
                    ForEach(s.data.menu.tabs,id:\.self) { destination in
                        rootTab(destination)
                            .tabItem { Label(destination.rawValue,systemImage:destination.symbol) }
                            .tag(destination)
                    }
                }
                .id(s.data.demo)
                .sheet(isPresented:$add) { NavigationStack { AddMenu() } }
                .sheet(item:$launch.route) { route in
                    NavigationStack {
                        Editor(itemized:route == .dinner)
                            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("Cancel") { launch.route = nil } } }
                    }
                }
            }
        }
        .overlay { if phase != .active { Color(uiColor:.systemBackground).ignoresSafeArea() } }
        .onOpenURL { url in
            if url.scheme == "calicosplit", let host = url.host, let route = LaunchRoute(rawValue:host) {
                launch.route = route
            }
        }
        .onChange(of:phase) { _,v in
            if v == .background && s.data.lock { add = false; s.locked = true }
        }
        .alert(TallyfoxBrand.shortName,isPresented:Binding(get:{s.error != nil},set:{if !$0 { s.error = nil }})) {
            Button("OK") { s.error = nil }
        } message: { Text(s.error ?? "") }
    }
    @ViewBuilder func rootTab(_ destination:MainTab) -> some View {
        switch destination {
        case .home: NavigationStack { Home(tab:$tab) }
        case .people: NavigationStack { PeopleScreen() }
        case .bills: NavigationStack { BillsScreen() }
        case .together: NavigationStack { Together() }
        case .add: Color.clear
        }
    }
}
struct TallyfoxMark: View {
    @Environment(\.colorScheme) private var colorScheme
    var size: CGFloat = 36
    var body: some View {
        Image("TallyfoxMark").renderingMode(.template).resizable()
            .scaledToFit().frame(width:size)
            .foregroundStyle(colorScheme == .dark ? TallyfoxOrange.fill : Color(red:0.91,green:0.30,blue:0.03))
            .accessibilityHidden(true)
    }
}

struct WelcomeScreen: View {
    @EnvironmentObject private var s: Store
    var body: some View {
        GeometryReader { bounds in
            ScrollView {
                VStack(spacing:0) {
                    Spacer(minLength:40)
                    TallyfoxMark(size:100)
                    Text(TallyfoxBrand.shortName)
                        .font(.system(.largeTitle,design:.rounded,weight:.bold))
                        .padding(.top,18).accessibilityAddTraits(.isHeader)
                    Text("Split bills and track who owes what.")
                        .font(.body).foregroundStyle(.secondary).padding(.top,8)
                    Spacer(minLength:48)
                    Text("Saved on this device. No account needed.")
                        .font(.footnote).foregroundStyle(.secondary).padding(.bottom,14)
                    Button { start(sample:false) } label: {
                        Text("Get started").font(.headline)
                            .frame(maxWidth:.infinity,minHeight:52)
                            .foregroundStyle(s.actionInk)
                            .background(s.actionFill,in:.rect(cornerRadius:16))
                    }.buttonStyle(.plain)
                    Button("Try a sample dinner split") { start(sample:true) }
                        .font(.subheadline.weight(.medium)).frame(minHeight:48)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth:420).padding(24)
                .frame(maxWidth:.infinity,minHeight:bounds.size.height)
            }
        }.background(Color(uiColor:.systemGroupedBackground))
    }
    private func start(sample: Bool) {
        s.change { archive in
            archive.selectedMenu = MenuPreset.everyday.rawValue
            archive.demo = sample
            if sample { archive.example = .dinnerExample() }
        }
    }
}

struct ActionDestination: View {
    let action:QuickAction
    @ViewBuilder var body:some View {
        switch action {
        case .split: Editor()
        case .receipt: Editor(itemized:true)
        case .due: DueEditor()
        case .payment: TransferEditor(payment:true)
        case .group: GroupEditor()
        case .plan: PlanEditor()
        }
    }
}
struct AddMenu: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var s: Store
    var body: some View {
        List {
            Section(s.data.menu.title) {
                ForEach(s.data.menu.addOrder,id:\.self) { action in
                    NavigationLink { ActionDestination(action:action) } label: { Label(action.rawValue,systemImage:action.symbol) }
                }
            }
            NavigationLink { TransferEditor() } label: { Label("Record a loan",systemImage:"banknote") }
            NavigationLink { PersonEditor() } label: { Label("Add a person",systemImage:"person.badge.plus") }
            if !s.book.templates.isEmpty {
                Section("Templates") {
                    ForEach(s.book.templates) { t in
                        NavigationLink(t.title.isEmpty ? t.category : t.title) { Editor(template:t) }
                    }.onDelete { offsets in s.update { $0.templates.remove(atOffsets:offsets) } }
                }
            }
        }.navigationTitle("Add").toolbar { Button("Done") { dismiss() } }
    }
}
struct Avatar: View {
    let name: String
    var body: some View {
        let initials = name.split(separator:" ").prefix(2).map { String($0.prefix(1)) }.joined()
        let color = [Color.indigo,.teal,.pink,.orange][Int(name.utf8.first ?? 0) % 4]
        Text(initials.uppercased()).font(.subheadline.bold()).foregroundStyle(color)
            .frame(width:40,height:40).background(color.opacity(0.13),in:Circle()).accessibilityHidden(true)
    }
}
struct PersonRow: View {
    @EnvironmentObject var s: Store
    let p: Person
    var body: some View {
        let a = s.book.balance(p.id)
        HStack {
            Avatar(name:p.name)
            VStack(alignment:.leading) { Text(p.name).font(.headline); Text(p.role).font(.caption).foregroundStyle(.secondary) }
            Spacer()
            VStack(alignment:.trailing) {
                if a != 0 { Text(s.cash(a)).font(.headline).monospacedDigit().foregroundStyle(a > 0 ? Color.teal : .orange) }
                Text(a == 0 ? "Settled" : (a > 0 ? "Owes you" : "You owe")).font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.vertical,3)
    }
}
struct Home: View {
    @EnvironmentObject var s: Store
    @Binding var tab:MainTab
    @State private var settings = false
    private var brandTitle: some View {
        HStack(spacing:7) {
            TallyfoxMark()
            Text(TallyfoxBrand.shortName).font(.system(.title3,design:.rounded,weight:.bold))
                .lineLimit(1).minimumScaleFactor(0.8).accessibilityAddTraits(.isHeader)
        }
    }
    private var ordered:[Person] {
        let amounts = s.book.direct
        return s.book.people.filter { !$0.archived || amounts[$0.id,default:0] != 0 }
            .sorted { abs(amounts[$0.id,default:0]) > abs(amounts[$1.id,default:0]) }
    }
    var body: some View {
        ScrollView {
            VStack(spacing:14) {
                VStack(spacing:20) {
                    HStack {
                        metric(true)
                        Divider().overlay(s.actionInk.opacity(0.22))
                        metric(false)
                    }.fixedSize(horizontal:false,vertical:true)
                    HStack {
                        ForEach(s.data.menu.actions,id:\.self) { action in
                            let primary = action == s.data.menu.actions.first
                            NavigationLink { ActionDestination(action:action) } label: {
                                Label(action.rawValue,systemImage:action.symbol)
                                    .frame(maxWidth:.infinity,minHeight:46)
                                    .background(Color.white.opacity(primary ? 1 : (s.isOrange ? 0.42 : 0.18)),in:.rect(cornerRadius:15))
                                    .foregroundStyle(primary ? (s.isOrange ? TallyfoxOrange.ink : s.accent) : s.actionInk)
                            }
                        }
                    }.font(.subheadline.bold())
                }.foregroundStyle(s.actionInk).padding(18)
                 .background(s.card,in:.rect(cornerRadius:25))
                HStack {
                    Button { settings = true } label: { Label(s.data.demo ? "Sample ledger" : "My ledger",systemImage:"square.stack") }
                    Spacer()
                    NavigationLink { History() } label: { Label("History",systemImage:"clock.arrow.circlepath") }
                }.font(.subheadline.weight(.medium))
                ForEach(s.book.homeBlocks(for:s.data.menu),id:\.self) { block in
                    homeBlock(block)
                }
            }.padding(.horizontal).padding(.bottom)
        }.background(Color(uiColor:.systemGroupedBackground)).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if #available(iOS 26.0, *) {
                ToolbarItem(placement:.topBarLeading) { brandTitle }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement:.topBarLeading) { brandTitle }
            }
            ToolbarItemGroup(placement:.topBarTrailing) {
                Button { s.change { $0.hidden.toggle() } } label: {
                    Image(systemName:s.data.hidden ? "eye.slash" : "eye")
                }.accessibilityLabel(s.data.hidden ? "Show amounts" : "Hide amounts")
                NavigationLink { PersonEditor() } label: { Image(systemName:"person.badge.plus") }.accessibilityLabel("Add a person")
                Button { settings = true } label: { Image(systemName:"gearshape") }.accessibilityLabel("Settings")
            }
        }
        .sheet(isPresented:$settings) { NavigationStack { SettingsScreen() } }
    }
    func metric(_ incoming:Bool) -> some View {
        let value = s.book.direct.values.filter { incoming ? $0 > 0 : $0 < 0 }.reduce(0,+)
        return NavigationLink {
            List(ordered.filter { incoming ? s.book.balance($0.id) > 0 : s.book.balance($0.id) < 0 }) { p in
                NavigationLink { PersonDetail(id:p.id) } label: { PersonRow(p:p) }
            }.navigationTitle(incoming ? "You’re owed" : "You owe")
        } label: {
            VStack(alignment:.leading,spacing:6) {
                Label(incoming ? "You’re owed" : "You owe",systemImage:incoming ? "arrow.down.left" : "arrow.up.right").font(.subheadline)
                Text(s.cash(value)).font(.title.bold()).minimumScaleFactor(0.55).lineLimit(1).monospacedDigit()
            }.frame(maxWidth:.infinity,alignment:.leading)
        }.buttonStyle(.plain)
    }
    @ViewBuilder func homeBlock(_ block:HomeBlock) -> some View {
        switch block {
        case .bills:
            heading(block.rawValue,"All bills",.bills)
            VStack(spacing:10) {
                if s.book.upcoming.isEmpty { NavigationLink("Add a bill") { DueEditor() } }
                ForEach(Array(s.book.upcoming.prefix(2))) { bill in
                    NavigationLink { BillDetail(id:bill.id) } label: { DueRow(b:bill) }.buttonStyle(.plain)
                }
            }.tile()
        case .people:
            heading(block.rawValue,"See all",.people)
            VStack(spacing:9) {
                ForEach(Array(ordered.prefix(3))) { p in
                    NavigationLink { PersonDetail(id:p.id) } label: { PersonRow(p:p) }.buttonStyle(.plain)
                }
                if ordered.isEmpty { NavigationLink("Add a person") { PersonEditor() } }
            }.tile()
        case .groups:
            heading(block.rawValue,"See all",.people)
            let active = s.book.groups.filter { !$0.archived }
            VStack(spacing:10) {
                if active.isEmpty { NavigationLink("Create a group") { GroupEditor() } }
                ForEach(Array(active.prefix(2))) { group in
                    NavigationLink { GroupDetail(id:group.id) } label: {
                        HStack {
                            Label(group.name,systemImage:"person.3.fill")
                            Spacer()
                            Text("\(group.members.count + 1) people").font(.caption).foregroundStyle(.secondary)
                            Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
                        }.frame(minHeight:44)
                    }.buttonStyle(.plain)
                }
            }.tile()
        case .goal:
            heading(block.rawValue,"Together",.together)
            VStack(alignment:.leading,spacing:12) {
                if s.book.target > 0 {
                    LabeledContent(s.book.goal,value:s.cash(s.book.saved)+" / "+s.cash(s.book.target))
                    if !s.data.hidden {
                        ProgressView(value:Double(min(s.book.saved,s.book.target)),total:Double(s.book.target))
                    }
                } else { NavigationLink("Set a savings goal") { PlanEditor() } }
                if !s.book.available.contains(where:{$0.role=="Partner"}) {
                    NavigationLink("Add a partner") { PersonEditor() }
                }
            }.tile()
        case .recent:
            HStack { Text(block.rawValue).font(.title3.bold()); Spacer(); NavigationLink("See all") { History() }.font(.subheadline) }
            VStack(spacing:10) {
                if s.book.recent.isEmpty { NavigationLink("Add an expense") { Editor() } }
                ForEach(Array(s.book.recent.prefix(2))) { e in
                    NavigationLink { EntryScreen(id:e.id) } label: {
                        HStack {
                            VStack(alignment:.leading) {
                                Text(e.title).font(.headline)
                                Text(e.disputed ? "In review" : (e.pending ? "Pending" : e.date.formatted(date:.abbreviated,time:.omitted))).foregroundStyle(.secondary).font(.caption)
                            }
                            Spacer()
                            Text(s.cash(e.total)).monospacedDigit()
                        }.frame(minHeight:44)
                    }.buttonStyle(.plain)
                }
            }.tile()
        }
    }
    func heading(_ name:String,_ action:String,_ index:MainTab) -> some View {
        HStack { Text(name).font(.title3.bold()); Spacer(); Button(action) { tab = index }.font(.subheadline) }
    }
}
extension View {
    func tile() -> some View {
        frame(maxWidth:.infinity).padding(14).background(Color(uiColor:.secondarySystemGroupedBackground),in:.rect(cornerRadius:20))
    }
    func issue(_ message:Binding<String>) -> some View {
        alert("Check this entry",isPresented:Binding(get:{ !message.wrappedValue.isEmpty },set:{if !$0 { message.wrappedValue = "" }})) {
            Button("OK") { message.wrappedValue = "" }
        } message: { Text(message.wrappedValue) }
    }
}
struct CSV: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }
    var text:String
    init(book:Ledger) {
        var rows = [["Date","Type","Description","Group","Person","Paid","Share","Currency","Status"]]
        for e in book.recent {
            let group = book.groups.first { $0.id == e.group }?.name ?? ""
            for id in e.balances.keys.sorted() {
                let paid = Cash.input(e.paid[id,default:0],scale:book.scale)
                let owed = Cash.input(e.owed[id,default:0],scale:book.scale)
                rows.append([e.date.ISO8601Format(),e.kind.rawValue,e.title,group,book.name(id),paid,owed,book.currency,e.disputed ? "Disputed" : (e.pending ? "Pending" : "Recorded")])
            }
        }
        text = rows.map { row in row.map { cell in
            let prefix = "=+-@".contains(cell.clean.prefix(1)) && !cell.clean.isEmpty ? "'" : ""
            return "\"" + prefix + cell.replacingOccurrences(of:"\"",with:"\"\"") + "\""
        }.joined(separator:",") }.joined(separator:"\r\n")
    }
    init(configuration:ReadConfiguration) throws { text = "" }
    func fileWrapper(configuration:WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents:Data(text.utf8)) }
}
struct SettingsScreen: View {
    @EnvironmentObject var s:Store
    @Environment(\.dismiss) var dismiss
    @State private var export = false
    @State private var reset = false
    @State private var backup = false
    @State private var restore = false
    @State private var replacement: Ledger?
    @State private var problem = ""
    var body: some View {
        Form {
            Section {
                Picker("Menu style", selection: Binding(
                    get: { s.data.menu },
                    set: { menu in
                        guard menu != s.data.menu else { return }
                        if !s.change({ $0.selectedMenu = menu.rawValue }) {
                            problem = s.error ?? "Could not save the menu style."
                            s.error = nil
                        }
                    }
                )) {
                    ForEach(MenuPreset.allCases) { menu in
                        Text(menu.title).tag(menu)
                    }
                }
                .pickerStyle(.menu)
            }
            Section("Ledger") {
                Button(s.data.demo ? "Switch to my ledger" : "Try sample ledger") {
                    dismiss(); s.change { $0.demo.toggle() }
                }
                if s.data.demo { Button("Reset samples",role:.destructive) { reset = true } }
                Picker("Currency",selection:Binding(get:{s.book.currency},set:{ value in s.update { $0.currency = value } })) {
                    ForEach(["USD","EUR","GBP","CAD","AUD","JPY"],id:\.self) { Text($0) }
                }.disabled(!s.book.entries.isEmpty || !s.book.bills.isEmpty || s.book.budget+s.book.target+s.book.saved > 0 || !s.book.templates.isEmpty)
                Button("Export records as CSV") { export = true }
            }
            Section {
                Button("Save a backup to Files") { backup = true }
                Button("Restore from Files") { restore = true }
            } header: { Text("Manual backup") } footer: {
                Text("Choose On My iPhone or iCloud Drive. The unencrypted backup includes this ledger’s names, amounts, photos and edit history. Keep it private.")
            }
            Section("Privacy") {
                Toggle("Hide amounts in summaries",isOn:Binding(get:{s.data.hidden},set:{v in s.change { $0.hidden = v }}))
                Toggle("Require device authentication",isOn:Binding(get:{s.data.lock},set:{v in s.authenticate(enable:v)}))
                Text("Person summaries include the balance. A Wi-Fi table shares the current receipt. Backups include the full active ledger.").font(.footnote).foregroundStyle(.secondary)
            }
            Picker("Appearance",selection:Binding(get:{s.data.theme},set:{v in s.change { $0.theme = v }})) {
                Text("System").tag(0); Text("Light").tag(1); Text("Dark").tag(2)
            }
            Picker("Accent",selection:Binding(get:{s.data.tint},set:{v in s.change { $0.tint = v }})) {
                Text("Orange").tag(3); Text("Blue").tag(0); Text("Indigo").tag(1); Text("Teal").tag(2); Text("Pink").tag(4)
            }
            Section {
                HStack(spacing:10) {
                    TallyfoxMark()
                    Text(TallyfoxBrand.fullName).font(.footnote).foregroundStyle(.secondary)
                }.frame(maxWidth:.infinity).listRowBackground(Color.clear)
            }
        }.navigationTitle("Settings").toolbar { Button("Done") { dismiss() } }
        .confirmationDialog("Replace the example ledger?",isPresented:$reset) {
            Button("Reset samples",role:.destructive) { s.change { $0.example = .example() } }
        }
        .fileExporter(isPresented:$export,document:CSV(book:s.book),contentType:.commaSeparatedText,defaultFilename:"Tallyfox-Expenses") { result in
            if case let .failure(e) = result { problem = e.localizedDescription }
        }
        .fileExporter(isPresented:$backup,document:LedgerFile(book:s.book),contentType:.json,defaultFilename:s.data.demo ? "Tallyfox-Sample" : "Tallyfox-Backup") { result in
            if case let .failure(e) = result { problem = e.localizedDescription }
        }
        .fileImporter(isPresented:$restore,allowedContentTypes:[.json]) { result in
            do {
                let file = try result.get()
                let access = file.startAccessingSecurityScopedResource()
                defer { if access { file.stopAccessingSecurityScopedResource() } }
                let size = try file.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
                guard size > 0 && size < 200_000_000 else { throw Problem("Choose a Tallyfox backup under 200 MB.") }
                let ledger = try JSONDecoder().decode(Ledger.self,from:Data(contentsOf:file))
                try ledger.validateRestore()
                replacement = ledger
            } catch { problem = error.localizedDescription }
        }
        .alert("Replace this ledger?",isPresented:Binding(get:{replacement != nil},set:{if !$0 { replacement = nil }})) {
            Button("Replace",role:.destructive) {
                if let book = replacement { s.update { $0 = book } }
            }
            Button("Cancel",role:.cancel) {}
        } message: {
            Text("Restoring \(replacement?.entries.count ?? 0) records replaces the active \(s.data.demo ? "sample" : "personal") ledger. Save a backup of the current ledger first.")
        }
        .issue($problem)
    }
}
struct LedgerFile:FileDocument {
    static var readableContentTypes:[UTType] { [.json] }
    let book: Ledger
    init(book: Ledger) { self.book = book }
    init(configuration:ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw Problem("Cannot read this file.") }
        book = try JSONDecoder().decode(Ledger.self,from:bytes)
        try book.validateRestore()
    }
    func fileWrapper(configuration:WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents:try JSONEncoder().encode(book))
    }
}

#if DEBUG
#Preview("Sample ledger") {
    Root().environmentObject(Store())
}
#endif
