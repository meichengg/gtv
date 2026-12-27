import Foundation
import XCTest
@testable import VietEngine

/// Một phím tới đúng lúc việc hẹn giờ của phiên gõ đang chờ ô trả lời: InputMethodKit xử lý trọn phím ấy rồi câu hỏi mới có câu trả lời. Dùng chung cho các ô giả.
final class NestedKey {
    /// Ở câu hỏi thứ mấy (tính từ 1; 0: không bao giờ). `late`: câu trả lời là của lúc TRƯỚC phím ấy. `loses`: sau phím lồng, việc hẹn giờ không còn ô để hỏi hay
    /// gửi (GTV tới 1.18.0: `handle` xong là đặt ô về nil).
    var at = 0, late = false, loses = false
    private(set) var questions = 0
    private(set) var gone = false
    private var waiting: (() -> Void)?
    private var inTimer = false

    func ask<T>(_ none: T, inKey: Bool, _ answer: () -> T) -> T {
        guard inTimer, !inKey else { return answer() }
        if gone { return none }
        questions += 1
        guard questions == at, let key = waiting else { return answer() }
        waiting = nil
        let early = late ? answer() : nil
        key()
        if loses { gone = true }
        return early ?? (loses ? none : answer())
    }
    func timer(_ work: () -> Void) {
        inTimer = true
        work()
        (inTimer, gone) = (false, false)
    }
    /// Gõ `keys`: `wait` chờ tới phím kế tiếp, `press` xử lý một phím.
    func type(_ keys: String, wait: () -> Void, press: (Character) -> Void) {
        withoutActuallyEscaping(press) { press in
            for k in keys {
                waiting = { press(k) }
                wait()
                if let key = waiting { waiting = nil; key() }
            }
        }
    }
}

/// Phím tới đúng lúc việc hẹn giờ của phiên gõ đang chờ ô trả lời một câu hỏi: InputMethodKit xử lý trọn phím ấy ngay bên trong câu hỏi (vòng lặp lồng). Mọi câu hỏi mà phiên
/// gõ hỏi giữa hai phím đều phải chịu được điều đó: Orca từng ra "d9aại" ở từ đầu tiên (IME Lab 52044152171).
final class NestedKeyTests: XCTestCase {
    private struct Kind {
        let name: String
        var upper = false
        let set: (ChromiumField) -> Void
    }
    private static let kinds = [
        Kind(name: "ô web Chromium") { $0.promptReports = true; $0.canSettle = true },
        Kind(name: "ô web Chromium có chỗ con trỏ") { $0.promptReports = true; $0.canSettle = true; $0.showsPlace = true },
        Kind(name: "ô web Chromium được theo dõi") { $0.promptReports = true; $0.canSettle = true; $0.showsPlace = true; $0.swallowWatch = true },
        Kind(name: "ô web Chromium, trang chậm") { $0.lag = 1; $0.canSettle = true; $0.showsPlace = true; $0.swallowWatch = true },
        Kind(name: "ô tự viết hoa", upper: true) { $0.promptReports = true; $0.canSettle = true; $0.showsPlace = true; $0.uppercases = true },
        Kind(name: "ô tự viết hoa được theo dõi", upper: true) { $0.promptReports = true; $0.canSettle = true; $0.showsPlace = true; $0.swallowWatch = true; $0.uppercases = true },
        Kind(name: "ô tự viết hoa, trang chậm", upper: true) { $0.lag = 1; $0.canSettle = true; $0.showsPlace = true; $0.swallowWatch = true; $0.uppercases = true },
        Kind(name: "ô thường của Orca") { $0.promptReports = true; $0.canSettle = true; $0.forwards = true; $0.xtermApp = true },
        Kind(name: "ô web Gecko") { $0.gecko = true; $0.promptReports = true },
        Kind(name: "ô web Gecko, trang chậm") { $0.gecko = true; $0.lag = 1 },
    ]
    private static let rows: [(InputMethod, String, String)] = [
        (.vni, "d9a38ng ca61p ", "đẳng cấp "), (.vni, "cu5 to6i ", "cụ tôi "), (.vni, "D9u1ng ro62i ", "Đúng rồi "), (.telex, "ddawngr caaps ", "đẳng cấp "),
        (.telex, "wowngs ", "ướng "), (.vni, "cha2o⌫⌫o1 ", "chó "), (.vni, "lo71nh⌫ ", "lớn "), (.vni, "a1 o6ng ", "á ông "),
    ]

    private func run(_ kind: Kind, _ m: InputMethod, _ keys: String, step: Double, nest: Int, late: Bool, loses: Bool) -> ChromiumField {
        let f = ChromiumField()
        f.options.method = m
        f.stepMS = step
        kind.set(f)
        (f.nest.at, f.nest.late, f.nest.loses) = (nest, late, loses)
        f.typeNesting(keys)
        f.finish()
        f.idle()
        return f
    }

