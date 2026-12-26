import Darwin
import Foundation
import Testing
import ZTronLPCore
import ZTronLPNumerics
@testable import ZTronLPSimplex
import ZTronLPTestSupport

// Every request to malloc while a window is open, with the stack that made it: the hook of the
// system's allocator (`malloc_logger`), which allocates nothing itself. Other threads of the
// process are counted too: a window is compared with a longer one of the same run, and a
// request is given to the innermost frame of the package's own code.

private typealias ReviewMallocLogger = @convention(c) (UInt32, UInt, UInt, UInt, UInt, UInt32) -> Void

nonisolated(unsafe) private var traceFrames = UnsafeMutablePointer<UnsafeMutableRawPointer?>.allocate(capacity: 28 * 80_000)
nonisolated(unsafe) private var traceLengths = UnsafeMutablePointer<Int32>.allocate(capacity: 80_000)
nonisolated(unsafe) private var traceSizes = UnsafeMutablePointer<Int>.allocate(capacity: 80_000)
nonisolated(unsafe) private var traceCount = 0
nonisolated(unsafe) private var traceRequests = 0
nonisolated(unsafe) private var traceBytes = 0
nonisolated(unsafe) private var traceBusy = false
/// Requests below `traceFloor` bytes are counted and not traced.
nonisolated(unsafe) private var traceSmall = 0
nonisolated(unsafe) private var traceFloor = 256

enum ReviewSPX01GroupAllocations {
    struct Site: Hashable {
        var symbol: String
        var offset: UInt
        var image: String
        var outerSymbol: String
        var outerOffset: UInt
    }
    struct Window {
        var requests = 0
        var bytes = 0
        /// Requests below 256 bytes, which no array of m or n numbers makes.
        var small = 0
        /// Requests by the innermost frame in the package's sources, with their sizes.
        var sites: [Site: [Int]] = [:]
        var lost = 0
    }

