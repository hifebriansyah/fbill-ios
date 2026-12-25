import SwiftUI

@MainActor @Observable
final class AppModel {
    private(set) var api: Api
    private let photos: Photos

    private(set) var me: Me?
    private(set) var month = Day.month
    private(set) var months: [String] = []
    private(set) var bills: [Bill] = []
    private(set) var loaded = false
    var query = "" { didSet { if query != oldValue { load(wait: true) } } }
    /// What is going on, for example "Reading the bill…".
    private(set) var working: String?
    var error: String?
    /// Photos on this phone that are not sent yet.
    private(set) var unsent = 0
    /// The bill that is open.
    var open: Bill?
    private(set) var busy = false
    var openError: String?

    private var loading: Task<Void, Never>?
    private var job: Task<Void, Never>?

    var signedIn: Bool { api.key != nil }
    var searching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    init(photos: Photos = Photos()) {
        self.photos = photos
        var key = Key.value
        #if DEBUG
        if let test = ProcessInfo.processInfo.environment["FBILL_TOKEN"] { key = test }
        #endif
        api = Api(key: key)
        unsent = photos.list.count
    }

    /// Runs `job` and gives the text to show when it did not work. A key that no longer works leads to the sign-in.
    private func problem(_ job: () async throws -> Void) async -> String? {
        let started = signedIn
        do {
            try await job()
            return nil
        } catch let no as Refused {
            if no.status == 401, started {
                if signedIn { signedOut() }
                return nil
            }
            return no.text
        } catch {
            return Task.isCancelled || error is CancellationError ? nil : "No connection. Please try again."
        }
    }

    // MARK: signing in and out

    func finish(_ signIn: SignIn, _ answer: URL) async {
        guard let code = signIn.code(in: answer) else {
            error = "The sign-in did not work. Please try again."
            return
        }
        working = "Signing in…"
        error = await problem {
            let key = try await api.token(code: code, verifier: signIn.verifier)
            Key.value = key
            api.key = key
        }
        working = nil
        refresh()
    }

    private func signedOut() {
        job?.cancel()
        loading?.cancel()
        Key.value = nil
        api.key = nil
        (me, open, working, bills, months, loaded, month) = (nil, nil, nil, [], [], false, Day.month)
        query = ""
    }

    func signOut() async {
        photos.clear()
        unsent = 0
        _ = await problem { try await api.logout() } // the key is dropped here in any case
        signedOut()
    }

    func forget() async {
        error = await problem {
            try await api.forget()
            photos.clear()
            unsent = 0
            signedOut()
        }
    }

    // MARK: the list

    /// When the app comes to the front.
    func refresh() {
        guard signedIn else { return }
        error = nil
        load()
        work()
    }

    private func fetch() async throws {
        let (text, asked) = (query.trimmingCharacters(in: .whitespaces), month)
        let page = try await text.isEmpty ? api.month(asked) : api.search(text)
        guard text == query.trimmingCharacters(in: .whitespaces), asked == month, signedIn else { return }
        (bills, months, loaded) = (page.bills, page.months.map(\.month), true)
    }

    func load(wait: Bool = false) {
        guard signedIn else { return }
        loading?.cancel()
        loading = Task {
            if wait { try? await Task.sleep(for: .milliseconds(250)) }
            if Task.isCancelled { return }
            if let text = await problem(fetch) { error = text }
        }
    }

    func go(_ to: String) {
        month = to
        load()
    }

    // MARK: photos

    func add(_ picture: Data?) async {
        do {
            if let picture, try await photos.add(picture) { error = nil } else { error = "This picture could not be opened." }
        } catch {
            self.error = "The photo could not be kept. Is the phone full?"
        }
        unsent = photos.list.count
        work()
    }

    /// Sends the photos of the queue and has them scanned, one after the other. Then the ones that waited for another day.
    func work() {
        guard signedIn, job == nil else { return }
        job = Task {
            let text = await problem(sendAndScan)
            job = nil
            working = nil
            unsent = photos.list.count
            if let text {
                error = text
                load()
            } else if unsent > 0, !Task.isCancelled {
                work() // added in the last moment
            }
        }
    }

    private func sendAndScan() async throws {
        me = try await api.me()
        var new: [Bill] = []
        while let file = photos.list.first {
            unsent = photos.list.count
            working = unsent > 1 ? "Sending a photo (\(unsent) left)…" : "Sending the photo…"
            let bill: Bill
            do {
                bill = try await api.add(Data(contentsOf: file))
            } catch let no as Refused where no.status == 400 || no.status == 413 { // it will never be taken
                photos.remove(file)
                throw no
            }
            photos.remove(file)
            unsent = photos.list.count
            if let read = try await scan(bill.id, "Reading the bill…") { new.append(read) }
        }
        for bill in try await api.waiting() {
            if try await scan(bill.id, "Reading a saved photo…") == nil { break }
        }
        if let last = new.last {
            query = ""
            month = String(last.date.prefix(7))
        }
        working = nil
        try await fetch()
        if new.count == 1, open == nil {
            openError = nil
            open = new[0]
        }
    }

    /// nil when there are no scans left today: the photo is on the server and is scanned on another day.
    private func scan(_ id: String, _ words: String) async throws -> Bill? {
        if me?.scans_left == 0 { return nil }
        working = words
        let result = await Task { try await api.scan(id) }.result
        if let now = try? await api.me() { me = now }
        return try result.get()
    }

    // MARK: one bill

    func open(_ id: String) async {
        error = await problem {
            let bill = try await api.bill(id)
            openError = nil
            open = bill
        }
    }

    func type() {
        openError = nil
        open = Bill()
    }

    private func act(_ change: () async throws -> Void) async {
        if busy { return }
        (busy, openError) = (true, nil)
        openError = await problem(change)
        busy = false
        load()
    }

    func save(_ bill: Bill) async {
        await act {
            month = try await String(api.save(bill).date.prefix(7))
            open = nil
        }
    }

    func delete(_ id: String) async {
        await act {
            try await api.delete(id)
            open = nil
        }
    }

    func rescan(_ id: String) async {
        await act { open = try await scan(id, "Reading the bill…") ?? open }
        working = nil
    }
}
