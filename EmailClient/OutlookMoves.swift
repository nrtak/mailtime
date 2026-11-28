import Foundation

enum OutlookFolder: String, CaseIterable, Codable, Identifiable {
    case inbox, junkemail, archive
    var id: Self { self }
    var title: String {
        switch self {
        case .inbox: return "Inbox"
        case .junkemail: return "Junk"
        case .archive: return "Archive"
        }
    }
}

struct OutlookMove: Codable, Identifiable {
    enum Phase: String, Codable {
        case queued, verifying, retry, confirmed, changed, unavailable
    }

    let id: String
    let subject: String
    let source: OutlookFolder
    let sourceID: String
    let destination: OutlookFolder
    var operationID: UUID? = UUID()
    var destinationID: String?
    var observedID: String?
    var observedName: String?
    var lastDownloaded: OutlookLetter?
    var acknowledged: Bool?
    var phase: Phase = .queued
    var checked: Date = .distantPast

    // Persist .verifying before a POST. Only a never-submitted request may be sent automatically.
    mutating func observe(_ parent: String?) -> Bool {
        checked = Date()
        if parent != observedID { observedName = nil; acknowledged = nil }
        observedID = parent
        guard let parent else { phase = .unavailable; return false }
        if parent == destinationID { phase = .confirmed; return false }
        if phase == .queued && parent == sourceID { return true }
        if (phase == .verifying || phase == .retry) && parent == sourceID { phase = .retry }
        else { phase = .changed }
        return false
    }

    var pending: Bool { phase == .queued || phase == .verifying }

    func matches(_ other: OutlookMove) -> Bool {
        id == other.id && operationID == other.operationID && phase == other.phase && checked == other.checked &&
            sourceID == other.sourceID && destination == other.destination
    }

    func needsLocationCheck(folderID: String, listed: Bool) -> Bool {
        guard !pending else { return false }
        if listed { return observedID != folderID }
        return observedID == folderID
    }
}

struct OutlookMoveError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
    init(_ message: String) { self.message = message }
}

struct OutlookMoveAPI {
    let token: String
    let http: URLSession

    private struct Position: Decodable { let id: String; let parentFolderId: String }
    private struct Folder: Decodable { let id: String }

    private func request(_ resource: String, id: String, suffix: String = "", fields: String? = nil) throws -> URLRequest {
        let safe = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_~")
        guard !id.isEmpty, id != ".", id != "..", let encoded = id.addingPercentEncoding(withAllowedCharacters: safe),
              var url = URLComponents(string: "https://graph.microsoft.com/v1.0/me/" + resource + "/" + encoded + suffix)
        else { throw OutlookMoveError("Invalid Microsoft mailbox identifier.") }
        if let fields { url.queryItems = [URLQueryItem(name: "$select", value: fields)] }
        guard let endpoint = url.url else { throw OutlookMoveError("Invalid Microsoft mailbox address.") }
        var req = URLRequest(url: endpoint)
        req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        req.setValue("IdType=\"ImmutableId\"", forHTTPHeaderField: "Prefer")
        return req
    }

    private func result(_ req: URLRequest, expecting: Int, missingAllowed: Bool = false) async throws -> Data? {
        let (data, response) = try await http.data(for: req)
        switch (response as? HTTPURLResponse)?.statusCode {
        case expecting: return data
        case 404 where missingAllowed: return nil
        case 401, 403: throw OutlookMoveError("Reconnect with Microsoft to check your mail permissions.")
        case 429: throw OutlookMoveError("Microsoft is limiting requests. Refresh again later.")
        default: throw OutlookMoveError("Microsoft could not confirm the message location. Refresh to check again.")
        }
    }

