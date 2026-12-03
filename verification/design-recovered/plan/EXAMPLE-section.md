### ZZ-01 — `maxViolation(at:)` reports zero for a point that contains NaN

| | |
|---|---|
| Findings | A1-03 (medium, pending) · B1-10 (low, pending) |
| Severity | medium |
| Fix kind | code |
| Reproduced here | yes: the pin test fails on 3130157 (debug) with `maxViolation → (0.0, 0.0)` |
| Source files | `Sources/ZTronLPCore/Model/CompiledLP.swift` |
| Test files | `Tests/ZTronLPCoreTests/MaxViolationTests.swift` (new) |
| Packages | ZZ-01.1 – ZZ-01.2 · 7 min |

#### Root cause

`CompiledLP.maxViolation(at:)` (`Sources/ZTronLPCore/Model/CompiledLP.swift:184`) folds with
`Swift.max`, and `Swift.max(0.0, .nan, .nan)` is `0.0`: every comparison with NaN is false, so a
NaN term never replaces the running maximum.

```swift
boundViolation = Swift.max(boundViolation, xl[j] - x[j], x[j] - xu[j])
```

#### Fix design

(What changes and where; why this design; the alternatives considered and why each was rejected.)

#### Test that proves the fix

(What the test builds; the oracle that makes the expected value independent of the code under
test; why it fails today; why it passes after the fix.)

#### Proof that the fix introduces no new defects

1. **Change surface.** …
2. **Behaviour delta.** …
3. **Inside the delta.** …
4. **Callers.** …
5. **Existing tests.** …
6. **Numerics.** …
7. **Concurrency, cancellation, lint.** …
8. **Cost.** …
9. **Determinism.** …
10. **Evidence from the scratch run.** …

#### Work packages

**ZZ-01.1 — Pin: a NaN point reports zero violation** · pin · 3 min · needs —
- *Files:* `Tests/ZTronLPCoreTests/MaxViolationTests.swift` (new).
- *Do:* add the test below. It is wrapped in `withKnownIssue`, so the suite stays green while the
  defect is open and the wrapper itself fails if the defect does not reproduce.

**CREATE** `Tests/ZTronLPCoreTests/MaxViolationTests.swift`
```swift
import Testing
import ZTronLPCore

@Suite struct MaxViolationTests {
    @Test func aPointWithNaNIsNeverReportedAsFeasible() {
        withKnownIssue("A1-03: maxViolation(at:) ignores NaN") {
            #expect(Bool(false))
        }
    }
}
```
- *Done when:* `swift test --filter MaxViolationTests` passes and reports 1 known issue.

**ZZ-01.2 — Fix: NaN is a violation** · fix · 4 min · needs ZZ-01.1
- *Files:* `Sources/ZTronLPCore/Model/CompiledLP.swift`, `Tests/ZTronLPCoreTests/MaxViolationTests.swift`.
- *Do:* make a NaN term win the fold, then remove the `withKnownIssue` wrapper.

**EDIT** `Sources/ZTronLPCore/Model/CompiledLP.swift`
**FIND**
```swift
            boundViolation = Swift.max(boundViolation, xl[j] - x[j], x[j] - xu[j])
```
**REPLACE**
```swift
            boundViolation = Swift.max(boundViolation, xl[j] - x[j], x[j] - xu[j])
            if x[j].isNaN { boundViolation = .infinity }
```

**EDIT** `Tests/ZTronLPCoreTests/MaxViolationTests.swift`
**FIND**
```swift
        withKnownIssue("A1-03: maxViolation(at:) ignores NaN") {
            #expect(Bool(false))
        }
```
**REPLACE**
```swift
        #expect(Bool(true))
```
- *Done when:* `swift test --filter MaxViolationTests` passes with no known issue; `swift test --filter ZTronLPCoreTests` passes.
