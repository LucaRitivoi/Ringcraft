import Foundation

enum FState { case idle, strike, down, shoot }
enum ClRole { case att, def }
enum GPos { case top, bot }
enum StrikePhase { case wind, ext, hold, ret }

/// Head spring: offsets (u forward, v sideways, y up) with velocities.
struct HeadSpring { var u = 0.0, v = 0.0, y = 0.0, vu = 0.0, vv = 0.0, vy = 0.0 }
struct Slip { var dir = 0.0; var t = 9.0; var dur = 0.34 }
struct ZoneHP { var cur = 100.0, perm = 100.0, t = 9.0 }
struct BodyHP {
    var head = ZoneHP(), body = ZoneHP(), leg = ZoneHP()
    subscript(z: Zone) -> ZoneHP {
        get { switch z { case .head: return head; case .body: return body; case .leg: return leg } }
        set { switch z { case .head: head = newValue; case .body: body = newValue; case .leg: leg = newValue } }
    }
}
struct FStats { var power = 1.0, speed = 1.0, chin = 1.0, reach = 1.0, cardio = 1.0, grap = 1.0, tdd = 1.0, sub = 1.0 }

/// Fight statistics for the whole fight.
struct FightStats {
    var thr = 0.0, lnd = 0.0, sigA = 0.0, sigL = 0.0, hA = 0.0, hL = 0.0, bA = 0.0, bL = 0.0, lA = 0.0, lL = 0.0
    var kd = 0.0, wob = 0.0, legEv = 0.0, bodyEv = 0.0, tdA = 0.0, td = 0.0, subA = 0.0, sub = 0.0, ctrl = 0.0
}

/// Per-round counters (created at the start of each round by the fight flow).
final class RoundData {
    var miss = 0.0, ev = 0.0, blk = 0.0, dmg = 0.0, sig = 0.0, rocks = 0.0
    var tdA = 0.0, td = 0.0, spr = 0.0, ctrl = 0.0, botT = 0.0
    var hurtT = 0.0, segs = 0.0, s0 = 0.0, sm0 = 0.0
    var lk: [String: Int] = [:]
}

struct Rest {
    var L = Vec3(x: 0, y: 0, z: 0), R = Vec3(x: 0, y: 0, z: 0), FL = Vec3(x: 0, y: 0, z: 0), FR = Vec3(x: 0, y: 0, z: 0)
    var elL: Vec3? = nil, elR: Vec3? = nil
    var sq = 0.0
    subscript(l: Limb) -> Vec3 {
        get { switch l { case .L: return L; case .R: return R; case .FL: return FL; case .FR: return FR } }
        set { switch l { case .L: L = newValue; case .R: R = newValue; case .FL: FL = newValue; case .FR: FR = newValue } }
    }
}
struct Pose {
    var hip = Vec3(x: 0, y: 0, z: 0), sh = Vec3(x: 0, y: 0, z: 0), head = Vec3(x: 0, y: 0, z: 0)
    var rest = Rest()
    var Fc = Vec2(x: 1, y: 0), Rc = Vec2(x: 0, y: 1)     // facing / right after the stance twist (x,z)
    var F = Vec2(x: 1, y: 0), R = Vec2(x: 0, y: 1)
}
struct Limbs {
    var L = Vec3(x: 0, y: 0, z: 0), R = Vec3(x: 0, y: 0, z: 0), FL = Vec3(x: 0, y: 0, z: 0), FR = Vec3(x: 0, y: 0, z: 0)
    subscript(l: Limb) -> Vec3 {
        get { switch l { case .L: return L; case .R: return R; case .FL: return FL; case .FR: return FR } }
        set { switch l { case .L: L = newValue; case .R: R = newValue; case .FL: FL = newValue; case .FR: FR = newValue } }
    }
}
struct FootStep { var x = 0.0, z = 0.0, fx = 0.0, fz = 0.0, tx = 0.0, tz = 0.0, t = 1.0 }
struct Feet { var L = FootStep(), R = FootStep() }

final class StrikeState {
    let def: Strike
    let key: String
    let id: Int
    var t = 0.0
    var phase: StrikePhase = .wind
    var hit = false
    let tm: Double
    var from: Vec3
    var aim = Vec3(x: 0, y: 0, z: 0)
    var locked = false
    var spd = 0.0
    var prev: Vec3? = nil
    var pv: Vec3? = nil
    var dw: Double
    var de: Double
    var cost: Double? = nil
    var hold: Vec3? = nil
    init(def: Strike, key: String, id: Int, tm: Double, from: Vec3) {
        self.def = def; self.key = key; self.id = id; self.tm = tm; self.from = from
        dw = def.wind * tm; de = def.ext * (0.85 + 0.15 * tm)
    }
}

