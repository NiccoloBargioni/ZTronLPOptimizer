S = 'Tests/ZTronLPCoreTests/PRE15SwitchTests.swift'
EDITS = [
(S,
'''                let near = index == 0 ? [0, 1, 2, 3] : [0, 1]
''',
'''                let near: [Int32] = index == 0 ? [0, 1, 2, 3] : [0, 1]
'''),
]
