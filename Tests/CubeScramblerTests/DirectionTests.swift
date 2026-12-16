import XCTest
@testable import CubeScrambler

/// The app's whole reason to exist is that "L'" doesn't tell you which way to turn.
/// These tests pin the English sentence to the actual motion of the cube, so a wrong
/// instruction is a red build rather than something you discover with a cube in hand.
final class DirectionTests: XCTestCase {

    /// What each clockwise quarter turn should read as, in the fixed front-on frame.
    /// Written out independently of the code that generates it.
    private let expected: [Face: String] = [
        .U: "LEFT",   // the front row of the top slides left
        .D: "RIGHT",
        .R: "UP",     // the front column of the right face rises
        .L: "DOWN",
        .F: "RIGHT",
        .B: "LEFT"
    ]

    func testClockwiseDirectionsMatchTheWrittenTable() {
        for (face, direction) in expected {
            XCTAssertEqual(Move(face, 1).instruction.direction, direction, face.letter)
        }
    }

    func testPrimeIsAlwaysTheOppositeDirection() {
        let opposite = ["LEFT": "RIGHT", "RIGHT": "LEFT", "UP": "DOWN", "DOWN": "UP"]
        for face in Face.allCases {
            let cw = Move(face, 1).instruction.direction!
            XCTAssertEqual(Move(face, 3).instruction.direction, opposite[cw], "\(face.letter)'")
        }
    }

    /// The bug this pins: a prime used to animate as three quarter turns the clockwise
    /// way. It landed in the right place, so nothing looked broken until you tried to
    /// follow it with a cube in your hands and turned the layer the opposite way.
    func testEveryTurnAnimatesTheShortWayRound() {
        for face in Face.allCases {
            XCTAssertEqual(Move(face, 1).signedQuarterTurns, 1, "\(face.letter)")
            XCTAssertEqual(Move(face, 2).signedQuarterTurns, 2, "\(face.letter)2")
            XCTAssertEqual(Move(face, 3).signedQuarterTurns, -1, "\(face.letter)'")

            for amount in 1...3 {
                let move = Move(face, amount)
                let quarters = move.signedAngle / (.pi / 2)
                XCTAssertLessThanOrEqual(abs(quarters), 2.0001,
                                         "\(move.notation) sweeps \(quarters) quarter turns")
                // Still the same turn: equal to the clockwise count modulo a full turn.
                XCTAssertEqual((((-Int(quarters.rounded()) % 4) + 4) % 4), move.amount,
                               "\(move.notation) no longer lands where it should")
            }
        }
    }

    /// A prime turns the opposite way from the plain move, not merely to a different
    /// place - the two angles have to have opposite signs.
    func testPrimeSweepsOppositeToClockwise() {
        for face in Face.allCases {
            XCTAssertLessThan(Move(face, 1).signedAngle, 0, "\(face.letter) should sweep clockwise")
            XCTAssertGreaterThan(Move(face, 3).signedAngle, 0, "\(face.letter)' should sweep back")
        }
    }

    /// Stepping back through a scramble runs each move inverted, so that path has to take
    /// the short way round too.
    func testSteppingBackwardsAlsoTakesTheShortWay() {
        for move in Move.all {
            let back = move.inverse
            XCTAssertLessThanOrEqual(abs(back.signedAngle), .pi + 0.0001,
                                     "undoing \(move.notation) sweeps too far")
            XCTAssertEqual(back.signedQuarterTurns, -move.signedQuarterTurns + (move.isHalfTurn ? 4 : 0),
                           "undoing \(move.notation) is not the opposite turn")
        }
    }

    func testHalfTurnsClaimNoDirection() {
        for face in Face.allCases {
            XCTAssertNil(Move(face, 2).instruction.direction)
            XCTAssertTrue(Move(face, 2).instruction.sentence.contains("180"))
        }
    }

