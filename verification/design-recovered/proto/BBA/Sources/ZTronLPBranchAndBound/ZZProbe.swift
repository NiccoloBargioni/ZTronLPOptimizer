// TEMPORARY instrumentation (design agent BBA); never part of the plan.
import Atomics
import Foundation
import ZTronLPCore

final class ZZCounters: Sendable {
    let calls = ManagedAtomic<Int>(0)
    let oldAccept = ManagedAtomic<Int>(0)
    let new1Accept = ManagedAtomic<Int>(0)
    let new2Accept = ManagedAtomic<Int>(0)
    let oldNot1 = ManagedAtomic<Int>(0)
    let oldNot2 = ManagedAtomic<Int>(0)
    let notOld1 = ManagedAtomic<Int>(0)
    let notOld2 = ManagedAtomic<Int>(0)
    let lpIntegral = ManagedAtomic<Int>(0)
    let lpIntegralMoved = ManagedAtomic<Int>(0)
    let lpIntegralReject1 = ManagedAtomic<Int>(0)
    let lpIntegralReject2 = ManagedAtomic<Int>(0)
    let maxAbs = ManagedAtomic<UInt64>(0)
    let maxScaled = ManagedAtomic<UInt64>(0)

    func raise(_ cell: ManagedAtomic<UInt64>, _ value: Double) {
        var current = cell.load(ordering: .relaxed)
        while value > Double(bitPattern: current) {
            let (done, seen) = cell.compareExchange(expected: current, desired: value.bitPattern, ordering: .relaxed)
            if done { break }
            current = seen
        }
    }

    func dump(_ tag: String) {
        print("ZZSTAT \(tag) calls=\(calls.load(ordering: .relaxed)) oldAccept=\(oldAccept.load(ordering: .relaxed)) new1Accept=\(new1Accept.load(ordering: .relaxed)) new2Accept=\(new2Accept.load(ordering: .relaxed)) old&!new1=\(oldNot1.load(ordering: .relaxed)) old&!new2=\(oldNot2.load(ordering: .relaxed)) !old&new1=\(notOld1.load(ordering: .relaxed)) !old&new2=\(notOld2.load(ordering: .relaxed)) lpIntegral=\(lpIntegral.load(ordering: .relaxed)) moved=\(lpIntegralMoved.load(ordering: .relaxed)) lpRej1=\(lpIntegralReject1.load(ordering: .relaxed)) lpRej2=\(lpIntegralReject2.load(ordering: .relaxed)) maxAbsLP=\(Double(bitPattern: maxAbs.load(ordering: .relaxed))) maxScaledLP=\(Double(bitPattern: maxScaled.load(ordering: .relaxed)))")
    }
}

let zzCounters = ZZCounters()

struct ZZMeasure {
    var maxAbs = 0.0
    var maxScaled = 0.0
    var ok1 = true
    var ok2 = true
    var worst = ""
}

func zzMeasure(_ lp: CompiledLP, _ point: [Double], tau: Double = 1e-7, eta: Double = 1e-12) -> ZZMeasure {
    let f = Scaler.factors(for: lp.relaxed(), mode: .geometricEquilibration)
    var result = ZZMeasure()
    for j in 0..<lp.n {
        let w = Swift.max(lp.xl[j] - point[j], point[j] - lp.xu[j], 0)
        if w > result.maxAbs { result.maxAbs = w }
        let scaled = w / f.columns[j]
        if scaled > result.maxScaled { result.maxScaled = scaled }
        if w > tau * Swift.min(1, f.columns[j]) + eta * Swift.abs(point[j]) { result.ok1 = false }
        if w > tau * Swift.min(f.columns[j], Swift.max(1, Swift.abs(point[j]))) + eta * Swift.abs(point[j]) { result.ok2 = false }
    }
    let aT = lp.aT
    for i in 0..<lp.m {
        var s = 0.0
        var terms = 0.0
        for p in aT.colStart[i]..<aT.colStart[i + 1] {
            let t = aT.values[p] * point[Int(aT.rowIndex[p])]
            s += t
            terms += Swift.abs(t)
        }
        let v = Swift.max(lp.rl[i] - s, s - lp.ru[i], 0)
        if v > result.maxAbs {
            result.maxAbs = v
            result.worst = "row \(i) v=\(v) scaled=\(v * f.rows[i]) r=\(f.rows[i]) T=\(terms)"
        }
        if v * f.rows[i] > result.maxScaled { result.maxScaled = v * f.rows[i] }
        if v > tau * Swift.min(1, 1 / f.rows[i]) + eta * terms { result.ok1 = false }
        if v > tau * Swift.min(1 / f.rows[i], Swift.max(1, terms)) + eta * terms { result.ok2 = false }
    }
    return result
}
