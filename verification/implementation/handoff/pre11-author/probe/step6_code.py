p='Sources/ZTronLPCore/Model/Presolve.swift'
s=open(p).read()
def rep(old, new, count=1):
    global s
    assert s.count(old) == count, (old[:60], s.count(old))
    s = s.replace(old, new)
rep('''            /// Free column singletons (reserved).
            public static let freeColumnSingletons = Rules(rawValue: 1 << 9)''',
'''            /// Rule P6 (v0.2 §7.2): a continuous column without bounds that is in one row,
            /// an equation, is removed together with that row, which defines it: with the
            /// entry a, the cost c_j and the row bound b, the costs of the other columns
            /// of the row become `c_k − c_j·a_ik / a` and the objective constant grows by
            /// `c_j·b / a`. Mode `.full` only.
            public static let freeColumnSingletons = Rules(rawValue: 1 << 9)''')
rep('''            /// The rules of the default presolve: those of v0.1, redundant rows (P2),
            /// forcing rows (P3), dominated columns (P4) and slack columns (P5). A rule
            /// joins this set in the last step of its group, once its postsolve is
            /// complete. Since the set holds a member outside `v01`, the activity test of
            /// P1 runs by default.
            public static let all: Rules = v01.union([.redundantRows, .forcingRows, .dominatedColumns, .slackColumns])''',
'''            /// The rules of the default presolve: those of v0.1, redundant rows (P2),
            /// forcing rows (P3), dominated columns (P4), slack columns (P5) and free
            /// column singletons (P6). A rule joins this set in the last step of its
            /// group, once its postsolve is complete. Since the set holds a member outside
            /// `v01`, the activity test of P1 runs by default.
            public static let all: Rules = v01.union([
                .redundantRows, .forcingRows, .dominatedColumns, .slackColumns, .freeColumnSingletons,
            ])''')
rep('''        /// forcing rows, dominated columns, slack columns) does nothing.
        case boundsOnly''', '''        /// forcing rows, dominated columns, slack columns, free column singletons) does
        /// nothing.
        case boundsOnly''')
rep('''// Free column singletons, duplicate rows and columns, bound
// tightening by activity, integer rows, coefficient tightening and doubleton equations have
// their members in `Options.Rules` and no rule behind them yet.''',
'''//   P6. Free column singletons (`PresolveRules+FreeColumnSingletons.swift`): a continuous
//       column without bounds that is in one row, an equation, is removed with that row;
//       its cost moves onto the other columns of the row and into the objective constant
//       (the value from the row in postsolve, basic; the row's dual c_j / a_ij, its logical
//       nonbasic and fixed).
//
// Duplicate rows and columns, bound
// tightening by activity, integer rows, coefficient tightening and doubleton equations have
// their members in `Options.Rules` and no rule behind them yet.''')
rep('''    /// the one it had where its row leaves a choice). O(reduced columns).
    public func reducePrimal''', '''    /// the one it had where its row leaves a choice; a free column singleton of rule P6: the
    /// value that closes its row, which is the one it had where the point satisfies that
    /// row). O(reduced columns).
    public func reducePrimal''')
open(p,'w').write(s)

p='Sources/ZTronLPCore/Model/PresolveWorkspace.swift'
s=open(p).read()
rep('''    /// together with the columns it fixed (mode `.full` only); `.slackColumns`, one column
    /// removed (mode `.full` only).''', '''    /// together with the columns it fixed (mode `.full` only); `.slackColumns`, one column
    /// removed (mode `.full` only); `.freeColumnSingletons`, one column removed together
    /// with its row (mode `.full` only).''')
open(p,'w').write(s)