    func folderID(_ folder: OutlookFolder) async throws -> String {
        let req = try request("mailFolders", id: folder.rawValue, fields: "id")
        guard let data = try await result(req, expecting: 200) else { throw OutlookMoveError("Folder unavailable.") }
        let id = try JSONDecoder().decode(Folder.self, from: data).id
        guard !id.isEmpty else { throw OutlookMoveError("Missing Microsoft folder identifier.") }
        return id
    }

    private func parent(_ data: Data, id: String) throws -> String {
        let position = try JSONDecoder().decode(Position.self, from: data)
        guard position.id == id, !position.parentFolderId.isEmpty else { throw OutlookMoveError("Microsoft returned an unexpected message.") }
        return position.parentFolderId
    }

    func locate(_ id: String) async throws -> String? {
        let req = try request("messages", id: id, fields: "id,parentFolderId")
        guard let data = try await result(req, expecting: 200, missingAllowed: true) else { return nil }
        return try parent(data, id: id)
    }

    func folderName(_ id: String) async throws -> String? {
        struct Name: Decodable { let displayName: String }
        let req = try request("mailFolders", id: id, fields: "displayName")
        guard let data = try await result(req, expecting: 200, missingAllowed: true) else { return nil }
        return try JSONDecoder().decode(Name.self, from: data).displayName
    }

    func submit(_ id: String, destination: String) async throws -> String {
        var req = try request("messages", id: id, suffix: "/move")
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONEncoder().encode(["destinationId": destination])
        guard let data = try await result(req, expecting: 201) else { throw OutlookMoveError("Move awaiting confirmation.") }
        return try parent(data, id: id)
    }
}

extension OutlookCache {
    static func validateFolder(_ page: [OutlookLetter], expected: String) throws {
        guard !expected.isEmpty, page.allSatisfy({ $0.parentFolderID == expected }) else {
            throw OutlookMoveError("The folder changed during refresh. Refresh again to update the downloaded messages.")
        }
    }

    mutating func dismiss(_ move: OutlookMove) throws {
        guard let stored = moves?[move.id], stored.matches(move),
              stored.phase != .verifying, stored.phase != .confirmed else {
            throw OutlookMoveError("This move has changed. Check its current status.")
        }
        if stored.phase != .queued {
            moves?[move.id]?.acknowledged = true
        } else {
            clearOtherListings(move.id, keeping: stored.source)
            moves?[move.id] = nil
        }
    }
    func letters(in folder: OutlookFolder) -> [OutlookLetter] {
        let page = folder == .inbox ? messages : otherPages?[folder.rawValue] ?? []
        return page.filter { mail in
            guard let move = moves?[mail.id] else { return true }
            if move.phase == .unavailable { return false }
            let parent = move.observedID ?? move.sourceID
            return mail.parentFolderID == parent
        }
    }

    mutating func setPage(_ page: [OutlookLetter], folder: OutlookFolder, at date: Date) {
        // A listing can lag a point lookup. Keep the known copy until the point lookup
        // reconciles it, even if the provider's first page no longer contains it.
        let listed = Set(page.map(\.id))
        let retained = letters(in: folder).filter { mail in
            guard !listed.contains(mail.id), let receipt = moves?[mail.id] else { return false }
            return receipt.observedID == mail.parentFolderID || receipt.pending
        }
        let merged = (page + retained).sorted { $0.received > $1.received }
        if folder == .inbox { messages = merged; checked = date }
        else {
            if otherPages == nil { otherPages = [:] }
            otherPages?[folder.rawValue] = merged
        }
        if folderChecks == nil { folderChecks = [:] }
        folderChecks?[folder.rawValue] = date
    }

