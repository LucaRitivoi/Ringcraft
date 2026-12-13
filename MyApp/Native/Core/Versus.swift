import Foundation

// Port of "local versus: two players on one screen" join state and helpers.

final class VersusJoin {
    var src: [InputSource?] = [nil, nil]
    var prev: [Int: [Bool]] = [:]
}
var VSJ: VersusJoin? = nil

func vsSame(_ a: InputSource?, _ b: InputSource?) -> Bool {
    guard let a = a, let b = b, a.kind == b.kind else { return false }
    if a.kind == .kb { return true }
    if a.kind == .kbs || a.kind == .tch { return a.side == b.side }
    return a.idx == b.idx
}

@discardableResult
func vsJoin(_ src: InputSource) -> Bool {
    guard let j = VSJ else { return false }
    if j.src.contains(where: { vsSame($0, src) }) { return false }
    let k = j.src[0] != nil ? 1 : 0
    if j.src[k] != nil { return false }
    j.src[k] = src
    sfx.bell(1)
    return true
}

func vsLeave(_ src: InputSource) {
    guard let j = VSJ else { return }
    guard let k = j.src.firstIndex(where: { vsSame($0, src) }) else { return }
    j.src[k] = nil
    if k == 0 && j.src[1] != nil { j.src[0] = j.src[1]; j.src[1] = nil }
}

func vsStart() -> Bool {
    guard let j = VSJ, j.src[0] != nil, j.src[1] != nil else { return false }
    VS = VersusState(src: j.src)
    VSJ = nil
    PS.removeAll()
    return true
}