    private static func slot() -> UnsafeMutablePointer<ReviewMallocLogger?>? {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), "malloc_logger")?.assumingMemoryBound(to: ReviewMallocLogger?.self)
    }

    static func open() {
        _ = traceFrames; _ = traceLengths; _ = traceSizes
        var warm = [UnsafeMutableRawPointer?](repeating: nil, count: 4)
        _ = backtrace(&warm, 4)
        traceCount = 0; traceRequests = 0; traceBytes = 0; traceBusy = false; traceSmall = 0
        slot()?.pointee = { type, _, second, third, _, _ in
            // Bit 1: an allocation; with bit 2 a reallocation, whose size is the third argument.
            guard type & 2 != 0, !traceBusy else { return }
            traceBusy = true
            let size = Int(type & 4 != 0 ? third : second)
            traceRequests += 1
            traceBytes += size
            if size < traceFloor {
                traceSmall += 1
            } else if traceCount < 80_000 {
                traceLengths[traceCount] = backtrace(traceFrames + traceCount * 28, 28)
                traceSizes[traceCount] = size
                traceCount += 1
            }
            traceBusy = false
        }
    }

    /// Closes the window. A request belongs to the innermost frame whose symbol is of the
    /// modules `ZTronLPSimplex`, `ZTronLPNumerics` or `ZTronLPCore`, and with it the innermost
    /// frame of the files of the simplex engine (`offset` of the first, `outerOffset` of the
    /// second, both one byte before the return address, for `atos -offset`).
    static func close() -> Window {
        slot()?.pointee = nil
        var window = Window(requests: traceRequests, bytes: traceBytes, small: traceSmall)
        window.lost = traceRequests - traceSmall - traceCount
        var cache: [UnsafeMutableRawPointer: (String, UInt, String)?] = [:]
        func resolve(_ address: UnsafeMutableRawPointer) -> (String, UInt, String)? {
            if let known = cache[address] { return known }
            var info = Dl_info()
            var site: (String, UInt, String)? = nil
            if dladdr(address, &info) != 0, let name = info.dli_sname {
                let symbol = String(cString: name)
                let own = symbol.contains("ZTronLPSimplex") || symbol.contains("ZTronLPNumerics") || symbol.contains("ZTronLPCore")
                if own, !symbol.contains("ZTronLPSimplexTests"), !symbol.contains("ReviewSPX01") {
                    site = (symbol, UInt(bitPattern: address) - UInt(bitPattern: info.dli_fbase) - 1, info.dli_fname.map { String(cString: $0) } ?? "?")
                }
            }
            cache[address] = .some(site)
            return site
        }
        if let wanted = ProcessInfo.processInfo.environment["REVIEW_ALLOC_DUMP"] {
            var shown = 0
            for k in 0..<traceCount where shown < 2 {
                var names: [String] = []
                for f in 0..<Int(traceLengths[k]) {
                    guard let address = traceFrames[k * 28 + f] else { continue }
                    var info = Dl_info()
                    names.append(dladdr(address, &info) != 0 && info.dli_sname != nil ? String(cString: info.dli_sname) : "?")
                }
                if names.contains(where: { $0.contains(wanted) }) {
                    shown += 1
                    print("ALLOCSTACK \(traceSizes[k]) bytes: \(names.prefix(9).map { String($0.prefix(90)) })")
                }
            }
        }
        for k in 0..<traceCount {
            var inner: (String, UInt, String)? = nil
            var engine: (String, UInt, String)? = nil
            for f in 0..<Int(traceLengths[k]) {
                guard let address = traceFrames[k * 28 + f], let site = resolve(address) else { continue }
                if inner == nil { inner = site }
                if site.0.contains("12SimplexEngine") || site.0.contains("ZTronLPSimplex") { engine = site; break }
            }
            let key = Site(
                symbol: inner?.0 ?? "(not in the package)", offset: inner?.1 ?? 0, image: inner?.2 ?? "",
                outerSymbol: engine?.0 ?? "", outerOffset: engine?.1 ?? 0)
            window.sites[key, default: []].append(traceSizes[k])
        }
        return window
    }

    /// m rows of three to five ones over n columns, half of them boxed in [0, 2], sides 1 or
    /// 2 (all of them in the second form), costs near 1 to 3. `covering`: "at least", minimized, so that the all-logical basis
    /// is dual feasible and violates every row (the dual loop; the primal method's phase 1).
    /// Otherwise "at most" with larger sides, maximized: the all-logical basis is feasible
    /// (the primal method's phase 2).
    static func lp(rows m: Int, columns n: Int, covering: Bool) -> CompiledLP {
        var rng = SeededGenerator(seed: UInt64(m * 1_000 + n))
        var entries: [(row: Int, col: Int, value: Double)] = []
        for i in 0..<m {
            var used: Set<Int> = [i % n]
            let size = rng.integer(in: 3...5)
            while used.count < size { used.insert(rng.integer(in: 0...(n - 1))) }
            for j in used.sorted() { entries.append((i, j, 1)) }
        }
        let c = (0..<n).map { _ in Double(rng.integer(in: 1...3)) + 0.001 * rng.uniform() }
        let side = (0..<m).map { _ in Double(rng.integer(in: 1...2)) }
        return CompiledLP(
            a: SparseCSC.fromTriplets(rows: m, cols: n, entries), c: covering ? c : c.map { -$0 }, xl: [Double](repeating: 0, count: n),
            xu: (0..<n).map { $0 % 2 == 0 || !covering ? 2 : .infinity }, rl: covering ? side : [Double](repeating: -.infinity, count: m),
            ru: covering ? [Double](repeating: .infinity, count: m) : side.map { $0 + 3 })
    }

    struct PerPivot {
        var requests: Double
        var bytes: Double
        /// Requests of 256 bytes or more an iteration, and those below.
        var large: Double
        var small: Double
        var lost: Int
        var pivots: Int
        /// Requests a pivot by site, and the size of one.
        var sites: [(site: Site, perPivot: Double, sizes: [Int])]
        var phase1: Int
        var method: Simplex.Method
        var factorizations: [Int]
    }

    /// What `longer − shorter` more iterations of one run ask the allocator for: the run is
    /// made three times from the all-logical basis on one engine (once to let every buffer
    /// grow), with an iteration limit, and the two windows are subtracted.
    static func perPivot(
        _ lp: CompiledLP, _ method: Simplex.Method, shorter: Int = 20, longer: Int = 60, floor: Int = 256,
        context: SolveContext = SolveContext()
    ) async throws -> PerPivot {
        traceFloor = floor
        var engine = Simplex(method, pricing: .devex, factorization: .denseLU, perturbation: .onStall, scaling: .none)
            .makeEngine(for: lp, context: context)
        var gate = WorkGate(deadline: .none)
        _ = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: longer + 20, gate: &gate)
        var windows: [Window] = []
        var factorizations: [Int] = []
        var last: SimplexOutcome? = nil
        for limit in [shorter, longer] {
            open()
            let outcome = try await engine.run(method: method, warmStart: .none, cutoff: nil, iterationLimit: limit, gate: &gate)
            windows.append(close())
            #expect(outcome.iterations == limit, "\(outcome.iterations) iterations for a limit of \(limit), status \(outcome.status)")
            factorizations.append(outcome.refactorizations)
            last = outcome
        }
        let pivots = longer - shorter
        var sites: [(site: Site, perPivot: Double, sizes: [Int])] = []
        for (site, sizes) in windows[1].sites {
            let more = sizes.count - (windows[0].sites[site]?.count ?? 0)
            if more != 0 { sites.append((site, Double(more) / Double(pivots), Array(Set(sizes)).sorted())) }
        }
        sites.sort { $0.perPivot > $1.perPivot }
        return PerPivot(
            requests: Double(windows[1].requests - windows[0].requests) / Double(pivots),
            bytes: Double(windows[1].bytes - windows[0].bytes) / Double(pivots),
            large: Double((windows[1].requests - windows[1].small) - (windows[0].requests - windows[0].small)) / Double(pivots),
            small: Double(windows[1].small - windows[0].small) / Double(pivots), lost: windows[1].lost + windows[0].lost,
            pivots: pivots, sites: sites,
            phase1: last?.phase1Iterations ?? -1, method: last?.finalMethod ?? method, factorizations: factorizations)
    }
}

