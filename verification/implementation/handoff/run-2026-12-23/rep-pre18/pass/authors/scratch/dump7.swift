import Foundation
@testable import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
@testable import ZTronLPInteriorPoint
@testable import ZTronLPTestSupport
func hex(_ v: Double) -> String { v == .infinity ? "\"inf\"" : v == -.infinity ? "\"-inf\"" : "\"" + String(format: "%a", v) + "\"" }
func list(_ v: [Double]) -> String { "[" + v.map(hex).joined(separator: ",") + "]" }
@main struct Main {
    static func main() async throws {
        var models: [(String, CompiledLP)] = [(1024.0, [61, 327, 431, 459, 975, 982]), (1048576.0, [11, 242, 327]), (32.0, [238]), (32768.0, [459])].flatMap { f, ks in ks.map { ("thinx\(Int(f)) \($0)", thinner($0, f)) } }
        for (name, lp) in models {
            let rows = (0..<lp.m).map { i in (0..<lp.n).map { j in var v = 0.0; for p in lp.a.colStart[j]..<lp.a.colStart[j + 1] where Int(lp.a.rowIndex[p]) == i { v = lp.a.values[p] }; return v } }
            print("{\"name\":\"\(name)\",\"rows\":[\(rows.map(list).joined(separator: ","))],\"rl\":\(list(lp.rl)),\"ru\":\(list(lp.ru)),\"c\":\(list(lp.c)),\"xl\":\(list(lp.xl)),\"xu\":\(list(lp.xu))}")
        }
    }
}
