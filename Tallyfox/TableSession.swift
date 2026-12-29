import SwiftUI
import Network
import CoreImage.CIFilterBuiltins
import Darwin

// Only a single receipt and the seat-specific selections reach the temporary guest page.
@MainActor final class TableSession: ObservableObject {
    @Published var address = ""
    @Published var status = ""
    private var listener:NWListener?
    private var seats:[String:String] = [:]
    private var clients:[UUID:NWConnection] = [:]
    private var lifetime:Task<Void,Never>?
    private var draft:Binding<SplitDraft>?
    private var currency = "USD"
    private var scale = 2
    var running:Bool { listener != nil }
    func start(_ binding:Binding<SplitDraft>, currency:String, scale:Int) {
        stop()
        guard let ip = Self.wifiAddress() else { status = "Join trusted Wi-Fi and try again.";return }
        self.currency = currency
        self.scale = scale
        self.draft = binding
        for person in binding.wrappedValue.members where person != myself {
            seats[person] = uid().lowercased()
        }
        do {
            let parameters = NWParameters.tcp
            parameters.requiredInterfaceType = .wifi
            let server = try NWListener(using:parameters,on:.any)
            listener = server
            status = "Opening table…"
            server.stateUpdateHandler = { [weak self,weak server] state in
                Task { @MainActor in
                    guard let self,let server,self.listener === server else { return }
                    switch state {
                    case .ready:
                        if let port = server.port { self.address = "http://\(ip):\(port.rawValue)/";self.status = "" }
                    case .failed(_): self.stop();self.status = "Couldn’t start sharing. Check local network access."
                    case .waiting(_): self.status = "Waiting for local network access…"
                    default: break
                    }
                }
            }
            server.newConnectionHandler = { [weak self, weak server] connection in
                Task { @MainActor in
                    guard let self, let server, self.listener === server else { connection.cancel();return }
                    self.accept(connection)
                }
            }
            server.start(queue:.main)
            lifetime = Task { [weak self] in
                try? await Task.sleep(for:.seconds(1200))
                guard !Task.isCancelled else { return }
                self?.stop()
                self?.status = "Table expired after 20 minutes."
            }
        } catch { stop();status = "Couldn’t start the local table." }
    }
    func stop() {
        lifetime?.cancel(); lifetime = nil
        listener?.cancel(); listener = nil
        clients.values.forEach { $0.cancel() };clients.removeAll()
        seats.removeAll();draft = nil;address = "";status = ""
    }
    private static func wifiAddress() -> String? {
        var first:UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let head = first else { return nil }
        defer { freeifaddrs(head) }
        var ptr:UnsafeMutablePointer<ifaddrs>? = head
        while let p = ptr {
            let item = p.pointee
            ptr = item.ifa_next
            guard String(cString:item.ifa_name) == "en0",let a = item.ifa_addr,Int32(a.pointee.sa_family)==AF_INET else { continue }
            var host = [CChar](repeating:0,count:Int(NI_MAXHOST))
            if getnameinfo(a,socklen_t(a.pointee.sa_len),&host,socklen_t(host.count),nil,0,NI_NUMERICHOST) == 0 {
                return String(cString:host)
            }
        }
        return nil
    }
    func qr(for person:String) -> UIImage? {
        guard let key = seats[person],!address.isEmpty else { return nil }
        let code = CIFilter.qrCodeGenerator()
        code.message = Data((address+key+"/").utf8)
        guard let output = code.outputImage?.transformed(by:CGAffineTransform(scaleX:9,y:9)),
              let cg = CIContext().createCGImage(output,from:output.extent) else { return nil }
        return UIImage(cgImage:cg)
    }
    private func accept(_ connection:NWConnection) {
        guard clients.count < 24 else { connection.cancel();return }
        let id = UUID()
        clients[id] = connection
        connection.start(queue:.main)
        read(id,Data())
        Task { [weak self] in
            try? await Task.sleep(for:.seconds(5))
            self?.clients.removeValue(forKey:id)?.cancel()
        }
    }
    private func read(_ id:UUID,_ buffer:Data) {
        guard let connection = clients[id] else { return }
        connection.receive(minimumIncompleteLength:1,maximumLength:8192) { [weak self] bytes,_,done,error in
            Task { @MainActor in
                guard let self, self.clients[id] != nil else { return }
                var data = buffer
                if let bytes { data.append(bytes) }
                if data.count > 8192 || error != nil { self.clients.removeValue(forKey:id)?.cancel();return }
                if let range = data.range(of:Data([13,10,13,10])) {
                    let header = String(decoding:data[..<range.lowerBound],as:UTF8.self)
                    self.respond(id,header:header)
                } else if done { self.clients.removeValue(forKey:id)?.cancel() }
                else { self.read(id,data) }
            }
        }
    }
    private func respond(_ id:UUID,header:String) {
        guard let connection = clients[id] else { return }
        let lines = header.components(separatedBy:"\r\n")
        let request = (lines.first ?? "").split(separator:" ")
        var code = "404 Not Found", type = "text/plain", body = Data("Table unavailable".utf8)
        let host = String(address.dropFirst(7).dropLast())
        if request.count == 3 && lines.contains(where:{$0.lowercased()=="host: "+host}) {
            let path = request[1].split(separator:"/").map(String.init)
            if let token = path.first,let person = seats.first(where:{$0.value==token})?.key,let draft {
                if request[0]=="GET" && path.count == 1 && request[1].hasSuffix("/") {
                    code = "200 OK";type = "text/html";body = Data(Self.html.utf8)
                } else {
                    let getState = request[0]=="GET" && path == [token,"state"]
                    let approved = lines.contains { $0.lowercased() == "x-calico-claim: 1" } &&
                        lines.contains { $0.lowercased() == "origin: http://"+host }
                    var changed = false
                    if request[0]=="POST" && approved && path.count==4 && path[1]=="item",
                       let i = Int(path[2]),draft.wrappedValue.dishes.indices.contains(i),["yes","no"].contains(path[3]) {
                        var d = draft.wrappedValue
                        if d.dishes[i].owners.contains(person) != (path[3]=="yes") { d.dishes[i].toggle(person) }
                        draft.wrappedValue = d
                        changed = true
                    }
                    if getState || changed {
                        let d = draft.wrappedValue
                        let items:[[String:Any]] = d.dishes.map { dish in
                            ["name":dish.name,"price":dish.price,"mine":dish.owners.contains(person),"count":dish.owners.count]
                        }
                        let share = (try? d.make(scale:scale))?.owed[person]
                        let info:[String:Any] = ["items":items,"currency":currency,"total":share.map{Cash.input($0,scale:scale)} ?? ""]
                        code = "200 OK";type = "application/json";body = (try? JSONSerialization.data(withJSONObject:info)) ?? Data()
                    }
                }
            }
        }
        let headers = ["HTTP/1.1 "+code,"Content-Type: "+type+"; charset=utf-8","Content-Length: \(body.count)",
                       "Connection: close","Cache-Control: no-store","Referrer-Policy: no-referrer","X-Content-Type-Options: nosniff",
                       "Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'","",""]
        connection.send(content:Data(headers.joined(separator:"\r\n").utf8)+body,completion:.contentProcessed { [weak self] _ in
            Task { @MainActor in self?.clients.removeValue(forKey:id)?.cancel() }
        })
    }
    private static let html = #"""
    <!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
    <title>Tallyfox · Dinner</title>
    <style>body{font:17px system-ui;margin:24px auto;max-width:420px;padding:0 18px;color:#28211e;background:#faf8f6}button{display:block;width:100%;border:0;padding:18px;margin:9px 0;border-radius:16px;background:white;color:inherit;text-align:left;font:inherit}button[aria-pressed=true]{background:#ff8246;color:#391906}strong{display:block;margin:20px 0}</style>
    <h1>Dinner table</h1><p>Tap your items. Anyone sharing a dish can claim it too.</p><main></main><strong role="status">Connecting…</strong>
    <script>
    const main=document.querySelector('main'),statusLine=document.querySelector('strong');
    let busy=false;
    async function sync(path){
      if(busy)return;
      busy=true;
      try{
        const r=await fetch(path||'state',path?{method:'POST',headers:{'X-Calico-Claim':'1'}}:{cache:'no-store'});
        if(!r.ok)throw Error();
        const data=await r.json();
        data.items.forEach((x,i)=>{
          const b=main.children[i]||document.createElement('button');
          b.textContent=(x.mine?'✓ ':'')+x.name+' · '+data.currency+' '+x.price+' · '+(x.count?x.count+' sharing':'Unclaimed');
          b.setAttribute('aria-pressed',String(x.mine));
          b.onclick=()=>sync('item/'+i+'/'+(x.mine?'no':'yes'));
          if(!b.parentNode)main.appendChild(b);
        });
        statusLine.textContent=data.total?'Your share including tax and tip · '+data.currency+' '+data.total:'Waiting for the remaining items';
      }catch{statusLine.textContent='Table offline. Check with your host.'}
      finally{busy=false}
    }
    sync(); setInterval(()=>{if(!document.hidden)sync()},2500);
    </script></html>
    """#
}
struct TableInvite: View {
    @EnvironmentObject var s:Store
    @Environment(\.scenePhase) var phase
    @StateObject private var session = TableSession()
    @State private var guest = ""
    @Binding var draft:SplitDraft
    var body: some View {
        Section {
            if session.running {
                Picker("Code for",selection:$guest) {
                    ForEach(draft.members.filter { $0 != myself },id:\.self) { id in Text(s.book.name(id)).tag(id) }
                }
                if let qr = session.qr(for:guest) {
                    Image(uiImage:qr).interpolation(.none).resizable().scaledToFit()
                        .frame(width:180,height:180).padding(16).background(.white).frame(maxWidth:.infinity)
                        .accessibilityLabel("Guest invitation for "+s.book.name(guest))
                }
                Button("Stop sharing",role:.destructive) { session.stop() }
            } else {
                Button("Start Wi-Fi table",systemImage:"qrcode") {
                    guest = draft.members.first { $0 != myself } ?? ""
                    session.start($draft,currency:s.book.currency,scale:s.book.scale)
                }.disabled(draft.dishes.contains { $0.name.clean.isEmpty || (Cash.parse($0.price,scale:s.book.scale) ?? 0) <= 0 })
            }
            if !session.status.isEmpty { Text(session.status) }
        } footer: {
            Text("Use trusted Wi-Fi only. Local HTTP is unencrypted. Anyone with a seat’s code can see item names and prices and change that seat’s claims. Keep this screen open. Closing it, leaving the app or reaching 20 minutes ends sharing.")
        }
        .onDisappear { session.stop() }
        .onChange(of:phase) { _,value in if value == .background { session.stop() } }
    }
}
