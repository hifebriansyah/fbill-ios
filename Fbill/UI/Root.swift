import AuthenticationServices
import PhotosUI
import SwiftUI

struct Root: View {
    @Bindable var model: AppModel
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if model.signedIn { Home(model: model) } else { Welcome(model: model) }
        }
        .foregroundStyle(Color.ink).background(Color.paper.ignoresSafeArea())
        .onChange(of: phase, initial: true) { if phase == .active { model.refresh() } }
    }
}

struct Logo: View {
    var size: CGFloat
    var body: some View {
        Image("receipt-text").resizable().frame(width: size / 2, height: size / 2).foregroundStyle(Color.card)
            .frame(width: size, height: size).background(Color.main, in: .rect(cornerRadius: size * 0.23)).accessibilityHidden(true)
    }
}

private struct Welcome: View {
    let model: AppModel
    @Environment(\.webAuthenticationSession) private var browser

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Logo(size: 72)
                Text("fbill").font(.title(.largeTitle)).accessibilityAddTraits(.isHeader)
                Text("Take a photo of a bill. fbill reads the shop, the date, the items and the total, and keeps them online with the photo.")
                if let working = model.working {
                    Text(working).fontWeight(.semibold)
                } else {
                    Button("Sign in with Google") { Task { await signIn() } }.buttonStyle(.box(main: true))
                }
                if let error = model.error { Text(error).fontWeight(.semibold).foregroundStyle(Color.bad) }
                Text("Only you see your bills.").font(.subheadline).foregroundStyle(Color.muted)
                Link("What is kept, and where", destination: URL(string: "\(Api.server)/privacy")!).foregroundStyle(Color.accentRed).font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            }
            .multilineTextAlignment(.center).frame(maxWidth: 380).padding(24).frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center)
    }

    private func signIn() async {
        model.error = nil
        let start = SignIn()
        do {
            await model.finish(start, try await browser.authenticate(using: start.page, callbackURLScheme: "fbill"))
        } catch let no as ASWebAuthenticationSessionError where no.code == .canceledLogin {
            // closed by the person
        } catch {
            model.error = "The sign-in page could not be opened. Please try again."
        }
    }
}

private struct Home: View {
    @Bindable var model: AppModel
    @State private var account = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                top.padding(.bottom, 12)
                Add(model: model)
                if let working = model.working {
                    Note(working).padding(.top, 10)
                } else if model.unsent > 0 {
                    Note(text: model.unsent == 1 ? "1 photo is not sent yet." : "\(model.unsent) photos are not sent yet.") {
                        Button("Send") { model.error = nil; model.work() }.buttonStyle(.box())
                    }.padding(.top, 10)
                }
                if let error = model.error {
                    Note(text: error, bad: true) { Button { model.error = nil } label: { Icon("x") }.buttonStyle(RoundStyle(plain: true)).accessibilityLabel("Close") }.padding(.top, 10)
                }
                month.padding(.top, 20)
                ForEach(days, id: \.day) { day, bills in
                    Text(Day.name(day, year: model.searching)).font(.subheadline.weight(.semibold)).foregroundStyle(Color.muted).padding(.top, 14).padding(.bottom, 6)
                    VStack(spacing: 0) {
                        ForEach(bills) { bill in
                            if bill.id != bills.first?.id { Rectangle().fill(Color.line).frame(height: 1) }
                            Button { Task { await model.open(bill.id) } } label: { BillRow(bill: bill) }.buttonStyle(.plain)
                        }
                    }
                    .card()
                }
                if model.bills.isEmpty, model.loaded {
                    Text(model.searching ? "Nothing found." : "No bills in this month.").foregroundStyle(Color.muted).frame(maxWidth: .infinity).padding(.vertical, 40)
                }
            }
            .padding(16).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.immediately)
        .refreshable { model.refresh() }
        .sheet(isPresented: $account) { Account(model: model) }
        .fullScreenCover(item: $model.open) { BillPage(model: model, bill: $0).id($0) }
    }

    private var days: [(day: String, bills: [Bill])] {
        Dictionary(grouping: model.bills, by: \.date).sorted { $0.key > $1.key }.map { ($0.key, $0.value) }
    }

    private var top: some View {
        HStack(spacing: 10) {
            Logo(size: 32)
            Text("fbill").font(.title(.title2)).accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                Icon("search", size: 18).foregroundStyle(Color.muted)
                TextField("Shop or item", text: $model.query, prompt: Text("Shop or item").foregroundStyle(Color.muted)).submitLabel(.search).autocorrectionDisabled().accessibilityLabel("Search bills")
                if model.searching { Button { model.query = "" } label: { Icon("x", size: 18).frame(width: 30, height: 44) }.accessibilityLabel("Clear the search") }
            }
            .fieldBox(radius: 23)
            Button { account = true } label: { Text(model.me?.email.prefix(1).uppercased() ?? " ").fontWeight(.bold) }.buttonStyle(RoundStyle()).accessibilityLabel("Your account")
        }
    }

    private var month: some View {
        HStack {
            let (older, newer) = (Day.step(model.months, from: model.month, back: true), Day.step(model.months, from: model.month, back: false))
            if !model.searching { Button { model.go(older!) } label: { Icon("chevron-left") }.buttonStyle(RoundStyle()).disabled(older == nil).accessibilityLabel("Month before") }
            VStack(spacing: 2) {
                Text(model.searching ? "Found" : Day.monthName(model.month)).font(.title(.title2)).accessibilityAddTraits(.isHeader)
                Text("\(rupiah(model.bills.reduce(0) { $0 + $1.total })) · \(bills(model.bills.count))").fontWeight(.semibold)
            }
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            if !model.searching { Button { model.go(newer!) } label: { Icon("chevron-right") }.buttonStyle(RoundStyle()).disabled(newer == nil).accessibilityLabel("Month after") }
        }
    }
}