    /// The strong version: rotate the probe sticker the way the animation will rotate it,
    /// and check it really travels the way the sentence says.
    func testProbeStickerActuallyTravelsTheStatedWay() {
        for face in Face.allCases {
            let move = Move(face, 1)
            let instruction = move.instruction
            guard let direction = instruction.direction else { continue }

            // Probe point in centred coordinates, and where the turn sends it.
            let start = probePoint(for: face)
            let end = CubeGeometry.rotate(start, axis: face.outwardNormal, quarterTurns: -1)
            let delta = (x: end.x - start.x, y: end.y - start.y, z: end.z - start.z)

            switch direction {
            case "LEFT":  XCTAssertLessThan(delta.x, 0, "\(move.notation) should go left")
            case "RIGHT": XCTAssertGreaterThan(delta.x, 0, "\(move.notation) should go right")
            case "UP":    XCTAssertGreaterThan(delta.y, 0, "\(move.notation) should go up")
            case "DOWN":  XCTAssertLessThan(delta.y, 0, "\(move.notation) should go down")
            default:      XCTFail("unexpected direction \(direction) for \(move.notation)")
            }
        }
    }

    /// Mirrors the private probe in `Move.instruction`: the edge centre on the row or
    /// column the sentence names.
    private func probePoint(for face: Face) -> CubeGeometry.Vec {
        switch face {
        case .U: return (0, 1, 1)
        case .D: return (0, -1, 1)
        case .R: return (1, 0, 1)
        case .L: return (-1, 0, 1)
        case .F: return (0, 1, 1)
        case .B: return (0, 1, -1)
        }
    }

    func testEverySentenceNamesItsFace() {
        for move in Move.all {
            XCTAssertTrue(move.instruction.sentence.hasPrefix(move.face.spokenName),
                          move.instruction.sentence)
        }
    }

    /// Standard notation, word for word: a letter alone is clockwise, a prime is
    /// counterclockwise, looking straight at that side. For every face, not just the front.
    func testSentencesFollowTheNotation() {
        for face in Face.allCases {
            let name = face.spokenName
            let cw = Move(face, 1).instruction
            let ccw = Move(face, 3).instruction
            XCTAssertEqual(cw.sentence, "\(name) \(cw.partName) clockwise", face.letter)
            XCTAssertEqual(ccw.sentence, "\(name) \(ccw.partName) counterclockwise", "\(face.letter)'")
            XCTAssertEqual(cw.symbol, "\u{21BB}", face.letter)
            XCTAssertEqual(ccw.symbol, "\u{21BA}", "\(face.letter)'")
            XCTAssertFalse(cw.sentence.contains("counter"), face.letter)
            XCTAssertTrue(cw.detail.hasPrefix("Clockwise looking straight at the \(name.lowercased())"),
                          cw.detail)
            XCTAssertTrue(ccw.detail.hasPrefix("Counterclockwise looking straight at the \(name.lowercased())"),
                          ccw.detail)
        }
        XCTAssertEqual(Move(.R, 1).instruction.sentence, "RIGHT side clockwise")
        XCTAssertEqual(Move(.R, 3).instruction.sentence, "RIGHT side counterclockwise")
        XCTAssertEqual(Move(.U, 3).instruction.sentence, "TOP layer counterclockwise")
        XCTAssertEqual(Move(.F, 3).instruction.sentence, "FRONT face counterclockwise")
        XCTAssertEqual(Move(.U, 2).instruction.sentence, "TOP layer twice (180\u{00B0})")
    }

    /// Clockwise is defined looking at the face, and the sentence says clockwise - so the
    /// thing that actually turns has to turn clockwise seen from outside that face. Rotates
    /// a sticker off-centre on the face the way the animation does and checks the sense of
    /// the turn with a cross product against the outward normal.
    func testClockwiseMeansClockwiseLookingAtTheFace() {
        for move in Move.all where !move.isHalfTurn {
            let n = move.face.outwardNormal
            let r = move.probeOffset
            let v = move.probeVelocity
            // (r x v) . n is negative for clockwise seen from outside, positive for counter.
            let cross = (r.y * v.z - r.z * v.y, r.z * v.x - r.x * v.z, r.x * v.y - r.y * v.x)
            let sense = cross.0 * Double(n.x) + cross.1 * Double(n.y) + cross.2 * Double(n.z)
            if move.instruction.rotation == "clockwise" {
                XCTAssertLessThan(sense, 0, "\(move.notation) says clockwise but turns counterclockwise")
            } else {
                XCTAssertGreaterThan(sense, 0, "\(move.notation) says counterclockwise but turns clockwise")
            }
        }
    }

