# MPR-03.7, the stub the tests are seen red against: the kind exists and is never planted.
G = 'Sources/ZTronLPTestSupport/Generators.swift'
FT = 'Tests/ZTronLPTestSupportTests/FixtureTests.swift'

KIND_OLD = '''    /// The same with one bound that cuts into that range: the row does not imply it, and
    /// rule P6 leaves the column.
    case boundedSingleton
'''
KIND_NEW = '''    /// The same with one bound that cuts into that range: the row does not imply it, and
    /// rule P6 leaves the column.
    case boundedSingleton
    /// A continuous column with a cost and one or two entries in rows of the base, joined
    /// to a column of the base by a new equality row of the two (specification v0.2 §7.8,
    /// MPR-03.7): what the doubleton equations remove. Planted only when `kinds` names it,
    /// and in neither `allCases` nor `everyKind` (`plantable` has it).
    case doubleton
'''
EVERY_OLD = '''    public static let everyKind: [PlantedColumnKind] = allCases + [.impliedFreeSingleton, .boundedSingleton]
}
'''
EVERY_NEW = '''    public static let everyKind: [PlantedColumnKind] = allCases + [.impliedFreeSingleton, .boundedSingleton]

    /// Every kind the generator can plant: `everyKind`, then `.doubleton` (MPR-03.7). The
    /// order in which the generator filters the kinds it is given. `.doubleton` comes last
    /// and is not in `everyKind`: a list without it is drawn from as before, and the tests
    /// of earlier groups that plant with `everyKind` and pin their instances by seed keep
    /// those instances.
    public static let plantable: [PlantedColumnKind] = everyKind + [.doubleton]
}
'''

STUB_CAN = '''            case .boundedSingleton: return !anchors.isEmpty
            case .doubleton: return false                     // STUB of step MPR-03.7
            }
'''
STUB_PLANT = '''            case .boundedSingleton: column = plantImpliedSingleton(cut: true, using: &rng)
            case .doubleton: preconditionFailure("STUB of step MPR-03.7")
            }
'''

EDITS = [
    ('replace', G, KIND_OLD, KIND_NEW),
    ('replace', G, EVERY_OLD, EVERY_NEW),
    ('replace', G, '''            case .boundedSingleton: return !anchors.isEmpty
            }
''', STUB_CAN),
    ('replace', G, '''            case .boundedSingleton: column = plantImpliedSingleton(cut: true, using: &rng)
            }
''', STUB_PLANT),
    ('replace', G,
     '''        let sample = PlantedColumnKind.everyKind.filter { kinds.contains($0) && work.canPlant($0) }.shuffled(using: &rng)
''',
     '''        let sample = PlantedColumnKind.plantable.filter { kinds.contains($0) && work.canPlant($0) }.shuffled(using: &rng)
'''),
    ('replace', G,
     '''                let possible = PlantedColumnKind.everyKind.filter { kinds.contains($0) && work.canPlant($0) }
''',
     '''                let possible = PlantedColumnKind.plantable.filter { kinds.contains($0) && work.canPlant($0) }
'''),
    # The one exhaustive switch over the kinds in a test.
    ('replace', FT,
     '''                case .impliedFreeSingleton, .boundedSingleton:
                    // PRE-12.2: not in the default mix, which this test draws.
                    Issue.record(label)
''',
     '''                case .impliedFreeSingleton, .boundedSingleton, .doubleton:
                    // PRE-12.2, and MPR-03.7 for the doubleton: not in the default mix, which
                    // this test draws.
                    Issue.record(label)
'''),
]
