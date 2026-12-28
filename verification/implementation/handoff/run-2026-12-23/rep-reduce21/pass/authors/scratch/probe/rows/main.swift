// A runner of the presolve alone (rep-reduce21, in no kit): reads `@@M` lines, prints the reduced problem of each model.
import Foundation

func numbers(_ text: Substring) -> [Double] {
    text.split(separator: ",").map { $0 == "inf" ? .infinity : $0 == "-inf" ? -.infinity : Double(String($0)) ?? .nan }
}
struct Runner {
    static func main() {
        let lines = try! String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).split(separator: "\n")
        let shows = CommandLine.arguments.count > 2
        var out = ""
        for line in lines {
            var seed = "", n = 0, m = 0
            var c: [Double] = [], xl: [Double] = [], xu: [Double] = [], rl: [Double] = [], ru: [Double] = [], whole: [Int32] = []
            var entries: [(row: Int, col: Int, value: Double)] = []
            for field in line.split(separator: " ") {
                guard let cut = field.firstIndex(of: "=") else { continue }
                let key = field[field.startIndex..<cut], value = field[field.index(after: cut)...]
                switch key {
                case "seed": seed = String(value)
                case "n": n = Int(value)!
                case "m": m = Int(value)!
                case "c": c = numbers(value)
                case "xl": xl = numbers(value)
                case "xu": xu = numbers(value)
                case "rl": rl = numbers(value)
                case "ru": ru = numbers(value)
                case "int": whole = value.split(separator: ",").map { Int32(String($0))! }
                case "a":
                    for cell in value.split(separator: ",") {
                        let p = cell.split(separator: ":")
                        entries.append((row: Int(String(p[0]))!, col: Int(String(p[1]))!, value: Double(String(p[2]))!))
                    }
                default: continue
                }
            }
            let lp = CompiledLP(
                a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: c, c0: 0, sense: .minimize, xl: xl, xu: xu, rl: rl, ru: ru,
                integerColumns: whole)
            let pre = Presolve.run(lp, mode: .reduceMILP, options: .init(rules: .milp))
            var outcome = "\(pre.outcome)"
            if let cut = outcome.firstIndex(of: "(") { outcome = String(outcome[..<cut]) }
            let r = pre.reduced
            out += "\(seed)|\(outcome)|\(pre.columnOrigin.map(String.init(describing:)).joined(separator: ","))|\(r.xl)|\(r.xu)|\(r.rl)|\(r.ru)|\(r.c)|\(r.c0)\n"
            if shows {
                func t(_ v: [Double]) -> String { v.map { $0 == .infinity ? "inf" : $0 == -.infinity ? "-inf" : "\($0)" }.joined(separator: ",") }
                var cells: [String] = []
                for j in 0..<r.c.count { for e in r.a.colStart[j]..<r.a.colStart[j + 1] { cells.append("\(r.a.rowIndex[Int(e)]):\(j):\(r.a.values[Int(e)])") } }
                out += "@@M seed=\(seed) fam=0 n=\(r.c.count) m=\(r.rl.count) c=\(t(r.c)) xl=\(t(r.xl)) xu=\(t(r.xu)) rl=\(t(r.rl)) ru=\(t(r.ru)) int=\(r.integerColumns.map { String($0) }.joined(separator: ",")) a=\(cells.joined(separator: ",")) c0=\(r.c0)\n"
            }
            if false { out += pre.steps.map { "   step \($0)" }.joined(separator: "\n") + "\n" }
        }
        FileHandle.standardOutput.write(out.data(using: .utf8)!)
    }
}
Runner.main()