    /// The detail line has to agree with the headline's direction, never contradict it.
    func testDetailAgreesWithDirection() {
        for move in Move.all {
            let instruction = move.instruction
            guard let direction = instruction.direction else { continue }
            let detail = instruction.detail.lowercased()
            switch move.face {
            case .R, .L:
                XCTAssertTrue(detail.contains(direction == "UP" ? "rolls up" : "rolls down"), detail)
            default:
                XCTAssertTrue(detail.contains(direction.lowercased()), "\(move.notation): \(detail)")
            }
        }
    }
}

/// Ties the drawn arrow to the written sentence.
///
/// The two are generated separately - one is 3D geometry in the face's own plane, the
/// other is English - so this is where they get checked against each other. If the arrow
/// ever points somewhere the sentence does not, this fails.
@MainActor
final class ArrowDirectionTests: XCTestCase {

    func testArrowTravelsTheWayTheSentenceSays() {
        for face in Face.allCases {
            for amount in [1, 3] {
                let move = Move(face, amount)
                guard let stated = move.instruction.direction else { continue }

                // Direction the arrow sweeps, in the face's own drawing plane.
                let angle = CubeSceneController.probeAngle(for: move) * .pi / 180
                let sign: Float = amount == 3 ? 1 : -1
                let tangent = SIMD3<Float>(sign * -sin(Float(angle)), sign * cos(Float(angle)), 0)

                // Back out to world space through the same rotation that orients the arrow.
                let world = CubeSceneController.arrowOrientation(for: face).act(tangent)
                let drawn = Move.directionName((Double(world.x), Double(world.y), Double(world.z)))

                XCTAssertEqual(drawn, stated,
                               "\(move.notation): arrow points \(drawn), sentence says \(stated)")
            }
        }
    }

    /// The bug this pins: the head used to be a 3D cone, about as long as it was wide, that
    /// on screen looked like it pointed back along the band. A U' arrow read as clockwise.
    /// Checks the head that is actually drawn: its tip has to lie ahead of its base in the
    /// stated direction, and it has to be long enough that the point is the obvious end.
    func testArrowheadPointsTheWayTheSentenceSays() {
        for face in Face.allCases {
            for amount in [1, 3] {
                let move = Move(face, amount)
                guard let stated = move.instruction.direction else { continue }
                let sign = CubeSceneController.arrowSign(for: move)
                let corners = CubeSceneController.arrowHeadCorners(
                    baseAngle: CubeSceneController.probeAngle(for: move), sign: sign,
                    radius: 1, length: CubeSceneController.Head.length * 0.1,
                    halfWidth: CubeSceneController.Head.halfWidth * 0.1)
                let tip = corners[0]
                let baseMid = CGPoint(x: (corners[1].x + corners[2].x) / 2,
                                      y: (corners[1].y + corners[2].y) / 2)
                let pointing = SIMD3<Float>(Float(tip.x - baseMid.x), Float(tip.y - baseMid.y), 0)
                let world = CubeSceneController.arrowOrientation(for: face).act(pointing)
                let drawn = Move.directionName((Double(world.x), Double(world.y), Double(world.z)))
                XCTAssertEqual(drawn, stated,
                               "\(move.notation): arrowhead points \(drawn), sentence says \(stated)")
            }
        }
        XCTAssertGreaterThan(CubeSceneController.Head.length,
                             2 * CubeSceneController.Head.halfWidth,
                             "arrowhead must be longer than it is wide, or its point is ambiguous")
    }

