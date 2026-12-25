import Foundation
import Testing
import UIKit
@testable import Fbill

struct FbillTests {
    @Test func writesAmounts() {
        #expect([0, 500, 12_500, 1_234_567, -4_000].map(amount) == ["0", "500", "12.500", "1.234.567", "-4.000"])
        #expect(rupiah(-4_000) == "-Rp 4.000")
    }

    @Test func readsWhatIsTyped() {
        #expect(["12.500", "Rp 12500", " -4.000", "", "abc"].map(toAmount) == [12_500, 12_500, -4_000, 0, 0])
        #expect(["1,5", "2", "", "nan"].map(toQuantity) == [1.5, 2, 1, 1])
        #expect([2, 1.5].map(quantity) == ["2", "1,5"])
    }

    @Test func readsAndWritesABill() throws {
        let json = #"{"id":"a","status":"waiting","shop":"Toko","date":"2026-12-17","total":102000,"photo":true,"created":1,"items":[{"name":"SUSU","quantity":2,"amount":37800}]}"#
        let bill = try JSONDecoder().decode(Bill.self, from: Data(json.utf8))
        #expect(bill == Bill(id: "a", status: .waiting, shop: "Toko", date: "2026-12-17", total: 102_000, photo: true, items: [Item(name: "SUSU", quantity: 2, amount: 37_800)]))
        #expect(try JSONDecoder().decode(Bill.self, from: JSONEncoder().encode(bill)) == bill)
    }

    @Test func namesDays() {
        #expect(Day.monthName("2026-12") == "December 2026")
        #expect(Day.name("2026-12-03", year: true) == "Thursday 3 December 2026")
        #expect(Day.text(Day.date("2028-02-29")) == "2028-02-29")
    }

    @Test func goesToMonthsWithBills() {
        #expect(Day.step(["2026-11", "2026-09"], from: "2026-12", back: true, now: "2026-12") == "2026-11")
        #expect(Day.step(["2026-09"], from: "2026-09", back: false, now: "2026-12") == "2026-12")
        #expect(Day.step([], from: "2026-12", back: true, now: "2026-12") == nil)
    }

    @Test func signsInWithPKCE() {
        #expect(SignIn.challenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM") // from RFC 7636
        let signIn = SignIn()
        #expect(signIn.verifier.count == 43 && signIn.state.count == 43 && signIn.verifier != SignIn().verifier)
        #expect(signIn.code(in: URL(string: "fbill://signin?code=abc&state=\(signIn.state)")!) == "abc")
        #expect(signIn.code(in: URL(string: "fbill://signin?code=abc&state=other")!) == nil)
    }

    @Test func keepsPhotosUntilTheyAreSent() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let photos = Photos(folder: folder), format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let big = UIGraphicsImageRenderer(size: CGSize(width: 1500, height: 3000), format: format).pngData { $0.fill(CGRect(x: 0, y: 0, width: 10, height: 10)) }
        #expect(try await photos.add(big))
        #expect(try await !photos.add(Data("no picture".utf8)))
        let kept = try #require(Photos(folder: folder).list.first)
        let image = try #require(UIImage(data: Data(contentsOf: kept)))
        #expect(image.size == CGSize(width: 1000, height: 2000))
        photos.clear()
        #expect(photos.list.isEmpty)
    }
}
