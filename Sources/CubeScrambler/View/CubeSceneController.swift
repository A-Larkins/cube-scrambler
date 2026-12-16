import Foundation
// SceneKit predates strict concurrency and marks nothing Sendable, so hopping an SCNNode
// back to the main actor after an action finishes trips the checker. Everything here runs
// on the main actor already; @preconcurrency says so rather than restructuring around it.
@preconcurrency import SceneKit
import AppKit

/// Builds and drives the 3D cube.
///
/// Cubies never actually change position. A turn is animated by hanging the moving layer
/// off a temporary pivot node and rotating that; when the animation ends the cubies go
/// back where they were and every sticker is simply recoloured from the new cube state.
/// The result is pixel-identical to permanently moving them, and it means the scene can
/// never drift out of step with the model - there is no accumulated transform to get wrong.
@MainActor
final class CubeSceneController {

    let scene = SCNScene()

    private let cubeRoot = SCNNode()
    private let yawNode = SCNNode()
    private let pitchNode = SCNNode()
    private let cameraNode = SCNNode()
    private var arrowNode: SCNNode?
    /// The turn the arrow on show belongs to, so showing it again leaves it alone rather
    /// than tearing it down and fading the same arrow back in.
    private var arrowMove: Move?

    /// Every drawn cubie, with the lattice position it occupies.
    private var cubies: [(node: SCNNode, cx: Int, cy: Int, cz: Int)] = []
    private var size = 3
    /// Which colour each face is painted. Set before `update(facelets:)`.
    var hold: Hold = .standard
    /// Playback speed: 1 is the pace in `Defaults`, 0.5 half as fast. Scales the turn and
    /// the pause before it, not the camera.
    var speed: Double = 1

    private let spacing: CGFloat = 1.03
    private var azimuth: Double = Defaults.azimuth      // continuous, so swings take the short way
    private var pitch: Double = Defaults.elevation

    enum Defaults {
        /// The one place the camera stands: in front of the cube and a little up and to
        /// the right, so the front, top and right faces all show. The front face is always
        /// the one facing you, exactly like the cube in your hands.
        static let azimuth: Double = 30
        static let elevation: Double = 25
        /// How long a quarter turn takes. A half turn covers twice the angle, so it gets
        /// longer than this - but not twice as long, which reads as a stall. Slow enough
        /// to copy with a cube in your hands while it plays.
        static let turnDuration: TimeInterval = 0.85
        static let halfTurnDuration: TimeInterval = 1.2
        static let swingDuration: TimeInterval = 0.4
        /// How long the arrow sits still before the turn starts.
        static let arrowHold: TimeInterval = 0.45
        /// How dark the still layers go while a turn is only being shown, not made.
        /// Lighter than during the turn, so the rest of the cube stays readable.
        static let previewDim: CGFloat = 0.55
        static let turnDim: CGFloat = 0.30
        /// How long the dimming and the arrow take to come and go. Everything that
        /// appears or changes brightness eases in over this rather than snapping.
        static let fade: TimeInterval = 0.25
    }

    init() {
        scene.background.contents = NSColor.clear
        scene.rootNode.addChildNode(cubeRoot)

        let camera = SCNCamera()
        camera.usesOrthographicProjection = true
        camera.orthographicScale = 2.9
        camera.zNear = 0.1
        camera.zFar = 100
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0, 12)

