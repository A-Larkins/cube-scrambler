import XCTest
import SwiftUI
@testable import CubeScrambler

/// The instruction panel has a fixed height so the cube above it never jumps between
/// steps. That only works if every instruction actually fits in it.
@MainActor
final class InstructionPanelTests: XCTestCase {

    /// The panel's width in the smallest window the app allows: 940 wide, less the
    /// 268-point sidebar, its divider and the panel's own side margins.
    private let narrowest: CGFloat = 940 - 268 - 1 - 36

    private func naturalHeight(_ move: Move?, step: Int) -> CGFloat {
        // Same content without the fixed frame: lay it out at the narrowest width and ask
        // how tall it wants to be.
        let view = MoveInstructionView(move: move, step: step, total: 20,
                                       isComplete: false, hold: .standard, fixedHeight: false)
            .frame(width: narrowest)
        let host = NSHostingView(rootView: view)
        host.frame = NSRect(x: 0, y: 0, width: narrowest, height: 1000)
        host.layoutSubtreeIfNeeded()
        return host.fittingSize.height
    }

    func testEveryMoveFitsTheFixedHeight() {
        for move in Move.all {
            for step in [1, 7] {
                let height = naturalHeight(move, step: step)
                XCTAssertLessThanOrEqual(height, MoveInstructionView.height,
                                         "\(move.notation) at step \(step) needs \(height)pt")
            }
        }
        XCTAssertLessThanOrEqual(naturalHeight(nil, step: 1), MoveInstructionView.height)
    }
}
