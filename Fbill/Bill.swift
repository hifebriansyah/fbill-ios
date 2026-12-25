import Foundation

// The words and numbers of a bill, the same as in ../fbill-web/web/app.js and ../fbill-android (Bill.kt).

struct Item: Codable, Hashable {
    var name: String
    var quantity: Double
    var amount: Int
}

struct Bill: Codable, Hashable, Identifiable {
    enum Status: String, Codable { case waiting, read, failed }

    /// Empty for a bill that is typed and not saved yet.
    var id = ""
    var status = Status.read
    var shop = ""
    /// YYYY-MM-DD
    var date = Day.today
    var total = 0
    var photo = false
    var items: [Item] = []
}

/// Days as the server writes them: "2026-12-25". A month is the first 7 letters.
enum Day {
    static let calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    static var today: String { text(Date.now.addingTimeInterval(7 * 3600)) } // in Jakarta, which has no summer time
    static var month: String { String(today.prefix(7)) }

    static func text(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    static func date(_ day: String) -> Date {
        let n = day.split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: n.first, month: n.count > 1 ? n[1] : 1, day: n.count > 2 ? n[2] : 1)) ?? .now
    }

    private static func write(_ day: String, _ format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB")
        formatter.calendar = calendar
        formatter.timeZone = .gmt
        formatter.dateFormat = format
        return formatter.string(from: date(day))
    }

    static func monthName(_ month: String) -> String { write(month, "MMMM yyyy") }
    static func name(_ day: String, year: Bool) -> String { write(day, year ? "EEEE d MMMM yyyy" : "EEEE d MMMM") }

    /// The next month with bills, back or forward; this month always counts.
    static func step(_ months: [String], from: String, back: Bool, now: String = month) -> String? {
        let near = (months + [now]).filter { back ? $0 < from : $0 > from }
        return back ? near.max() : near.min()
    }
}

/// 12500 is "12.500".
func amount(_ n: Int) -> String {
    var text = String(n.magnitude), out = ""
    while text.count > 3 {
        out = "." + text.suffix(3) + out
        text.removeLast(3)
    }
    return (n < 0 ? "-" : "") + text + out
}

func rupiah(_ n: Int) -> String { (n < 0 ? "-Rp " : "Rp ") + amount(abs(n)) }

/// What was typed as an amount: only the digits count.
func toAmount(_ text: String) -> Int {
    let n = Int(text.filter { ("0"..."9").contains($0) }.prefix(15)) ?? 0
    return text.trimmingCharacters(in: .whitespaces).hasPrefix("-") ? -n : n
}

func quantity(_ q: Double) -> String {
    (q == q.rounded() && abs(q) < 1e9 ? String(Int(q)) : String(q)).replacingOccurrences(of: ".", with: ",")
}

func toQuantity(_ text: String) -> Double {
    Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")).flatMap { $0.isFinite ? $0 : nil } ?? 1
}

func bills(_ n: Int) -> String { n == 1 ? "1 bill" : "\(n) bills" }
