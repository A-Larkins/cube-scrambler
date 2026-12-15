import XCTest
@testable import CubeScrambler

/// The cube on screen has to be the cube in your hands: blue facing you, always.
///
/// The bug these pin: the camera used to swing round to whichever face was turning,
/// including all the way behind the cube for B. Green then faced the screen, B2 looked
/// exactly like turning the front, and a scramble followed blue-forward never matched.
@MainActor
final class ViewpointTests: XCTestCase {

    private let home = (azimuth: CubeSceneController.Defaults.azimuth,
                        elevation: CubeSceneController.Defaults.elevation)

    func testTheFrontFaceIsTheOneFacingYou() {
        let front = CubeSceneController.facing(.F, azimuth: home.azimuth, elevation: home.elevation)
        for face in Face.allCases where face != .F {
            XCTAssertGreaterThan(front,
                                 CubeSceneController.facing(face, azimuth: home.azimuth,
                                                            elevation: home.elevation),
                                 "\(face.letter) faces the camera more than the front does")
        }
        for face in [Face.B, .L, .D] {
            XCTAssertLessThan(CubeSceneController.facing(face, azimuth: home.azimuth,
                                                         elevation: home.elevation), 0,
                              "\(face.letter) should be out of sight from the front")
        }
    }

    /// Front, top and right turns get the curved arrow on their own face; back, left and
    /// bottom are hidden from the front, so they get arrows on the faces you can see.
    func testEveryTurnHasAnArrowYouCanSee() {
        for move in Move.all {
            switch CubeSceneController.arrowPlacement(for: move) {
            case .onFace:
                XCTAssertTrue([.F, .U, .R].contains(move.face), move.notation)
            case .alongEdges(let faces):
                XCTAssertTrue([.B, .L, .D].contains(move.face), move.notation)
                XCTAssertFalse(faces.isEmpty, "\(move.notation) has no visible arrow")
                for face in faces {
                    XCTAssertGreaterThanOrEqual(
                        CubeSceneController.facing(face, azimuth: home.azimuth, elevation: home.elevation),
                        CubeSceneController.readableFacing, "\(move.notation) arrow on hidden \(face.letter)")
                }
            }
        }
    }

    /// Each edge arrow must point where the turn actually carries the stickers under it:
    /// rotate the edge piece on that row with pure geometry and see where it lands.
    func testEdgeArrowsPointWhereTheStickersGo() {
        for move in Move.all {
            for neighbour in CubeSceneController.neighbours(of: move.face) {
                let n = move.face.outwardNormal, a = neighbour.outwardNormal
                let piece = (x: n.x + a.x, y: n.y + a.y, z: n.z + a.z)
                let quarter = move.signedQuarterTurns > 0 ? -1 : 1   // first quarter of the sweep
                let moved = CubeGeometry.rotate(piece, axis: n, quarterTurns: quarter)
                let travel = (x: moved.x - n.x, y: moved.y - n.y, z: moved.z - n.z)
                let d = CubeSceneController.edgeDirection(for: move, on: neighbour)
                XCTAssertEqual(d, SIMD3(Double(travel.x), Double(travel.y), Double(travel.z)),
                               "\(move.notation) arrow on \(neighbour.letter)")
            }
        }
    }

    /// Spelled out from where you stand, blue facing you.
    func testHiddenTurnsReadRightFromTheFront() {
        func dir(_ notation: String, on face: Face) -> String {
            let d = CubeSceneController.edgeDirection(for: Move.parse(notation)[0], on: face)
            return Move.directionName((d.x, d.y, d.z))
        }
        XCTAssertEqual(dir("B", on: .U), "LEFT")    // back's top row slides to your left
        XCTAssertEqual(dir("B", on: .R), "UP")
        XCTAssertEqual(dir("B'", on: .U), "RIGHT")
        XCTAssertEqual(dir("L", on: .F), "DOWN")
        XCTAssertEqual(dir("L'", on: .F), "UP")
        XCTAssertEqual(dir("D", on: .F), "RIGHT")
        XCTAssertEqual(dir("D'", on: .F), "LEFT")
        // And each agrees with the written instruction's direction.
        for move in Move.all where !move.isHalfTurn && [.B, .L, .D].contains(move.face) {
            XCTAssertEqual(dir(move.notation, on: move.face == .B ? .U : .F),
                           move.instruction.direction, move.notation)
        }
    }
}
