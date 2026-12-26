import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPBranchAndBound

// STB-03.6 (§4.4): a proven bound above the incumbent's objective by more than the gap's slack
// is a contradiction. It is reported by one warning and not used.

private func tree(objectiveStep: Double = 0) -> SearchTree<Int> {
    SearchTree<Int>(
        columns: 1, selection: .bestBound, deterministic: false, gap: Gap(), nodeLimit: nil,
        memoryBudget: .max, objectiveStep: objectiveStep, started: Deadline.now)
}

private func draft(_ bound: Double) -> NodeDraft<Int> {
    NodeDraft(changes: [], bound: bound, depth: 1, estimate: bound, parentState: nil, branch: nil)
}

private let root = Node<Int>(id: 0, changes: [], bound: 0, depth: 0, estimate: 0, parentState: nil, branch: nil, attempt: 0)

private func offer(_ objective: Double, to tree: SearchTree<Int>) async {
    _ = await tree.offerIncumbent(objective: objective, x: [0], node: 0, source: "test", reportedObjective: objective)
}

@Suite struct AcceptedBoundTests {
    /// The row's test.
    @Test func aBoundAboveTheIncumbentIsRefused() async {
        let tree = tree()
        #expect(await tree.acceptedBound(10.5, incumbent: 10) == nil)
        let warnings = await tree.warnings
        #expect(warnings.count == 1)
        #expect(warnings.first?.contains("10.5") == true && warnings.first?.contains("10.0") == true)
        #expect(await tree.acceptedBound(9.9, incumbent: 10) == 9.9)
        #expect(await tree.warnings.count == 1)
    }

    /// "By more than the gap's slack": the slack itself is no contradiction, and without an
    /// incumbent no bound is one.
    @Test func aBoundWithinTheGapsSlackIsAccepted() async {
        let tree = tree()
        let edge = 10 + Gap().slack(for: 10)
        #expect(await tree.acceptedBound(edge, incumbent: 10) == edge)
        #expect(await tree.acceptedBound(1e300, incumbent: .infinity) == 1e300)
        #expect(await tree.warnings.isEmpty)
        #expect(await tree.acceptedBound(edge.nextUp, incumbent: 10) == nil)
        #expect(await tree.warnings.count == 1)
    }

    /// One warning for a search, however often its bound is refused.
    @Test func aSecondRefusalAddsNoSecondWarning() async {
        let tree = tree()
        #expect(await tree.acceptedBound(10.5, incumbent: 10) == nil)
        #expect(await tree.acceptedBound(11.5, incumbent: 10) == nil)
        #expect(await tree.warnings.count == 1)
    }

    /// Where the proven bound is raised: a node finishes and every part left is above the
    /// incumbent. Nothing is proven from then on, and the gap is not closed.
    ///
    /// Corrected by the closing review of group STB-03, finding 2: the assertion after the
    /// second `finish` read `== 9.5`, the bound "held" where it last stood, which rests on the
    /// claim 10.5 the refusal discredits (Lean: `AcceptedBound.held_bound_is_no_bound`). Its
    /// replacement, `== -.infinity`, was recorded red before the repair
    /// (`verification/implementation/handoff/redgreen-stb03/group-review-2-red.txt`).
    @Test func aFinishedNodeThatPutsEveryPartAboveTheIncumbentRaisesNoBound() async throws {
        let tree = tree()
        _ = await tree.begin(root: root, children: [draft(9), draft(9.5)], iterations: 0)
        await offer(10, to: tree)
        let first = try #require(await tree.next())
        _ = await tree.finish(first, children: [draft(10.5)], iterations: 0)
        #expect(await tree.provenBound == 9.5)
        #expect(await tree.warnings.isEmpty)
        let second = try #require(await tree.next())
        _ = await tree.finish(second, children: [draft(10.6)], iterations: 0)
        // Every part of the search now claims at least 10.5; the incumbent is 10.
        #expect(await tree.provenBound == -.infinity)
        let warnings = await tree.warnings
        #expect(warnings.count == 1)
        #expect(warnings.first?.contains("10.5") == true && warnings.first?.contains("10.0") == true)
        #expect(await tree.closeReason != .gapReached)
    }

    /// The same contradiction from the other side: an incumbent arrives below every part.
    /// Nothing the tree held agrees with it, so nothing is proven.
    @Test func anIncumbentBelowEveryPartLeavesNoBound() async {
        let tree = tree()
        _ = await tree.begin(root: root, children: [draft(10.5), draft(11)], iterations: 0)
        #expect(await tree.provenBound == 10.5)
        await offer(10, to: tree)
        #expect(await tree.provenBound == -.infinity)
        #expect(await tree.warnings.count == 1)
        #expect(await tree.closeReason == nil)
    }

    /// A healthy search is not touched: parts below the incumbent, a part within the slack
    /// above it, and an incumbent offered before the root is recorded.
    @Test func aSearchWhoseBoundAgreesWithItsIncumbentIsLeftAsItIs() async throws {
        let tree = tree()
        await offer(10, to: tree)
        #expect(await tree.warnings.isEmpty)
        _ = await tree.begin(root: root, children: [draft(9), draft(10.0005)], iterations: 0)
        #expect(await tree.provenBound == 9)
        let first = try #require(await tree.next())
        _ = await tree.finish(first, children: [], iterations: 0, pruned: 10.0005)
        #expect(await tree.provenBound == 10)
        #expect(await tree.warnings.isEmpty)
    }

    /// Under an objective step what is closed hands over nothing (`handedOver`), so the parts
    /// left say nothing about the incumbent's own part: the end of such a search is no
    /// contradiction and is not warned about.
    @Test func underAnObjectiveStepTheEndOfASearchIsNoContradiction() async throws {
        let tree = tree(objectiveStep: 1)
        _ = await tree.begin(root: root, children: [draft(9), draft(12.5)], iterations: 0)
        let leaf = try #require(await tree.next())
        await offer(10, to: tree)
        _ = await tree.finish(leaf, children: [], iterations: 0)
        #expect(await tree.warnings.isEmpty)
        #expect(await tree.provenBound == 10)
    }
}

/// Found with the step and red then. Repaired by the fix pass of the group's closing review
/// (the check runs where an incumbent arrives); green since, unchanged.
@Suite struct AcceptedBoundFindingTests {
    /// Under an objective step the tree's parts are not checked at all, also where the check
    /// would be sound: when an incumbent arrives, no part closed before it can hold it.
    @Test func underAnObjectiveStepAnIncumbentBelowEveryPartIsWarnedAbout() async {
        let tree = tree(objectiveStep: 1)
        _ = await tree.begin(root: root, children: [draft(12.5), draft(13)], iterations: 0)
        await offer(10, to: tree)
        #expect(await tree.warnings.count == 1)
        #expect(await tree.closeReason != .gapReached)
    }
}
