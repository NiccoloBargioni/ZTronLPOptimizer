// Probe only (never in a kit): what the refinement pass ended with.
package struct RefineEnd { package var status: String; package var ray: [Double]?; package var iterations: Int; package var dual: Double; package var target: Double }
nonisolated(unsafe) package var refineEnds: [RefineEnd] = []
