# MPR-03.7, the code: applied on top of step7_stub.py.
import runpy, pathlib
_stub = runpy.run_path(str(pathlib.Path(__file__).parent / 'step7_stub.py'))
G = 'Sources/ZTronLPTestSupport/Generators.swift'

PLANT = '''        /// The columns a planted doubleton can be joined to: columns of the base, not fixed,
        /// and without a duplicate (the copy would have to stand in the equation with λ
        /// times the entry, as in a free singleton's row, and the equation would have
        /// three columns).
        private var doubletonPartners: [Int] {
            original.indices.filter { original[$0] && copy[$0] == nil && xl[$0] < xu[$0] }
        }

        /// The rows a planted doubleton's column can enter beside its equation: not closed,
        /// and holding columns of the base only. A row with a planted column keeps the
        /// structure that column was planted with (the bounds of an implied free singleton
        /// are the range its row leaves it; a slack's row is `= 0`), so each row of the
        /// base takes one such entry at most.
        private var doubletonRows: [Int] {
            rows.indices.filter { i in !closed[i] && !rows[i].isEmpty && rows[i].allSatisfy { original[$0.col] } }
        }

        /// A new equality row `a·t + w·x_k = b` that joins the new continuous column t, at a
        /// random value τ strictly inside its bounds (each bound infinite one time in
        /// four), to a column k of the base; t has the cost γ and an entry e_r in one or
        /// two rows of the base. What is compensated (minimization form, like γ):
        ///
        /// - the bounds of those rows move by `e_r·τ`, as their activity at the known point
        ///   does: each is as tight or as loose there as it was, and keeps its dual;
        /// - the equation has the dual `y = (γ − Σ e_r·y_r) / a`, which leaves t the reduced
        ///   cost 0;
        /// - `c_k += w·y`: the reduced cost of x_k is what it was;
        /// - `c0 −= w·y·x_k + γ·τ`: the objective at the known point is what it was.
        ///
        /// So the known pair, with τ and y appended, is an optimal pair of the new problem
        /// with the objective of the old one. The problem itself is a new one: a row t
        /// entered now depends on x_k through the equation. The equation is closed: no
        /// later plant enters it, and no duplicate copies x_k (the copy would make the
        /// equation one of three columns).
        private mutating func plantDoubleton(using rng: inout SeededGenerator) -> PlantedColumn {
            let partners = doubletonPartners
            let k = partners[rng.integer(in: 0...(partners.count - 1))]
            let candidates = doubletonRows
            let count = rng.integer(in: 1...Swift.min(2, candidates.count))
            let a = Self.signed(using: &rng)
            let w = Self.signed(using: &rng)
            let gamma = Self.signed(using: &rng)
            let value = rng.uniform(in: -5...5)
            let column = c.count
            var priced = 0.0
            for row in candidates.shuffled(using: &rng).prefix(count).sorted() {
                let e = Self.signed(using: &rng)
                rows[row].append((column, e))
                rl[row] += e * value
                ru[row] += e * value
                priced += e * y[row]
            }
            let dual = (gamma - priced) / a
            let b = a * value + w * x[k]
            rows.append([(k, w), (column, a)])
            rl.append(b)
            ru.append(b)
            y.append(dual)
            closed.append(true)
            touched.append(false)
            c[k] += w * dual
            c0 -= w * dual * x[k] + gamma * value
            c.append(gamma)
            xl.append(rng.chance(0.25) ? -.infinity : value - rng.uniform(in: 0.5...4))
            xu.append(rng.chance(0.25) ? .infinity : value + rng.uniform(in: 0.5...4))
            x.append(value)
            appendPlantedColumn()
            return PlantedColumn(index: column, kind: .doubleton, row: rows.count - 1, source: k, factor: nil)
        }

        /// The flags of a column that was just appended: planted, continuous, not copied.
'''

EDITS = [
    ('replace', G, _stub['STUB_CAN'], '''            case .boundedSingleton: return !anchors.isEmpty
            case .doubleton: return !doubletonPartners.isEmpty && !doubletonRows.isEmpty
            }
'''),
    ('replace', G, _stub['STUB_PLANT'], '''            case .boundedSingleton: column = plantImpliedSingleton(cut: true, using: &rng)
            case .doubleton: column = plantDoubleton(using: &rng)
            }
'''),
    ('replace', G, '''        /// The flags of a column that was just appended: planted, continuous, not copied.
''', PLANT),
    # Planting further on an instance that has doubletons: their equations stay closed.
    ('replace', G,
     '''            guard column.kind == .dominated else { continue }
            for i in 0..<lp.m where work.rows[i].contains(where: { $0.col == column.index }) { work.touched[i] = true }
''',
     '''            if column.kind == .doubleton, let row = column.row { work.closed[row] = true }
            guard column.kind == .dominated else { continue }
            for i in 0..<lp.m where work.rows[i].contains(where: { $0.col == column.index }) { work.touched[i] = true }
'''),
    ('replace', G,
     '''    /// - `.duplicateDominated`: λ times such a column j that has no upper bound and a row
    ///   that keeps it from going down, with the cost `λ·c_j + γ`, γ > 0 in the minimization
    ///   form, and the bounds `[0, δ]`, at 0. Column j is not changed.
    public static func planted(
        _ base: ConstructedInstance, columns: Int, seed: UInt64,
''',
     '''    /// - `.duplicateDominated`: λ times such a column j that has no upper bound and a row
    ///   that keeps it from going down, with the cost `λ·c_j + γ`, γ > 0 in the minimization
    ///   form, and the bounds `[0, δ]`, at 0. Column j is not changed.
    /// - `.doubleton` (MPR-03.7; only when `kinds` names it, see
    ///   `PlantedColumnKind.plantable`): a new equality row `a·t + w·x_k = b` of two
    ///   columns, the new continuous column t and a column k of `base` that is not fixed
    ///   and has no duplicate. t has a cost γ ≠ 0, a value strictly inside its bounds (each
    ///   infinite one time in four) and an entry in one or two rows of `base` that hold no
    ///   planted column; the bounds of those rows move with their activity, the cost of
    ///   x_k and the objective constant are compensated, and the equation has the dual
    ///   that leaves t the reduced cost 0. Its `PlantedColumn` names the equation as
    ///   `row` and k as `source`. A base without a row free of planted columns cannot
    ///   carry the kind.
    public static func planted(
        _ base: ConstructedInstance, columns: Int, seed: UInt64,
'''),
    ('replace', G,
     '''    /// For a slack, the row it is the slack of; for a free singleton, an implied free
    /// singleton and a bounded singleton, the equality row that defines it; `nil` otherwise.
    public let row: Int?
    /// For a duplicate, the column it is a multiple of; `nil` otherwise.
    public let source: Int?
''',
     '''    /// For a slack, the row it is the slack of; for a free singleton, an implied free
    /// singleton and a bounded singleton, the equality row that defines it; for a
    /// doubleton, the equality row that joins it to `source`; `nil` otherwise.
    public let row: Int?
    /// For a duplicate, the column it is a multiple of; for a doubleton, the column of the
    /// base its equation joins it to; `nil` otherwise.
    public let source: Int?
'''),
]