    mutating func enqueue(_ id: String, from source: OutlookFolder, to destination: OutlookFolder) throws {
        let knownSource = folderIDs?[source.rawValue]
        guard source != destination, moves?.values.contains(where: { $0.pending }) != true,
              let mail = letters(in: source).first(where: { $0.id == id }),
              let parent = mail.parentFolderID, !parent.isEmpty,
              knownSource == nil || knownSource == parent else {
            throw OutlookMoveError("Refresh this folder and check the message location before moving it.")
        }
        if moves == nil { moves = [:] }
        if folderIDs == nil { folderIDs = [:] }
        clearOtherListings(id, keeping: source)
        folderIDs?[source.rawValue] = parent
        moves?[id] = OutlookMove(id: id, subject: mail.subject, source: source, sourceID: parent,
                                 destination: destination, lastDownloaded: mail)
    }

    private mutating func clearOtherListings(_ id: String, keeping source: OutlookFolder) {
        for folder in OutlookFolder.allCases where folder != source {
            if folder == .inbox { messages.removeAll { $0.id == id } }
            else { otherPages?[folder.rawValue]?.removeAll { $0.id == id } }
        }
    }

    func displayFolder(_ parent: String?, for move: OutlookMove) -> String {
        if let parent {
            if parent == move.sourceID { return move.source.title }
            if parent == move.destinationID { return move.destination.title }
            if let known = OutlookFolder.allCases.first(where: { folderIDs?[$0.rawValue] == parent }) { return known.title }
        }
        return move.observedName ?? "another Outlook folder"
    }

    func status(of move: OutlookMove) -> String {
        switch move.phase {
        case .queued: return "Waiting to move to " + move.destination.title
        case .verifying: return "Waiting for Outlook to confirm the move"
        case .retry: return "Outlook still shows this message in " + move.source.title + ". You can retry the move."
        case .confirmed: return "Move to " + move.destination.title + " confirmed by Outlook"
        case .changed: return "Requested " + move.destination.title + " · Outlook now shows this message in " + displayFolder(move.observedID, for: move)
        case .unavailable: return "Outlook can no longer find this message in this mailbox"
        }
    }

    // A failed persist must abort the operation before the next network write.
    mutating func reconcile(_ original: OutlookMove, folderID: (OutlookFolder) async throws -> String,
                            locate: (String) async throws -> String?, submit: (String, String) async throws -> String,
                            persist: (OutlookCache) throws -> Void) async throws {
        var move = original
        guard let stored = moves?[move.id], stored.matches(move) else { return }
        if move.destinationID == nil {
            let resolved = try await folderID(move.destination)
            move.destinationID = resolved
            if folderIDs == nil { folderIDs = [:] }
            folderIDs?[move.destination.rawValue] = resolved
        }
        guard let destination = move.destinationID else { throw OutlookMoveError("The destination is unavailable.") }
        let parent = try await locate(move.id)
        if move.observe(parent) {
            move.phase = .verifying
            moves?[move.id] = move
            try persist(self)
            try Task.checkCancellation()
            let reported = try await submit(move.id, destination)
            _ = move.observe(reported)
        }
        let cached = OutlookFolder.allCases.compactMap { folder in
            (folder == .inbox ? messages : otherPages?[folder.rawValue] ?? []).first { $0.id == move.id }
        }
        let copy = cached.first { $0.parentFolderID == move.observedID } ?? cached.first ?? move.lastDownloaded
        move.lastDownloaded = move.phase == .unavailable || move.phase == .changed ? copy : nil
        moves?[move.id] = move
        if let parent = move.observedID,
           let folder = OutlookFolder.allCases.first(where: { folderIDs?[$0.rawValue] == parent }),
           var mail = copy {
            mail.parentFolderID = parent
            for f in OutlookFolder.allCases {
                if f == .inbox { messages.removeAll { $0.id == move.id } }
                else { otherPages?[f.rawValue]?.removeAll { $0.id == move.id } }
            }
            if folder == .inbox { messages.append(mail); messages.sort { $0.received > $1.received } }
            else {
                if otherPages == nil { otherPages = [:] }
                otherPages?[folder.rawValue, default: []].append(mail)
                otherPages?[folder.rawValue]?.sort { $0.received > $1.received }
            }
        }
        try persist(self)
    }
}
