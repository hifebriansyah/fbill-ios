import SwiftUI

/// One bill: the photo, and everything that was read, to correct.
struct BillPage: View {
    let model: AppModel
    let bill: Bill

    private struct Line: Identifiable {
        let id = UUID()
        var name = "", quantity = "1", amount = ""
        var item: Item { Item(name: name.trimmingCharacters(in: .whitespaces), quantity: toQuantity(quantity), amount: toAmount(amount)) }
    }

    @State private var shop: String
    @State private var date: Date
    @State private var total: String
    @State private var lines: [Line]
    @State private var photo: UIImage?
    @State private var big = false
    @State private var deleting = false
    @State private var leaving = false
    @FocusState private var writing: Bool

    init(model: AppModel, bill: Bill) {
        (self.model, self.bill) = (model, bill)
        _shop = State(initialValue: bill.shop)
        _date = State(initialValue: Day.date(bill.date))
        _total = State(initialValue: bill.total == 0 ? "" : amount(bill.total))
        _lines = State(initialValue: bill.items.map { Line(name: $0.name, quantity: quantity($0.quantity), amount: $0.amount == 0 ? "" : amount($0.amount)) })
    }

    private var sum: Int { lines.reduce(0) { $0 + $1.item.amount } }

    private var now: Bill {
        var new = bill
        (new.shop, new.date, new.total, new.items) = (shop.trimmingCharacters(in: .whitespaces), Day.text(date), toAmount(total), lines.map(\.item))
        return new
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(bill.id.isEmpty ? "New bill" : "Bill").font(.title(.title2)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { if now == bill { model.open = nil } else { leaving = true } } label: { Icon("x") }.buttonStyle(RoundStyle()).accessibilityLabel("Close")
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            ScrollView { content.padding(.horizontal, 16).padding(.bottom, 16) }.scrollDismissesKeyboard(.interactively)
            if let error = model.openError { Text(error).fontWeight(.semibold).foregroundStyle(Color.bad).padding(12) }
            Rectangle().fill(Color.line).frame(height: 1)
            bottom.padding(.horizontal, 16).padding(.vertical, 10)
        }
        .frame(maxWidth: 700).frame(maxWidth: .infinity).foregroundStyle(Color.ink).background(Color.paper.ignoresSafeArea())
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { writing = false } } }
        .task { if bill.photo, let data = try? await model.api.photo(bill.id) { photo = UIImage(data: data) } }
        .fullScreenCover(isPresented: $big) { if let photo { BigPhoto(photo: photo) } }
        .alert("Delete this bill and its photo?", isPresented: $deleting) {
            Button("Keep", role: .cancel) {}
            Button("Delete", role: .destructive) { Task { await model.delete(bill.id) } }
        } message: { Text("This cannot be undone.") }
        .alert("Close without saving your changes?", isPresented: $leaving) {
            Button("Keep", role: .cancel) {}
            Button("Close", role: .destructive) { model.open = nil }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch bill.status {
            case .waiting: Note("This photo is not scanned yet. You can also fill it in yourself.")
            case .failed: Note("No bill could be read on this photo. You can scan it again or fill it in yourself.")
            case .read: EmptyView()
            }
            if bill.photo {
                Button { big = true } label: {
                    ZStack {
                        Color.hover
                        if let photo { Image(uiImage: photo).resizable().scaledToFit() }
                    }
                    .frame(height: 240).clipShape(.rect(cornerRadius: 10))
                }
                .buttonStyle(.plain).disabled(photo == nil).accessibilityLabel("Photo of the bill")
            }
            named("Shop") { TextField("", text: $shop).autocorrectionDisabled().focused($writing).fieldBox().accessibilityLabel("Shop") }
            HStack(alignment: .bottom, spacing: 12) {
                named("Date") {
                    DatePicker("Date", selection: $date, displayedComponents: .date).labelsHidden().environment(\.timeZone, .gmt).environment(\.calendar, Day.calendar)
                        .environment(\.locale, Locale(identifier: "en_GB")).frame(minHeight: 46)
                }
                named("Total (Rp)") { TextField(amount(sum), text: $total).keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($writing).fieldBox().accessibilityLabel("Total in rupiah") }
            }
            HStack {
                Text("Items").fontWeight(.semibold)
                Spacer()
                if !lines.isEmpty { Text("Together \(rupiah(sum))").font(.subheadline).foregroundStyle(Color.muted) }
            }
            .padding(.top, 4)
            ForEach($lines) { $line in
                VStack(spacing: 6) {
                    TextField("Item", text: $line.name).autocorrectionDisabled().focused($writing).fieldBox()
                    HStack(spacing: 6) {
                        TextField("1", text: $line.quantity).keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($writing).fieldBox().frame(maxWidth: 100).accessibilityLabel("How many")
                        TextField("Rp", text: $line.amount).keyboardType(.decimalPad).multilineTextAlignment(.trailing).focused($writing).fieldBox().accessibilityLabel("Price of the line")
                        Button { lines.removeAll { $0.id == line.id } } label: { Icon("x") }.buttonStyle(RoundStyle(plain: true)).accessibilityLabel("Remove this item")
                    }
                    Rectangle().fill(Color.line).frame(height: 1).padding(.top, 4)
                }
            }
            Button { lines.append(Line()) } label: { HStack { Icon("plus"); Text("Add an item") } }.buttonStyle(.box())
        }
    }

    private var bottom: some View {
        HStack(spacing: 10) {
            if !bill.id.isEmpty { Button { deleting = true } label: { Icon("trash-2").foregroundStyle(Color.bad) }.buttonStyle(RoundStyle()).accessibilityLabel("Delete this bill") }
            Spacer()
            if bill.photo, bill.status != .read {
                Button { Task { await model.rescan(bill.id) } } label: { HStack { Icon("refresh-cw"); Text("Scan again") } }.buttonStyle(.box()).disabled(model.me?.scans_left == 0)
            }
            Button(model.busy ? "Wait…" : "Save") {
                writing = false
                var new = now
                if total.trimmingCharacters(in: .whitespaces).isEmpty { new.total = sum }
                Task { await model.save(new) }
            }.buttonStyle(.box(main: true))
        }
        .disabled(model.busy)
    }

    private func named(_ label: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.subheadline).foregroundStyle(Color.muted).accessibilityHidden(true)
            content()
        }
    }
}