private struct BillRow: View {
    let bill: Bill

    var body: some View {
        HStack(spacing: 12) {
            Text(bill.shop.isEmpty ? "Bill" : bill.shop).fontWeight(.semibold).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            switch bill.status {
            case .read: Text(rupiah(bill.total))
            case .waiting: tag("Not scanned yet")
            case .failed: tag("Could not be read")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 52).contentShape(.rect)
    }

    private func tag(_ text: String) -> some View { Text(text).font(.footnote).padding(.horizontal, 8).padding(.vertical, 3).background(Color.warn, in: .rect(cornerRadius: 8)) }
}

private struct Add: View {
    let model: AppModel
    @State private var camera = false
    @State private var picking = false
    @State private var picked: [PhotosPickerItem] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { camera = true } label: { HStack { Icon("camera"); Text("Take a photo") } }.buttonStyle(.box(main: true, wide: true))
            }
            HStack(spacing: 10) {
                Button { picking = true } label: { HStack { Icon("image"); Text("Photos") } }.buttonStyle(.box(wide: true))
                Button { model.type() } label: { HStack { Icon("plus"); Text("Type it") } }.buttonStyle(.box(wide: true))
            }
            if let left = model.me?.scans_left {
                Text(left == 0 ? "No scans left today. New photos are saved and scanned after 07:00 (Jakarta)." : left == 1 ? "1 scan left today." : "\(left) scans left today.")
                    .font(.subheadline).foregroundStyle(Color.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).card(padding: 14)
        .fullScreenCover(isPresented: $camera) { Camera { photo in Task { await model.add(photo) } }.ignoresSafeArea() }
        .photosPicker(isPresented: $picking, selection: $picked, maxSelectionCount: 20, matching: .images)
        .onChange(of: picked) {
            let items = picked
            if items.isEmpty { return }
            picked = []
            Task { for item in items { await model.add(try? await item.loadTransferable(type: Data.self)) } }
        }
    }
}

/// The system's camera screen.
private struct Camera: UIViewControllerRepresentable {
    let onPhoto: (Data?) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let camera = UIImagePickerController()
        camera.sourceType = .camera
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let camera: Camera
        init(_ camera: Camera) { self.camera = camera }

        func imagePickerController(_: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            camera.dismiss()
            camera.onPhoto((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95))
        }

        func imagePickerControllerDidCancel(_: UIImagePickerController) { camera.dismiss() }
    }
}

private struct Account: View {
    let model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var forgetting = false
    @State private var leaving = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Your account").font(.title(.title2)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { dismiss() } label: { Icon("x") }.buttonStyle(RoundStyle()).accessibilityLabel("Close")
                }
                if let me = model.me { Text("Signed in as \(me.email)") }
                Link("What is kept, and where", destination: URL(string: "\(Api.server)/privacy")!).foregroundStyle(Color.accentRed).font(.subheadline.weight(.semibold)).frame(minHeight: 44)
                Button { if model.unsent > 0 { leaving = true } else { signOut() } } label: { HStack { Icon("log-out"); Text("Sign out") } }.buttonStyle(.box(wide: true))
                Button { forgetting = true } label: { HStack { Icon("trash-2"); Text("Delete everything") } }.buttonStyle(.box(danger: true, wide: true))
            }
            .padding(20)
        }
        .foregroundStyle(Color.ink).presentationBackground(Color.card).presentationDetents([.medium, .large])
        .alert("Delete all your bills and photos, and sign out your phones?", isPresented: $forgetting) {
            Button("Keep", role: .cancel) {}
            Button("Delete", role: .destructive) { dismiss(); Task { await model.forget() } }
        } message: { Text("This cannot be undone.") }
        .alert("Some photos are not sent yet. They are deleted when you sign out.", isPresented: $leaving) {
            Button("Keep", role: .cancel) {}
            Button("Sign out", role: .destructive) { signOut() }
        }
    }

    private func signOut() {
        dismiss()
        Task { await model.signOut() }
    }
}