@Suite(.serialized) struct ReviewSPX01GroupAllocProbe {
    typealias A = ReviewSPX01GroupAllocations

    @Test func whatAPivotAsksTheAllocatorFor() async throws {
        let m = 331, n = 419
        let cases: [(String, CompiledLP, Simplex.Method)] = [
            ("dual loop", A.lp(rows: m, columns: n, covering: true), .dual),
            ("primal loop, phase 1", A.lp(rows: m, columns: n, covering: true), .primal),
            ("primal loop, phase 2", A.lp(rows: m, columns: n, covering: false), .primal),
        ]
        let env = ProcessInfo.processInfo.environment
        let shorter = Int(env["REVIEW_ALLOC_SHORTER"] ?? "") ?? 20, longer = Int(env["REVIEW_ALLOC_LONGER"] ?? "") ?? 60
        for (label, lp, method) in cases {
            let r = try await A.perPivot(lp, method, shorter: shorter, longer: longer, floor: Int(env["REVIEW_ALLOC_FLOOR"] ?? "") ?? 256)
            print("ALLOC \(label) (m \(m), n \(n)): \(r.large) requests of 256 bytes or more an iteration, \(r.small) smaller, \(r.bytes) bytes, over \(r.pivots) iterations, \(r.lost) not traced; phase-1 iterations of the longer run \(r.phase1), method \(r.method), factorizations \(r.factorizations)")
            for s in r.sites.prefix(40) {
                print("ALLOC   \(s.perPivot) a pivot, sizes \(s.sizes.prefix(6)): inner 0x\(String(s.site.offset, radix: 16)) outer 0x\(String(s.site.outerOffset, radix: 16)) \(s.site.symbol.prefix(110)) <- \(s.site.outerSymbol.prefix(110))")
                if s.site.image != "" { print("ALLOCIMAGE \(s.site.image)") }
            }
        }
    }
}
