import Foundation

// Direct ports of the helpers at the top of the web game's script.

/// Metres per old sim unit (the strike table is still written in those units).
let SC = 0.0075
let HIP_H = 0.81, TORS = 0.615, NECKL = 0.30, MIN_SEP = 0.85
let ROUND_T = 300.0, CLOCK_K = 2.0, ROUNDS = 3, RLIM = 3.85

@inline(__always) func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double { v < a ? a : (v > b ? b : v) }
@inline(__always) func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
@inline(__always) func rnd(_ a: Double, _ b: Double) -> Double { a + Double.random(in: 0..<1) * (b - a) }
@inline(__always) func eIn(_ t: Double) -> Double { t * t }
@inline(__always) func eOut(_ t: Double) -> Double { 1 - (1 - t) * (1 - t) }
@inline(__always) func eIO(_ t: Double) -> Double { t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2 }
@inline(__always) func hyp(_ a: Double, _ b: Double) -> Double { (a * a + b * b).squareRoot() }
func pick<T>(_ a: [T]) -> T { a[Int.random(in: 0..<a.count)] }

struct Vec2 { var x: Double; var y: Double }
struct Vec3 { var x: Double; var y: Double; var z: Double }
func mix(_ a: Vec2, _ b: Vec2, _ k: Double) -> Vec2 { Vec2(x: lerp(a.x, b.x, k), y: lerp(a.y, b.y, k)) }