    /// U' in particular, spelled out: looking down on the top face, the head on the front
    /// row must point to the right - counter-clockwise, the way a prime goes.
    func testUPrimeArrowheadIsCounterClockwiseFromAbove() {
        for (amount, expectRight) in [(3, true), (1, false)] {
            let move = Move(.U, amount)
            let corners = CubeSceneController.arrowHeadCorners(
                baseAngle: CubeSceneController.probeAngle(for: move),
                sign: CubeSceneController.arrowSign(for: move),
                radius: 1, length: 0.2, halfWidth: 0.09)
            let baseMid = SIMD3<Float>(Float(corners[1].x + corners[2].x) / 2,
                                       Float(corners[1].y + corners[2].y) / 2, 0)
            let tip = SIMD3<Float>(Float(corners[0].x), Float(corners[0].y), 0)
            let world = CubeSceneController.arrowOrientation(for: .U).act(tip - baseMid)
            XCTAssertEqual(world.x > 0, expectRight, "\(move.notation) head x = \(world.x)")
        }
    }

    /// And the arc really does sit over the row the sentence names, not somewhere else on
    /// the face - that was the point of centring it on the probe.
    func testArrowSitsOverTheRowTheSentenceNames() {
        for move in Move.all {
            let angle = CubeSceneController.probeAngle(for: move) * .pi / 180
            let onFace = SIMD3<Float>(cos(Float(angle)), sin(Float(angle)), 0)
            let world = CubeSceneController.arrowOrientation(for: move.face).act(onFace)
            let offset = move.probeOffset
            let length = (offset.x * offset.x + offset.y * offset.y + offset.z * offset.z).squareRoot()
            let dot = Double(world.x) * offset.x / length
                + Double(world.y) * offset.y / length
                + Double(world.z) * offset.z / length
            XCTAssertGreaterThan(dot, 0.99, "\(move.notation) arc is not centred on its probe")
        }
    }

    /// B\u{2032} is counterclockwise looking at the back, which from the front looks
    /// clockwise - the app has to say so, or it reads as a bug. Pinned with pure geometry:
    /// B\u{2032} carries the top layer's back row onto the right side.
    func testBackPrimeIsCounterclockwiseAndSaysItLooksClockwiseFromTheFront() {
        let bPrime = Move.parse("B'")[0]
        let after = Facelets.from(cube: CubieCube.solved.applying([bPrime]))
        for row in 0..<3 {
            XCTAssertEqual(after.color(face: .R, row: row, col: 2), .U, "B' should send U's back row to R")
        }
        let instruction = bPrime.instruction
        XCTAssertEqual(instruction.sentence, "BACK layer counterclockwise")
        let note = try! XCTUnwrap(instruction.reversalNote)
        XCTAssertTrue(note.contains("From the front it looks clockwise"), note)

        XCTAssertTrue(Move.parse("B")[0].instruction.reversalNote!.contains("looks counterclockwise"))
        for move in Move.all {
            let hidden = [Face.B, .L, .D].contains(move.face)
            XCTAssertEqual(move.instruction.reversalNote != nil, hidden && !move.isHalfTurn, move.notation)
        }
    }

    /// The face tile's loop must go round the way it claims: counterclockwise for a prime,
    /// clockwise for a plain turn, as drawn on screen (y down).
    func testFaceTileArrowGoesTheRightWayRound() {
        func screenTurn(_ quarterTurns: Int) -> Double {
            let p = TurnArrowIcon.arcPoints(quarterTurns: quarterTurns,
                                            centre: CGPoint(x: 50, y: 50), radius: 40)
            // Sum of cross products of successive steps around the centre, with y flipped
            // back to up: positive is counterclockwise as you look at the screen.
            var total = 0.0
            for (a, b) in zip(p, p.dropFirst()) {
                let ax = Double(a.x) - 50, ay = 50 - Double(a.y)
                let bx = Double(b.x) - 50, by = 50 - Double(b.y)
                total += ax * by - ay * bx
            }
            return total
        }
        XCTAssertGreaterThan(screenTurn(-1), 0, "prime arrow should run counterclockwise")
        XCTAssertLessThan(screenTurn(1), 0, "plain arrow should run clockwise")
    }
}