        // Two nested nodes rather than euler angles on one, so yaw and pitch stay
        // independent and a swing is just two numbers.
        pitchNode.addChildNode(cameraNode)
        yawNode.addChildNode(pitchNode)
        scene.rootNode.addChildNode(yawNode)
        applyCamera(animated: false)

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 620
        key.eulerAngles = SCNVector3(-Float.pi / 5, Float.pi / 5, 0)
        cameraNode.addChildNode(key)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 620
        scene.rootNode.addChildNode(fill)
    }

    // MARK: - Building

    func build(size n: Int) {
        guard n != size || cubies.isEmpty else { return }
        size = n
        cubies.forEach { $0.node.removeFromParentNode() }
        cubies.removeAll()

        let offset = Double(n - 1) / 2
        for cx in 0..<n {
            for cy in 0..<n {
                for cz in 0..<n {
                    guard Facelets.isVisible(cx: cx, cy: cy, cz: cz, size: n) else { continue }
                    let box = SCNBox(width: spacing * 0.96, height: spacing * 0.96,
                                     length: spacing * 0.96, chamferRadius: spacing * 0.11)
                    // One material per side so each sticker can be coloured on its own.
                    box.materials = (0..<6).map { _ in CubeSceneController.plastic() }
                    let node = SCNNode(geometry: box)
                    node.position = SCNVector3((Double(cx) - offset) * Double(spacing),
                                               (Double(cy) - offset) * Double(spacing),
                                               (Double(cz) - offset) * Double(spacing))
                    cubeRoot.addChildNode(node)
                    cubies.append((node, cx, cy, cz))
                }
            }
        }
    }

    /// SCNBox material order is front, right, back, left, top, bottom.
    private static let boxFaceOrder: [Face] = [.F, .R, .B, .L, .U, .D]

    func update(facelets: Facelets) {
        guard facelets.size == size else { return }
        for cubie in cubies {
            guard let materials = cubie.node.geometry?.materials else { continue }
            for (slot, face) in CubeSceneController.boxFaceOrder.enumerated() {
                let showsSticker = Facelets.carries(face, cx: cubie.cx, cy: cubie.cy,
                                                    cz: cubie.cz, size: size)
                let color: NSColor
                if showsSticker {
                    let index = Facelets.index(face: face, cx: cubie.cx, cy: cubie.cy,
                                               cz: cubie.cz, size: size)
                    color = Palette.stickerColor(facelets[index], hold: hold)
                } else {
                    color = Palette.bodyColor
                }
                materials[slot].diffuse.contents = color
            }
        }
    }

    private static func plastic() -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.roughness.contents = 0.42
        material.metalness.contents = 0.0
        return material
    }

    // MARK: - Camera

    /// Which way the camera looks from, as a unit vector from the cube towards it.
    static func viewDirection(azimuth: Double, elevation: Double) -> SIMD3<Double> {
        let az = azimuth * .pi / 180, el = elevation * .pi / 180
        return SIMD3(cos(el) * sin(az), sin(el), cos(el) * cos(az))
    }

    /// How squarely a face points at the camera: 1 dead on, 0 edge on, negative hidden.
    static func facing(_ face: Face, azimuth: Double, elevation: Double) -> Double {
        let n = face.outwardNormal
        let v = viewDirection(azimuth: azimuth, elevation: elevation)
        return Double(n.x) * v.x + Double(n.y) * v.y + Double(n.z) * v.z
    }

    /// A face this far round towards the camera is open enough to draw an arrow on.
    static let readableFacing = 0.25

    /// Puts the camera back in front of the cube, the way you are holding it, if a drag
    /// has moved it. Returns whether it had to move.
    ///
    /// The camera never goes anywhere else on its own. It used to swing round to whichever
    /// face was turning - behind the cube for the back, underneath for the bottom - which
    /// put green where blue should be. B2 then looked exactly like turning the front, and
    /// nobody holding a cube blue-forward could follow it.
    @discardableResult
    func resetCamera(animated: Bool = true) -> Bool {
        var delta = Defaults.azimuth - azimuth.truncatingRemainder(dividingBy: 360)
        while delta > 180 { delta -= 360 }
        while delta < -180 { delta += 360 }
        let moved = abs(delta) > 0.01 || abs(pitch - Defaults.elevation) > 0.01
        guard moved else { return false }
        azimuth += delta
        pitch = Defaults.elevation
        applyCamera(animated: animated)
        return true
    }

    /// Free look, from a drag in the view.
    func nudgeCamera(azimuthDelta: Double, elevationDelta: Double) {
        azimuth += azimuthDelta
        pitch = max(-88, min(88, pitch + elevationDelta))
        applyCamera(animated: false)
    }

    private func applyCamera(animated: Bool) {
        let apply = {
            self.yawNode.eulerAngles = SCNVector3(0, Float(self.azimuth * .pi / 180), 0)
            self.pitchNode.eulerAngles = SCNVector3(Float(-self.pitch * .pi / 180), 0, 0)
        }
        guard animated else { apply(); return }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = Defaults.swingDuration
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        apply()
        SCNTransaction.commit()
    }

    // MARK: - Turning

    /// Runs one whole move: show the arrow, hold for a beat so you can read it, then turn.
    /// The pause matters - an arrow that appears and moves in the same instant tells you
    /// nothing.
    ///
    /// `forward` false runs the same turn backwards, for stepping back through a scramble.
    func perform(move: Move,
                 forward: Bool,
                 resulting facelets: Facelets,
                 completion: @escaping () -> Void) {
        let effective = forward ? move : move.inverse
        let swung = resetCamera()
        highlight(layer: move.face, dim: Defaults.turnDim)
        showArrow(for: effective)

        let lead = (swung ? Defaults.swingDuration : 0) + Defaults.arrowHold / speed
        DispatchQueue.main.asyncAfter(deadline: .now() + lead) { [weak self] in
            self?.runTurn(move: move, effective: effective, resulting: facelets,
                          completion: completion)
        }
    }

    /// Shows the turn that is coming up without making it: the arrow, the layer lit, and
    /// the camera back in front if it was dragged away. Nil clears all of that. This is
    /// what a click on a move in the scramble lands on.
    func showPreview(of move: Move?) {
        resetCamera()
        highlight(layer: move?.face, dim: Defaults.previewDim)
        if let move {
            showArrow(for: move)
        } else {
            hideArrow(fading: true)
        }
    }

    private func runTurn(move: Move,
                         effective: Move,
                         resulting facelets: Facelets,
                         completion: @escaping () -> Void) {
        let pivot = SCNNode()
        cubeRoot.addChildNode(pivot)
        let moving = cubies.filter {
            Facelets.carries(move.face, cx: $0.cx, cy: $0.cy, cz: $0.cz, size: size)
        }
        // The pivot sits at the origin with no transform of its own, so re-parenting into
        // it leaves every cubie exactly where it was on screen.
        for cubie in moving { pivot.addChildNode(cubie.node) }

        let axis = effective.rotationAxis
        // signedAngle takes the short way round, so a prime turns one quarter the way the
        // arrow points rather than three quarters the other way to the same place.
        let duration = (effective.isHalfTurn ? Defaults.halfTurnDuration : Defaults.turnDuration) / speed
        let rotation = SCNAction.rotate(by: CGFloat(effective.signedAngle),
                                        around: SCNVector3(axis.x, axis.y, axis.z),
                                        duration: duration)
        rotation.timingMode = .easeInEaseOut

        // The arrow has done its job once the layer starts moving. Leaving it up means
        // the turning cubies sweep straight through it and it then vanishes in one frame,
        // so it fades out over the opening of the turn instead.
        arrowNode?.runAction(.fadeOut(duration: min(Defaults.fade, duration / 3)))

        pivot.runAction(rotation) { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                for cubie in moving {
                    cubie.node.removeFromParentNode()
                    cubie.node.transform = SCNMatrix4Identity
                    cubie.node.position = self.homePosition(cx: cubie.cx, cy: cubie.cy, cz: cubie.cz)
                    self.cubeRoot.addChildNode(cubie.node)
                }
                pivot.removeFromParentNode()
                self.update(facelets: facelets)
                self.hideArrow()
                // The dimming is left as it is: finishing the turn moves the session on,
                // and the preview of the next turn fades straight from here to its own
                // layer. Undimming first would flash the whole cube bright in between.
                completion()
            }
        }
    }

    private func homePosition(cx: Int, cy: Int, cz: Int) -> SCNVector3 {
        let offset = Double(size - 1) / 2
        return SCNVector3((Double(cx) - offset) * Double(spacing),
                          (Double(cy) - offset) * Double(spacing),
                          (Double(cz) - offset) * Double(spacing))
    }

    /// Dims everything that is not turning, so you cannot grab the wrong layer. Nil
    /// lights the whole cube. The change fades rather than snapping, which is most of
    /// what made stepping through a scramble feel jumpy.
    ///
    /// Undimming multiplies by white rather than clearing `contents`: the property is
    /// typed `Any?`, so assigning an `NSColor?` that happens to be nil stores the wrapped
    /// optional instead of removing the shade, and the cube stays dark for good.
    private func highlight(layer face: Face?, dim: CGFloat) {
        let dimmed = NSColor(white: dim, alpha: 1)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = Defaults.fade
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        for cubie in cubies {
            let lit = face.map {
                Facelets.carries($0, cx: cubie.cx, cy: cubie.cy, cz: cubie.cz, size: size)
            } ?? true
            let shade = lit ? NSColor.white : dimmed
            cubie.node.geometry?.materials.forEach { $0.multiply.contents = shade }
        }
        SCNTransaction.commit()
    }

    // MARK: - The direction arrow

    /// Where the arrow for a turn goes, seen from the front.
    enum ArrowPlacement: Equatable {
        /// A curved arrow on the turning face itself - it faces the camera.
        case onFace
        /// The turning face is round the back or underneath, so instead a straight arrow
        /// runs along the edge of the layer on each of these faces you *can* see, showing
        /// which way those stickers go.
        case alongEdges([Face])
    }

    /// Faces that touch `face` along an edge, i.e. the ones the layer's side stickers sit on.
    static func neighbours(of face: Face) -> [Face] {
        let n = face.outwardNormal
        return Face.allCases.filter {
            let m = $0.outwardNormal
            return n.x * m.x + n.y * m.y + n.z * m.z == 0
        }
    }

    static func arrowPlacement(for move: Move,
                               azimuth: Double = Defaults.azimuth,
                               elevation: Double = Defaults.elevation) -> ArrowPlacement {
        if facing(move.face, azimuth: azimuth, elevation: elevation) >= readableFacing {
            return .onFace
        }
        let visible = neighbours(of: move.face)
            .filter { facing($0, azimuth: azimuth, elevation: elevation) >= readableFacing }
            .sorted { facing($0, azimuth: azimuth, elevation: elevation)
                > facing($1, azimuth: azimuth, elevation: elevation) }
        return .alongEdges(visible)
    }

    /// Which way the turning layer's stickers on `neighbour` travel, as a unit vector in
    /// scene space. The angular velocity of the turn crossed with that face's normal -
    /// the same rotation the animation uses, so the arrow and the motion agree.
    static func edgeDirection(for move: Move, on neighbour: Face) -> SIMD3<Double> {
        let n = move.face.outwardNormal
        let a = neighbour.outwardNormal
        let sign = move.signedAngle < 0 ? -1 : 1
        let w = (x: n.x * sign, y: n.y * sign, z: n.z * sign)
        return SIMD3(Double(w.y * a.z - w.z * a.y),
                     Double(w.z * a.x - w.x * a.z),
                     Double(w.x * a.y - w.y * a.x))
    }

    /// The arrow for a turn, pointing the way it goes. This is the cue that "L\u{2032}"
    /// alone cannot give you. Always drawn for the front-on view, because that is the
    /// only view there is.
    func showArrow(for move: Move) {
        if let shown = arrowNode, arrowMove == move {
            // Already up (the preview put it there): keep it, and if it had started to
            // fade, bring it back.
            if shown.opacity < 1 {
                shown.removeAllActions()
                shown.runAction(.fadeIn(duration: Defaults.fade))
            }
            return
        }
        hideArrow(fading: true)
        let container = SCNNode()
        switch CubeSceneController.arrowPlacement(for: move) {
        case .onFace:
            container.addChildNode(faceArrow(for: move))
        case .alongEdges(let faces):
            for face in faces { container.addChildNode(edgeArrow(for: move, on: face)) }
        }
        container.opacity = 0
        cubeRoot.addChildNode(container)
        container.runAction(.fadeIn(duration: Defaults.fade))
        arrowNode = container
        arrowMove = move
    }

    /// A curved arrow lying on the face that is about to turn.
    private func faceArrow(for move: Move) -> SCNNode {
        let half = Double(size) * Double(spacing) / 2
        let radius = half * 0.56
        let thickness = half * 0.18

        let container = SCNNode()
        // Local +Z is the face's outward normal, so a clockwise sweep drawn in this plane
        // is exactly the way the cube is about to turn.
        container.simdOrientation = CubeSceneController.arrowOrientation(for: move.face)
        let normal = move.face.outwardNormal
        let standoff = half + 0.18
        container.position = SCNVector3(Double(normal.x) * standoff,
                                        Double(normal.y) * standoff,
                                        Double(normal.z) * standoff)

        // A dark halo underneath, so the arrow reads on white and yellow stickers as
        // clearly as it does on the dark ones.
        container.addChildNode(arrow(move: move, radius: radius, thickness: thickness,
                                     inflate: thickness * Head.halo,
                                     color: NSColor(calibratedWhite: 0.05, alpha: 1),
                                     depth: -0.02))
        container.addChildNode(arrow(move: move, radius: radius, thickness: thickness,
                                     inflate: 0, color: Palette.accentColor, depth: 0))
        return container
    }

    /// A straight arrow lying along the turning layer's row on a neighbouring face - for
    /// a back, left or bottom turn, whose own face is out of sight from the front. For B,
    /// that is the back row of the top face sliding left and the back column of the right
    /// face rising: exactly what you see happen with the cube in your hands.
    private func edgeArrow(for move: Move, on neighbour: Face) -> SCNNode {
        let half = Double(size) * Double(spacing) / 2
        let thickness = half * 0.18
        let length = half * 1.5

        let a = neighbour.outwardNormal
        let normal = SIMD3<Float>(Float(a.x), Float(a.y), Float(a.z))
        let d = CubeSceneController.edgeDirection(for: move, on: neighbour)
        let along = SIMD3<Float>(Float(d.x), Float(d.y), Float(d.z))
        let container = SCNNode()
        // Local +X runs the way the stickers go, local +Z is out of the neighbour face.
        container.simdOrientation = simd_quatf(simd_float3x3(columns: (along, simd_cross(normal, along), normal)))
        let n = move.face.outwardNormal
        let layer = Double(size - 1) / 2 * Double(spacing)
        let standoff = half + 0.12
        container.position = SCNVector3(Double(a.x) * standoff + Double(n.x) * layer,
                                        Double(a.y) * standoff + Double(n.y) * layer,
                                        Double(a.z) * standoff + Double(n.z) * layer)

        container.addChildNode(straightArrow(length: length, thickness: thickness,
                                             doubleHeaded: move.isHalfTurn,
                                             inflate: thickness * Head.halo,
                                             color: NSColor(calibratedWhite: 0.05, alpha: 1),
                                             depth: -0.02))
        container.addChildNode(straightArrow(length: length, thickness: thickness,
                                             doubleHeaded: move.isHalfTurn,
                                             inflate: 0, color: Palette.accentColor, depth: 0))
        return container
    }

    /// A flat straight arrow along local +X, centred on the origin, tip at +length/2.
    private func straightArrow(length: Double, thickness: Double, doubleHeaded: Bool,
                               inflate: Double, color: NSColor, depth: Double) -> SCNNode {
        let headLength = thickness * Head.length + inflate * 2.6
        let headHalf = thickness * Head.halfWidth + inflate * 1.3
        let tipX = length / 2 + inflate
        let tailX = -length / 2 - inflate
        let bandEnd = length / 2 - thickness * Head.length
        let bandStart = doubleHeaded ? -bandEnd : tailX
        let halfWidth = thickness / 2 + inflate

        func shape(_ path: NSBezierPath) -> SCNNode {
            let shape = SCNShape(path: path, extrusionDepth: 0.05)
            shape.materials = [CubeSceneController.arrowMaterial(color)]
            let node = SCNNode(geometry: shape)
            node.position = SCNVector3(0, 0, depth)
            return node
        }
        func head(tip: Double, direction: Double) -> SCNNode {
            let base = tip - direction * headLength
            let path = NSBezierPath()
            path.move(to: CGPoint(x: tip, y: 0))
            path.line(to: CGPoint(x: base, y: headHalf))
            path.line(to: CGPoint(x: base, y: -headHalf))
            path.close()
            return shape(path)
        }

        let node = SCNNode()
        node.addChildNode(shape(NSBezierPath(rect: CGRect(x: bandStart, y: -halfWidth,
                                                          width: bandEnd - bandStart,
                                                          height: 2 * halfWidth))))
        node.addChildNode(head(tip: tipX, direction: 1))
        if doubleHeaded { node.addChildNode(head(tip: -tipX, direction: -1)) }
        return node
    }

    /// Takes the arrow away - at once, or fading out when another one is replacing it.
    func hideArrow(fading: Bool = false) {
        defer { arrowNode = nil; arrowMove = nil }
        guard let node = arrowNode else { return }
        guard fading else { node.removeFromParentNode(); return }
        node.removeAllActions()
        node.runAction(.sequence([.fadeOut(duration: Defaults.fade), .removeFromParentNode()]))
    }

    /// Arrowhead proportions, as multiples of the band's thickness. Longer than it is wide,
    /// so the point is unmistakable: the old 3D cones were about as long as they were wide
    /// and read as pointing whichever way you happened to look at them.
    enum Head {
        static let length = 2.1
        static let halfWidth = 0.95
        /// Width of the dark outline round every arrow. Thick enough that the yellow arrow
        /// still stands out against the yellow top face.
        static let halo = 0.34
    }

    /// One curved arrow: a band swept along an arc, with a head on the leading end (both
    /// ends for a half turn, which can be made either way round).
    private func arrow(move: Move, radius: Double, thickness: Double,
                       inflate: Double, color: NSColor, depth: Double) -> SCNNode {
        let sweep = move.isHalfTurn ? 152.0 : 120.0
        // Centre the arc on the row or column the written instruction names, so the head
        // lands exactly where the sentence says the stickers are going. Without this the
        // arc sits at whatever local angle zero happens to be, which is a different - and
        // often hidden - part of every face.
        let centre = CubeSceneController.probeAngle(for: move)
        let sign = CubeSceneController.arrowSign(for: move)
        // Grow the halo along the arc as well as across it, or the ends would show through.
        let extra = inflate / radius * 180 / .pi
        let width = thickness + 2 * inflate
        let length = thickness * Head.length
        let headDegrees = length / radius * 180 / .pi

        // Each head's base sits where the band stops, so band and head are one shape with
        // no gap between them for the eye to misread.
        let tailBase = centre - sign * sweep / 2 + (move.isHalfTurn ? sign * headDegrees : 0)
        let tipBase = centre + sign * sweep / 2 - sign * headDegrees
        let bandStart = move.isHalfTurn ? tailBase : tailBase - sign * extra

        let node = SCNNode()
        node.addChildNode(band(from: bandStart, to: tipBase, radius: radius,
                               width: width, color: color, depth: depth))
        node.addChildNode(head(baseAngle: tipBase, sign: sign, radius: radius,
                               thickness: thickness, inflate: inflate, color: color, depth: depth))
        if move.isHalfTurn {
            node.addChildNode(head(baseAngle: tailBase, sign: -sign, radius: radius,
                                   thickness: thickness, inflate: inflate, color: color, depth: depth))
        }
        return node
    }

    /// +1 when the arrow runs counter-clockwise in the face's drawing plane (a prime), -1
    /// when it runs clockwise. That plane's +Z is the face's outward normal, so this is
    /// counter-clockwise exactly as you see it looking at the face.
    static func arrowSign(for move: Move) -> Double {
        move.amount == 3 ? 1 : -1
    }

    /// The three corners of a flat arrowhead in the face's drawing plane: tip first, then
    /// the two base corners. The base straddles the arc at `baseAngle` (degrees) and the
    /// tip runs off along the arc's tangent in the direction of travel - `sign` +1 for
    /// counter-clockwise, -1 for clockwise.
    static func arrowHeadCorners(baseAngle: Double, sign: Double, radius: Double,
                                 length: Double, halfWidth: Double,
                                 backset: Double = 0) -> [CGPoint] {
        let a = baseAngle * .pi / 180
        let radial = (x: cos(a), y: sin(a))
        let tangent = (x: -sin(a) * sign, y: cos(a) * sign)
        let base = (x: radius * radial.x - backset * tangent.x,
                    y: radius * radial.y - backset * tangent.y)
        return [
            CGPoint(x: base.x + length * tangent.x, y: base.y + length * tangent.y),
            CGPoint(x: base.x + halfWidth * radial.x, y: base.y + halfWidth * radial.y),
            CGPoint(x: base.x - halfWidth * radial.x, y: base.y - halfWidth * radial.y)
        ]
    }

    /// The arc itself, as an explicit polygon. Built point by point rather than with
    /// `NSBezierPath.appendArc`, whose flattening collapsed the band to a sliver.
    private func band(from startDegrees: Double, to endDegrees: Double,
                      radius: Double, width: Double, color: NSColor, depth: Double) -> SCNNode {
        let steps = 48
        let path = NSBezierPath()
        func point(_ degrees: Double, _ r: Double) -> CGPoint {
            let radians = degrees * .pi / 180
            return CGPoint(x: r * cos(radians), y: r * sin(radians))
        }
        for step in 0...steps {
            let degrees = startDegrees + (endDegrees - startDegrees) * Double(step) / Double(steps)
            let corner = point(degrees, radius + width / 2)
            step == 0 ? path.move(to: corner) : path.line(to: corner)
        }
        for step in 0...steps {
            let degrees = endDegrees + (startDegrees - endDegrees) * Double(step) / Double(steps)
            path.line(to: point(degrees, radius - width / 2))
        }
        path.close()

        let shape = SCNShape(path: path, extrusionDepth: 0.05)
        shape.materials = [CubeSceneController.arrowMaterial(color)]
        let node = SCNNode(geometry: shape)
        node.position = SCNVector3(0, 0, depth)
        return node
    }

    /// A flat triangular head lying in the face plane, like the band. It used to be a 3D
    /// cone, which half sank into the cube, was swallowed by its own dark halo, and from
    /// most angles looked like it pointed back the way the arrow came - so a U' arrow read
    /// as clockwise even though the turn itself was right.
    private func head(baseAngle: Double, sign: Double, radius: Double, thickness: Double,
                      inflate: Double, color: NSColor, depth: Double) -> SCNNode {
        // The halo grows a little more at the tip than at the sides, so the dark outline
        // is an even width all the way round the point.
        let corners = CubeSceneController.arrowHeadCorners(
            baseAngle: baseAngle, sign: sign, radius: radius,
            length: thickness * Head.length + inflate * 2.6,
            halfWidth: thickness * Head.halfWidth + inflate * 1.3,
            backset: inflate)
        let path = NSBezierPath()
        path.move(to: corners[0])
        path.line(to: corners[1])
        path.line(to: corners[2])
        path.close()

        let shape = SCNShape(path: path, extrusionDepth: 0.05)
        shape.materials = [CubeSceneController.arrowMaterial(color)]
        let node = SCNNode(geometry: shape)
        node.position = SCNVector3(0, 0, depth)
        return node
    }

    private static func arrowMaterial(_ color: NSColor) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = color
        material.emission.contents = color
        material.isDoubleSided = true
        // Read depth so the arrow is properly hidden behind the cube rather than
        // floating over the near face when it is on a side you cannot see.
        material.writesToDepthBuffer = true
        material.readsFromDepthBuffer = true
        return material
    }

    /// Where the instruction's probe row sits, as an angle in the face's own drawing
    /// plane. Measured by taking the probe direction back through the same rotation that
    /// orients the arrow, so the two cannot disagree.
    static func probeAngle(for move: Move) -> Double {
        let offset = move.probeOffset
        let local = arrowOrientation(for: move.face).inverse.act(
            SIMD3<Float>(Float(offset.x), Float(offset.y), Float(offset.z)))
        return Double(atan2(local.y, local.x)) * 180 / .pi
    }

    /// Rotation taking local +Z onto a face's outward normal. Everything about the arrow
    /// - where it sits, which way it sweeps - is expressed in the frame this defines.
    static func arrowOrientation(for face: Face) -> simd_quatf {
        switch face {
        case .F: return simd_quatf(angle: 0, axis: SIMD3(0, 1, 0))
        case .B: return simd_quatf(angle: .pi, axis: SIMD3(0, 1, 0))
        case .R: return simd_quatf(angle: .pi / 2, axis: SIMD3(0, 1, 0))
        case .L: return simd_quatf(angle: -.pi / 2, axis: SIMD3(0, 1, 0))
        case .U: return simd_quatf(angle: -.pi / 2, axis: SIMD3(1, 0, 0))
        case .D: return simd_quatf(angle: .pi / 2, axis: SIMD3(1, 0, 0))
        }
    }
}
