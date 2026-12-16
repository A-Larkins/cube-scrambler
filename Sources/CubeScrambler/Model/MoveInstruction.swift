import Foundation

/// Plain-English description of a single turn.
///
/// Standard notation: a letter alone is a clockwise quarter turn of that side, a prime (')
/// is counterclockwise, and a 2 is a half turn - clockwise and counterclockwise always as
/// you see them looking straight at the side being turned. Every instruction leads with
/// exactly that, so the words match the notation the way any cuber reads it. Underneath,
/// a second line says where the stickers you can see from the front actually go, because
/// "clockwise" for the back or the bottom is hard to picture while facing the front.
///
/// The direction is not hand-written per move. It is computed from the same rotation axis
/// and sign that drives the 3D animation (`Move.rotationAxis` / `Move.signedAngle`), so
/// the sentence and the animation cannot disagree - if one is wrong they are both wrong,
/// and `DirectionTests` catches it.
struct MoveInstruction {
    let move: Move
    /// e.g. "RIGHT"
    let faceName: String
    /// e.g. "front column of the right face" - the stickers the direction describes.
    let sliceName: String
    /// "UP", "DOWN", "LEFT" or "RIGHT" - nil for half turns, where direction is meaningless.
    let direction: String?

    var headline: String { move.prettyNotation }

    /// What to call the part you turn: "side" for left and right, "layer" for the rest.
    var partName: String {
        switch move.face {
        case .R, .L: return "side"
        case .U, .D, .B: return "layer"
        case .F: return "face"
        }
    }

    /// "clockwise" for a plain move, "counterclockwise" for a prime, nil for a half turn.
    /// Always as seen looking straight at the side being turned.
    var rotation: String? {
        switch move.amount {
        case 1: return "clockwise"
        case 3: return "counterclockwise"
        default: return nil
        }
    }

    /// A circular arrow for the rotation: clockwise, counterclockwise, or both ways round
    /// for a half turn.
    var symbol: String {
        switch move.amount {
        case 1: return "\u{21BB}"
        case 3: return "\u{21BA}"
        default: return "\u{27F2}"
        }
    }

    /// Back, left and bottom turn on a side that faces away from you, so from where you
    /// stand you see them from the wrong side - and from the wrong side every turn runs
    /// the opposite way. B\u{2032} is counterclockwise looking at the back, which from the
    /// front looks clockwise. That is correct, but it reads like a bug unless it is said.
    var isSeenFromBehind: Bool { [.B, .L, .D].contains(move.face) }

    /// Spells out the reversal for a hidden side, nil for a side you look at directly or
    /// for a half turn (which looks the same from either side).
    var reversalNote: String? {
        guard isSeenFromBehind, let rotation else { return nil }
        let looks = rotation == "clockwise" ? "counterclockwise \u{21BA}" : "clockwise \u{21BB}"
        let from: String
        switch move.face {
        case .B: from = "the front"
        case .L: from = "the right"
        default: from = "above"
        }
        return "From \(from) it looks \(looks) \u{2014} that\u{2019}s correct, "
            + "you\u{2019}re seeing it from the other side."
    }

    /// The short imperative, e.g. "RIGHT side clockwise" or "TOP layer counterclockwise".
    var sentence: String {
        guard let rotation else {
            return "\(faceName) \(partName) twice (180\u{00B0})"
        }
        return "\(faceName) \(partName) \(rotation)"
    }

    /// A second line: whose clockwise, and what that looks like from where you are.
    var detail: String {
        guard let direction, let rotation else {
            return "Two quarter turns. Either direction works \u{2014} it ends up the same."
        }
        let looking = "\(rotation.prefix(1).uppercased())\(rotation.dropFirst()) "
            + "looking straight at the \(faceName.lowercased()) side"
        let motion: String
        switch (move.face, direction) {
        case (.R, "UP"), (.L, "UP"):
            motion = "the front of that side rolls up and over the top, away from you."
        case (.R, "DOWN"), (.L, "DOWN"):
            motion = "the front of that side rolls down and underneath, toward the bottom."
        case (.U, _):
            motion = "the top row facing you slides to the \(direction.lowercased())."
        case (.D, _):
            motion = "the bottom row facing you slides to the \(direction.lowercased())."
        case (.F, _):
            motion = "the top edge moves \(direction.lowercased())."
        case (.B, _):
            motion = "seen from the front, its top edge slides to YOUR \(direction.lowercased())."
        default:
            motion = "the \(sliceName) moves \(direction.lowercased())."
        }
        return looking + ": " + motion
    }
}

