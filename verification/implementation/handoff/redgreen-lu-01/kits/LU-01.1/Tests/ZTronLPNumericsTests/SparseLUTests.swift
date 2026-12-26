// Specification v0.2 §5.2, group LU-01: the active matrix of the sparse LU factorization, built
// from a basis. `Workspace` and `Entry` are internal, so this file reaches them with a testable
// import (the other suites of the target use the public interface only).

import Testing
import ZTronLPCore
@testable import ZTronLPNumerics
import ZTronLPTestSupport

private typealias Workspace = SparseLU.Workspace

@Suite struct SparseLUTests {
    // MARK: LU-01.1

    @Test func aFreshWorkspaceIsEmpty() {
        let workspace = Workspace(m: 4)
        #expect(workspace.m == 4)
        #expect(workspace.rows.count == 4)
        #expect(workspace.positionRows.count == 4)
        #expect(workspace.rows.allSatisfy { $0.isEmpty })
        #expect(workspace.positionRows.allSatisfy { $0.isEmpty })
        #expect(SparseLU(m: 4).m == 4)
    }
}