    func testKeyInsideEveryQuestion() {
        var runs = 0
        for kind in Self.kinds {
            for (m, keys, plainWant) in Self.rows {
                let want = kind.upper ? plainWant.uppercased() : plainWant
                for step in [40.0, 60, 80, 110, 170, 420] {
                    let plain = run(kind, m, keys, step: step, nest: 0, late: false, loses: false)
                    guard plain.text == want else { continue }          // (nhịp này ô này vốn đã không ra: không phải việc của bài này)
                    for nest in stride(from: 1, through: plain.nest.questions, by: 1) {
                        // (GTV thật: ô mất — `loses`. Không mất thì cũng phải đúng: việc hẹn giờ tự biết mình đã cũ.)
                        for (late, loses) in [(false, true), (true, true), (false, false), (true, false)] {
                            let f = run(kind, m, keys, step: step, nest: nest, late: late, loses: loses)
                            runs += 1
                            XCTAssertEqual(f.text, want, "\(kind.name) · \(keys) · \(step) ms · câu hỏi \(nest)/\(plain.nest.questions)\(late ? " (trả lời muộn)" : "")")
                            XCTAssertEqual(f.deletesSent, 0)
                        }
                    }
                }
            }
        }
        print("phím lồng: \(runs) lượt")
        XCTAssertGreaterThan(runs, 2000)
    }

    /// Terminal của Orca, và xterm.js nguyên bản đã được nhận ra.
    func testKeyInsideEveryQuestionAtATerminal() {
        var runs = 0
        for kind in [XtermField.Kind.orca, .stock] {
            for (m, keys, want) in Self.rows {
                for step in [40.0, 50, 55, 60, 65, 70, 80, 110, 170, 420] {
                    func run(_ nest: Int, _ late: Bool, _ loses: Bool) -> XtermField {
                        let f = XtermField(kind, m)
                        (f.nest.at, f.nest.late, f.nest.loses) = (nest, late, loses)
                        f.typeNesting(keys, ms: step)
                        f.other(ms: 3000)
                        return f
                    }
                    let plain = run(0, false, false)
                    guard plain.line == want else { continue }
                    for nest in stride(from: 1, through: plain.nest.questions, by: 1) {
                        for (late, loses) in [(false, true), (true, true), (false, false), (true, false)] {
                            runs += 1
                            XCTAssertEqual(run(nest, late, loses).line, want, "\(kind) · \(keys) · \(step) ms · câu hỏi \(nest)/\(plain.nest.questions)\(late ? " (trả lời muộn)" : "")")
                        }
                    }
                }
            }
        }
        print("phím lồng ở terminal: \(runs) lượt")
        XCTAssertGreaterThan(runs, 200)
    }

    /// Terminal vẽ trong trang (fx.sh, xterm.js) và ô thường của cùng trang, ở trình duyệt nhân Chromium và Gecko.
    func testKeyInsideEveryQuestionInAWebPage() {
        typealias Page = (name: String, run: (InputMethod, String, Double, Int, Bool, Bool) -> (String, Int))
        func chromium(_ name: String, _ set: @escaping (WtermPage) -> Void) -> Page {
            (name, { m, keys, ms, at, late, loses in
                let p = WtermPage(m)
                set(p)
                (p.nest.at, p.nest.late, p.nest.loses) = (at, late, loses)
                p.typeNesting(keys, ms: ms)
                return (p.field ?? p.line, p.nest.questions)
            })
        }
        func gecko(_ name: String, swallow: Bool, lag: Double, _ set: @escaping (GeckoPage) -> Void = { _ in }) -> Page {
            (name, { m, keys, ms, at, late, loses in
                let p = GeckoPage(m, swallow: swallow, lag: lag)
                p.bothWays = true
                set(p)
                (p.nest.at, p.nest.late, p.nest.loses) = (at, late, loses)
                p.typeNesting(keys, ms: ms)
                return (swallow ? p.line : p.text, p.nest.questions)
            })
        }
        let pages = [
            chromium("fx.sh, Chromium") { $0.lands = true }, chromium("xterm.js, Chromium") { $0.lands = true; $0.xterm = true }, chromium("xterm.js thấy con trỏ, Chromium") { $0.lands = true; $0.xterm = true; $0.visible = true },
            chromium("ô thường cùng trang, Chromium") { $0.lands = true; $0.switchToField("") },
            gecko("fx.sh, Gecko", swallow: true, lag: 0.006), gecko("fx.sh, Gecko chậm", swallow: true, lag: 0.05), gecko("ô thường, Gecko", swallow: false, lag: 0.006),
            gecko("ô thường, Gecko theo nhịp vẽ", swallow: false, lag: 0.004) { $0.frame = 0.0167; $0.framePhase = 0.005 },
        ]
        var runs = 0
        for page in pages {
            for (m, keys, want) in Self.rows {
                for ms in [40.0, 60, 80, 110, 170, 420] {
                    let (text, questions) = page.run(m, keys, ms, 0, false, false)
                    guard text == want else { continue }
                    for at in stride(from: 1, through: questions, by: 1) {
                        for (late, loses) in [(false, true), (true, true), (false, false), (true, false)] {
                            runs += 1
                            XCTAssertEqual(page.run(m, keys, ms, at, late, loses).0, want, "\(page.name) · \(keys) · \(ms) ms · câu hỏi \(at)/\(questions)\(late ? " (trả lời muộn)" : "")")
                        }
                    }
                }
            }
        }
        print("phím lồng trong trang: \(runs) lượt")
        XCTAssertGreaterThan(runs, 1000)
    }

    func testNestedTrace() {
        guard ProcessInfo.processInfo.environment["GTV_TRACE"] != nil else { return }
        for nest in [0, 7] {
            let f = XtermField(.orca, .vni)
            f.nest.at = nest
            print("— lồng ở \(nest)")
            f.session.log = { print(String(format: "  %.3f", f.now - 10), $0, "| dòng:", f.line.debugDescription) }
            f.typeNesting("a1 o6ng ", ms: 60)
            f.other(ms: 3000)
        }
    }
}