extension Move {

    /// Unit rotation axis for this turn: the face's outward normal.
    var rotationAxis: (x: Double, y: Double, z: Double) {
        let n = face.outwardNormal
        return (Double(n.x), Double(n.y), Double(n.z))
    }

    /// The turn as quarter turns taken the short way round: 1 clockwise, 2 half turn,
    /// -1 counter-clockwise. `amount` counts clockwise quarter turns only, so a prime
    /// arrives as 3; driving an animation straight off that value winds the layer three
    /// quarters clockwise to reach a position one quarter counter-clockwise away. The
    /// end state is identical, which is why the cube never looked wrong - but the motion
    /// is the opposite of what the arrow and the sentence promised.
    var signedQuarterTurns: Int { amount == 3 ? -1 : amount }

    /// Rotation angle in radians about `rotationAxis`, right-hand rule.
    ///
    /// A face turn is defined as clockwise *seen from outside that face*, which is a
    /// NEGATIVE rotation about the outward normal under the right-hand rule. Everything
    /// downstream - the SceneKit animation, the arrow, and the English sentence - reads
    /// its direction from this one expression.
    var signedAngle: Double { -Double.pi / 2 * Double(signedQuarterTurns) }

    /// A point on this face whose motion is easy to describe, and what to call it.
    /// Chosen to be an edge centre on a row/column the viewer can actually see.
    var probe: (point: (x: Int, y: Int, z: Int), name: String) {
        switch face {
        case .U: return ((0, 1, 1), "front row of the top face")
        case .D: return ((0, -1, 1), "front row of the bottom face")
        case .R: return ((1, 0, 1), "front column of the right face")
        case .L: return ((-1, 0, 1), "front column of the left face")
        case .F: return ((0, 1, 1), "top row of the front face")
        case .B: return ((0, 1, -1), "top row of the back face")
        }
    }

    /// The probe measured from the centre of its own face, so it points across the face
    /// rather than out from the cube. The arrow is drawn centred on this direction, which
    /// is what puts it over the same row or column the sentence talks about.
    var probeOffset: (x: Double, y: Double, z: Double) {
        let n = face.outwardNormal
        let p = probe.point
        return (Double(p.x - n.x), Double(p.y - n.y), Double(p.z - n.z))
    }

    /// Which way the probe point starts moving, as a unit vector in view space.
    /// This is the tangential velocity omega x r, with omega pointing along the rotation
    /// axis with the sign of `signedAngle`.
    var probeVelocity: (x: Double, y: Double, z: Double) {
        let n = face.outwardNormal
        let sign = signedAngle < 0 ? -1.0 : 1.0
        let w = (x: Double(n.x) * sign, y: Double(n.y) * sign, z: Double(n.z) * sign)
        let r = probeOffset
        return (w.y * r.z - w.z * r.y,
                w.z * r.x - w.x * r.z,
                w.x * r.y - w.y * r.x)
    }

    var instruction: MoveInstruction {
        let direction: String?
        if isHalfTurn {
            direction = nil
        } else {
            let v = probeVelocity
            direction = Move.directionName(v)
        }
        return MoveInstruction(move: self,
                               faceName: face.spokenName,
                               sliceName: probe.name,
                               direction: direction)
    }

    /// Names the dominant component of a view-space vector the way the viewer sees it.
    static func directionName(_ v: (x: Double, y: Double, z: Double)) -> String {
        let mags = [abs(v.x), abs(v.y), abs(v.z)]
        let axis = mags.firstIndex(of: mags.max()!)!
        switch axis {
        case 0: return v.x > 0 ? "RIGHT" : "LEFT"
        case 1: return v.y > 0 ? "UP" : "DOWN"
        default: return v.z > 0 ? "TOWARD YOU" : "AWAY FROM YOU"
        }
    }
}
