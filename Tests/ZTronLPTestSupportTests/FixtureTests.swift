import Testing
import ZTronLPCore
import ZTronLPTestSupport

@Suite struct FixtureTests {
    /// Day-1 gate: every netlib fixture parses, with the dimensions of the specification's table.
    @Test(arguments: ReferenceValues.netlib)
    func netlibFixtureParses(_ instance: ReferenceInstance) throws {
        let lp = try NetlibFixtures.load(instance.name)
        #expect(lp.m == instance.rows)
        #expect(lp.n == instance.columns)
        #expect(lp.integerColumns.isEmpty)
        #expect(lp.sense == .minimize)
        // Round trip through the writer.
        let again = try MPSFormat.read(MPSFormat.write(lp))
        #expect(again == lp)
    }

    /// §14.1: the reference optima must match the netlib README bundled with the fixtures.
    @Test func referenceValuesMatchTheNetlibReadme() throws {
        let readme = try #require(NetlibFixtures.readme())
        for instance in ReferenceValues.netlib {
            let key = instance.name.uppercased()
            // Every number the README prints on a line that starts with the instance's name.
            var published: [Double] = []
            for line in readme.split(separator: "\n") {
                let tokens = line.split(separator: " ")
                guard tokens.first.map(String.init) == key else { continue }
                for token in tokens.dropFirst() where token.contains("E+") || token.contains("E-") {
                    if let value = Double(token) { published.append(value) }
                }
            }
            #expect(!published.isEmpty, "\(key) is not in the README")
            let best = published.map { ReferenceValues.relativeError($0, reference: instance.optimalObjective) }.min() ?? 1
            #expect(best < 1e-10, "\(key): \(instance.optimalObjective) is not a value the README publishes")
        }
    }

    @Test func constructedInstancesAreFeasibleAndComplementary() {
        for instance in InstanceGenerator.constructedSuite(count: 40, seed: 11) {
            let lp = instance.lp
            let violation = lp.maxViolation(at: instance.primal)
            #expect(violation.bounds <= 1e-9 && violation.rows <= 1e-9)
            // Dual feasibility of the constructed pair, in the minimization form.
            let d = lp.reducedCosts(forDuals: instance.dual)
            var dualObjective = 0.0
            for j in 0..<lp.n {
                let x = instance.primal[j]
                if x > lp.xl[j] + 1e-9 { #expect(d[j] <= 1e-9) }
                if x < lp.xu[j] - 1e-9 { #expect(d[j] >= -1e-9) }
                let bound = d[j] > 0 ? lp.xl[j] : lp.xu[j]
                if d[j] != 0 && bound.isFinite { dualObjective += d[j] * bound }
            }
            // The row half of the certificate: the logical entries are the row duals, and the
            // same rule holds for them against the row's activity.
            let activity = lp.rowActivity(instance.primal)
            for i in 0..<lp.m {
                let y = d[lp.n + i]
                if activity[i] > lp.rl[i] + 1e-9 {
                    #expect(y <= 1e-9, "seed \(instance.seed), row \(i): dual \(y) on a row above its lower bound")
                }
                if activity[i] < lp.ru[i] - 1e-9 {
                    #expect(y >= -1e-9, "seed \(instance.seed), row \(i): dual \(y) on a row below its upper bound")
                }
                let bound = y > 0 ? lp.rl[i] : lp.ru[i]
                if y != 0 && bound.isFinite { dualObjective += y * bound }
            }
            // Strong duality in the minimization form: no gap between cᵀx and the dual objective.
            let primalObjective = lp.internalObjective(at: instance.primal)
            #expect(
                abs(primalObjective - dualObjective) <= 1e-9 * max(1, abs(primalObjective)),
                "seed \(instance.seed): primal \(primalObjective), dual \(dualObjective)")
            #expect(abs(lp.objective(at: instance.primal) - instance.objective) <= 1e-9 * max(1, abs(instance.objective)))
        }
    }
}