struct ShootState { var t = 0.0; var id = 0; var hit = false; var drive = false }
struct TdDrive { var t = 0.0; var fc = false }
struct ArmOv { var side: String; var pt: Vec3; var other: String }
struct BufferedStrike { var key: String; var t: Double }

final class Fighter {
    var id = ""
    var name = ""
    var x = 0.0, z = 0.0, yaw = 0.0
    var Fx = 1.0, Fz = 0.0, Rx = 0.0, Rz = 1.0
    var vx = 0.0, vz = 0.0, kx = 0.0, kz = 0.0
    var side = 1.0
    var skin = "#c98f67", trunks = "#4a86d9", glove = "#c9302c", hair = "#1b1b1b"
    var health = 100.0, stamina = 100.0, stamMax = 100.0
    var htw = 0.0, htwV = 0.0
    var fallT = 0.0, fallDelay = 0.2, fallDur = 0.8
    var lastBlow: Vec2? = nil
    var rock = 0.0, legDmg = 0.0, wob = 0.0, duck = 0.0, duckIn = 0.0
    var moveF = 0.0, moveS = 0.0
    var leanA = 0.08, leanV = 0.0, leanT = 0.08
    var phi = 0.7
    var hd = HeadSpring()
    var slip = Slip()
    var dodgeCd = 0.0
    var fdx = -1.0, fdz = 0.0, fkx = 0.0, fkz = 1.0
    var lowIn = false
    var lowBlk = 0.0
    var hop = 0.0
    var cl: ClRole? = nil
    var clRole: ClRole? = nil
    var clK = 0.0, clT = 0.0, clEsc = 0.0
    var shoot: ShootState? = nil
    var shK = 0.0, sprT = 0.0
    var td = false
    var esc = 0.0, tdT = 0.0
    var cele = 0.0, sad = 0.0
    var guardPts = 100.0                    // `guard` in the web game
    var guardBrk = 0.0, gHitT = 9.0
    var spin = 0.0
    var hp = BodyHP()
    var gnp = 0.0
    var gnpOn = false
    var gpDmg = 0.0
    var tko = false
    var state: FState = .idle
    var strike: StrikeState? = nil
    var recover = 0.0, stun = 0.0
    var buffer: BufferedStrike? = nil
    var blockT = 0.0, hitT = 0.0, cWin = 0.0
    var chain = 0.0, chainT = 0.0
    var lastKey = ""
    var chainN = 0
    var clk = 0.0
    var lastImp = -9.0
    var blockIn = false
    var blk = 0.0, blkAge = 9.0
    var flash = 0.0
    var gv = 1.0
    var walk = 0.0
    var fall = 0.0
    var downT = 0.0
    var getup = 8.0
    var getting = false
    var kd = 0, rkd = 0
    var final = false
    var ph = Double.random(in: 0..<6)
    var cc = 0.0, ccT = 0.0
    var score = 0.0, rscore = 0.0
    var landed = 0.0, thrown = 0.0, rlanded = 0.0, rthrown = 0.0, rtaken = 0.0, counters = 0.0
    var pose = Pose()
    var limbs = Limbs()
    var opp: Fighter!
    var stats = FStats()
    var bulk = 1.0
    var fs = FightStats()

    // fields the web game adds on the fly
    var wobOn = false
    var gasT = -9.0, gasPop = -9.0
    var lastThrowT = -9.0, lastLandT = 0.0, lastGnpT = 0.0, lastAttT = -9.0, gnpT = -9.0
    var kAlt = false
    var chainKeys: [String] = []
    var outLog: [Double] = []
    var rowN = 0.0, rowT = -9.0
    var unN = 0.0, unT = -9.0, unans = 0.0
    var gBlkT = 0.0
    var flashKO = false
    var getT = 0.0
    var permMul = 1.0
    var ft: Feet? = nil
    var rd: RoundData? = nil
    var cageSaid = false
    var clPush = false
    var clRel = 0.0
    var subm: String? = nil
    var gnpAlt = false
    var armOv: ArmOv? = nil
    var gplHeld = false

    // ground game
    var tdDrive: TdDrive? = nil
    var gpos: GPos? = nil
    var gpBlend = 0.0
    var gjCur: [String: Vec3]? = nil
    var gjBase: [String: Vec3]? = nil

    init() {}
}