/// The photo on the whole screen, to zoom with two fingers or a double tap.
private struct BigPhoto: View {
    let photo: UIImage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Zoom(photo: photo).ignoresSafeArea().background(Color.black.ignoresSafeArea())
            .overlay(alignment: .topTrailing) { Button { dismiss() } label: { Icon("x") }.buttonStyle(RoundStyle()).accessibilityLabel("Close").padding(12) }
    }

    private struct Zoom: UIViewRepresentable {
        let photo: UIImage

        func makeUIView(context: Context) -> UIScrollView {
            let (scroll, picture) = (Scroll(), context.coordinator.picture)
            scroll.maximumZoomScale = 6
            scroll.delegate = context.coordinator
            picture.image = photo
            picture.contentMode = .scaleAspectFit
            picture.isAccessibilityElement = true
            picture.accessibilityLabel = "Photo of the bill"
            scroll.addSubview(picture)
            let twice = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.twice))
            twice.numberOfTapsRequired = 2
            scroll.addGestureRecognizer(twice)
            return scroll
        }

        func updateUIView(_: UIScrollView, context: Context) {}
        func makeCoordinator() -> Coordinator { Coordinator() }

        /// The picture fills it, also after the phone is turned.
        final class Scroll: UIScrollView {
            private var last = CGSize.zero
            override func layoutSubviews() {
                super.layoutSubviews()
                guard bounds.size != last, let picture = subviews.first(where: { $0 is UIImageView }) else { return }
                last = bounds.size
                zoomScale = 1
                picture.frame = CGRect(origin: .zero, size: last)
                contentSize = last
                contentInsetAdjustmentBehavior = .never
            }
        }

        final class Coordinator: NSObject, UIScrollViewDelegate {
            let picture = UIImageView()
            func viewForZooming(in _: UIScrollView) -> UIView? { picture }
            @objc func twice(_ tap: UITapGestureRecognizer) {
                guard let scroll = tap.view as? UIScrollView else { return }
                if scroll.zoomScale > 1 { return scroll.setZoomScale(1, animated: true) }
                let (at, size) = (tap.location(in: picture), CGSize(width: scroll.bounds.width / 3, height: scroll.bounds.height / 3))
                scroll.zoom(to: CGRect(x: at.x - size.width / 2, y: at.y - size.height / 2, width: size.width, height: size.height), animated: true)
            }
        }
    }
}
