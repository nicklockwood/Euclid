//
//  Path+Shapes.swift
//  Euclid
//
//  Created by Nick Lockwood on 03/01/2022.
//  Copyright © 2018 Nick Lockwood. All rights reserved.
//
//  Distributed under the permissive MIT license
//  Get the latest version from here:
//
//  https://github.com/nicklockwood/Euclid
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to deal
//  in the Software without restriction, including without limitation the rights
//  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
//  copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in all
//  copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
//  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
//  SOFTWARE.
//

import Foundation

public extension Path {
    /// Creates a linear path from a start and end point.
    /// - Parameters:
    ///   - start: The starting point of the line.
    ///   - end: The ending point of the line.
    ///   - color: An optional ``Color`` to apply to the path's points.
    static func line(_ start: Vector, _ end: Vector, color: Color? = nil) -> Path {
        Path([.point(start, color: color), .point(end, color: color)])
    }

    /// Creates a circular arc.
    /// - Parameters:
    ///   - angle: The angular span of the arc, measured clockwise from vertical. Defaults to `pi` (180 degrees).
    ///   - radius: The distance from the center of the arc to each point used to approximate its shape.
    ///   - segments: The number of line segments used to approximate the circle.
    ///   - color: An optional ``Color`` to apply to the path's points.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Note: Because the arc is approximated using line segments, its radius is not uniform. The radius
    ///   specified is the *outer* radius, i.e. the radius at the end points.
    static func arc(
        angle: Angle = .pi,
        radius: Double = 0.5,
        segments: Int? = nil,
        color: Color? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Path {
        var points = [PathPoint]()
        let angle = max(-.twoPi, min(.twoPi, angle))
        let span = angle / .twoPi
        let segments = segments.map {
            switch abs(span) {
            case 0 ... 0.25:
                max(1, $0)
            case 0.25 ... 0.5:
                max(2, $0)
            default:
                max(3, $0)
            }
        } ?? Int(ceil(abs(span) * 16))
        let radius = max(abs(radius), scaleLimit / 2)
        for i in 0 ... segments {
            if i.isMultiple(of: cancellationCheckInterval), isCancelled() {
                return .empty
            }
            let a = Double(i) / Double(segments) * angle
            points.append(.curve(sin(a) * radius, cos(a) * radius, color: color))
        }
        let plane = angle > .zero ? Plane.xy.inverted() : .xy
        return Path(unchecked: points, plane: plane)
    }

    /// Creates a closed circular path.
    /// - Parameters:
    ///   - radius: The distance from the center of the circle to each point used to approximate its shape.
    ///   - segments: The number of line segments used to approximate the circle.
    ///   - color: An optional ``Color`` to apply to the path's points.
    /// - Note: Because the circle is approximated using line segments, its radius is not uniform. The radius
    ///   specified is the *outer* radius, i.e. the radius at the corners of the polygon.
    static func circle(
        radius: Double = 0.5,
        segments: Int = 16,
        color: Color? = nil
    ) -> Path {
        let d = radius * 2
        return ellipse(width: d, height: d, segments: segments, color: color)
    }

    /// Creates a closed elliptical path.
    /// - Parameters:
    ///   - width: The horizontal diameter of the ellipse.
    ///   - height: The vertical diameter of the ellipse.
    ///   - segments: The number of line segments used to approximate the ellipse.
    ///   - color: An optional ``Color`` to apply to the path's points.
    static func ellipse(
        width: Double,
        height: Double,
        segments: Int = 16,
        color: Color? = nil
    ) -> Path {
        let segments = max(3, segments)
        let step = 2 / Double(segments) * .pi
        let to = 2 * .pi + epsilon
        let w = max(abs(width / 2), scaleLimit / 2)
        let h = max(abs(height / 2), scaleLimit / 2)
        return Path(unchecked: stride(from: 0, through: to, by: step).map {
            .curve(w * -sin($0), h * cos($0), color: color)
        }, plane: .xy)
    }

    /// Creates a closed regular polygon.
    /// - Parameters:
    ///   - radius: The distance from the center of the polygon to each point.
    ///   - sides: The number of sides on the polygon.
    ///   - color: An optional ``Color`` to apply to the path's points.
    static func polygon(
        radius: Double = 0.5,
        sides: Int,
        color: Color? = nil
    ) -> Path {
        let circle = circle(radius: radius, segments: sides)
        return Path(unchecked: circle.points.map {
            .point($0.position, color: color)
        }, plane: .xy)
    }

    /// Creates a closed square path.
    /// - Parameters:
    ///   - size: The width and height of the square.
    ///   - color: An optional ``Color`` to apply to the path's points.
    static func square(size: Double = 1, color: Color? = nil) -> Path {
        rectangle(width: size, height: size, color: color)
    }

    /// Creates a closed rectangular path.
    /// - Parameters:
    ///   - width: The width of the rectangle.
    ///   - height: The height of the rectangle.
    ///   - color: An optional ``Color`` to apply to the path's points.
    static func rectangle(
        width: Double,
        height: Double,
        color: Color? = nil
    ) -> Path {
        let w = abs(width / 2), h = abs(height / 2)
        if abs(height) < scaleLimit {
            if abs(width) < scaleLimit {
                return Path([.point(.zero)])
            }
            return Path.line([-w, 0], [w, 0]).closed()
        } else if abs(width) < scaleLimit {
            return Path.line([0, -h], [0, h]).closed()
        }
        return Path(unchecked: [
            .point(-w, h, color: color), .point(-w, -h, color: color),
            .point(w, -h, color: color), .point(w, h, color: color),
            .point(-w, h, color: color),
        ], plane: .xy)
    }

    /// Creates a rounded rectangle path.
    /// - Parameters:
    ///   - width: The width of the rectangle.
    ///   - height: The height of the rectangle.
    ///   - radius: The corner radius,
    ///   - detail: The number of line segments used to approximate each corner curve.
    ///   - color: An optional ``Color`` to apply to the path's points.
    static func roundedRectangle(
        width: Double,
        height: Double,
        radius: Double,
        detail: Int = 4,
        color: Color? = nil
    ) -> Path {
        guard radius > scaleLimit / 2,
              width > scaleLimit,
              height > scaleLimit
        else {
            return .rectangle(width: width, height: height, color: color)
        }
        let w = abs(width / 2), h = abs(height / 2)
        guard detail > 0 else {
            return Path(unchecked: [
                .curve(-w, h, color: color), .curve(-w, -h, color: color),
                .curve(w, -h, color: color), .curve(w, h, color: color),
                .curve(-w, h, color: color),
            ], plane: .xy)
        }
        let r = min(radius, w, h)
        var points = [PathPoint]()
        let step = Double.pi / Double(detail * 2)
        let toX = Double.pi / 2 + (r < w ? epsilon : -epsilon)
        let toY = Double.pi / 2 + (r < h ? epsilon : -epsilon)
        var x = r - w, y = r - h
        for a in stride(from: 0, through: toX, by: step) {
            points.append(.curve(x - r * cos(a), y - r * sin(a), color: color))
        }
        x = w - r
        for a in stride(from: 0, through: toY, by: step) {
            points.append(.curve(x + r * sin(a), y - r * cos(a), color: color))
        }
        y = h - r
        for a in stride(from: 0, through: toX, by: step) {
            points.append(.curve(x + r * cos(a), y + r * sin(a), color: color))
        }
        x = r - w
        for a in stride(from: 0, through: toY, by: step) {
            points.append(.curve(x - r * sin(a), y + r * cos(a), color: color))
        }
        points.append(points[0])
        return Path(unchecked: points, plane: .xy)
    }

    /// Creates a quadratic bezier spline.
    ///
    /// The method takes an array of ``PathPoint`` and a `detail` argument.
    /// Normally, the ``PathPoint/isCurved`` property is used to calculate surface normals
    /// (for lighting purposes), but with the ``Path/curve(_:detail:)`` method it actually affects
    /// the shape of the ``Path``.
    ///
    /// A sequence of regular (non-curved) ``PathPoint``s creates sharp corners in the ``Path`` as
    /// normal, but curved points are treated as off-curve Bezier control points.
    ///
    /// The method uses second-order (quadratic) Bezier curves, where each curve has two on-curve end
    /// points and a single off-curve control point. If two curved ``PathPoint`` are used in sequence
    /// then an on-curve point is interpolated between them. It is therefore  possible to create curves
    /// entirely out of curved (off-curve) control points.
    ///
    /// This approach to curve generation is based on the popular [TrueType (TTF) font system](
    /// https://developer.apple.com/fonts/TrueType-Reference-Manual/RM01/Chap1.html
    /// ), and provides a good balance between simplicity and flexibility.
    ///
    /// For more complex curves, on macOS and iOS you can create Euclid ``Path`` from a `CGPath`
    /// by using the `CGPath.paths()` extension method. `CGPath` supports cubic bezier curves as
    /// well as quadratic, and has convenience constructors for rounded rectangles and other shapes.
    ///
    /// - Parameters:
    ///   - points: The control points for the curve.
    ///   - detail: The number of line segments used to approximate curved sections.
    static func curve(_ points: [PathPoint], detail: Int = 4) -> Path {
        let points = removingRepeatedClosedPrefixTail(from: sanitizePoints(points))
        return sampleCurve(points, hasDetail: detail > 0) { _ in detail }
    }

    /// Creates a quadratic Bézier spline with a detail level for each control point.
    /// - Parameters:
    ///   - points: The control points and endpoints of the spline.
    ///   - detailAt: The detail to use for a curved path section at the specified point index.
    static func curve(_ points: [PathPoint], detailAt: (Int) -> Int) -> Path {
        let indexedPoints = sanitizePoints(points.enumerated().map { (index: $0, point: $1) }, point: \.point)
        let points = removingRepeatedClosedPrefixTail(from: indexedPoints.map(\.point))
        let isClosed = pointsAreClosed(unchecked: points)
        let indices = isClosed ? points.indices.dropLast() : points.indices[...]
        let details = indices.map { index -> Int in
            guard points[index].isCurved else { return 0 }
            return detailAt(indexedPoints[index].index)
        }
        return sampleCurve(points, hasDetail: details.contains { $0 > 0 }) { details[$0] }
    }

    /// Alignment mode to use when extruding along a path.
    enum Alignment: String, CaseIterable, Hashable, Sendable {
        /// Use default alignment heuristic for the given path.
        case `default`
        /// Align extruded cross-sections to the tangent of the path curve.
        case tangent
        /// Align extruded cross-sections with the X, Y or Z axis
        /// (whichever is most perpendicular to the extrusion path).
        case axis
    }

    /// Normalized, cropped and flattened version of the path suitable for lathing around the Y axis.
    /// Compound paths use the path's winding rule, with even-odd behavior by default.
    /// Hole contours are oriented opposite their containing contours.
    var latheProfile: Path {
        latheProfile { false }
    }

    /// Returns a normalized lathe profile, polling `isCancelled` during compound-path filling.
    func latheProfile(isCancelled: CancellationHandler) -> Path {
        let subpaths = subpaths
        if subpaths.count > 1 || requiresFillResolution {
            let shape = closed()
            let orientedSubpaths: [Path]
            let canOrientSubpaths = windingRule == .nonZero ? shape.hasResolvedFillBoundary : (
                subpaths.count > 1 && !shape.subpathsTouchOrIntersect &&
                    !shape.subpathsHavePartiallyOverlappingInteriors &&
                    (windingRule == .default || subpaths.allSatisfy(\.isSimple))
            )
            if canOrientSubpaths {
                orientedSubpaths = shape.oddEvenOrientedSubpaths
            } else {
                let boundary = shape.fillBoundary(isCancelled: isCancelled)
                orientedSubpaths = boundary.oddEvenOrientedSubpaths
            }
            let contours = orientedSubpaths.map { $0.flattened().clippedToYAxis() }
            return Path(subpaths: contours, windingRule: windingRule)
        }

        let profile = flattened().clippedToYAxis()
        return profile.faceNormal.z < 0 ? profile.inverted() : profile
    }

    /// Creates an array of contours by extruding a planar path along its face normal.
    /// - Parameters:
    ///   - depth: The depth of the extrusion, centered on the profile.
    ///   - twist: Angular twist to apply along the extrusion.
    ///   - taper: The scale of the profile at the end of the extrusion.
    ///   - sections: The number of segments along the extrusion.
    func extrusionContours(
        depth: Double,
        twist: Angle = .zero,
        taper: Vector = .one,
        sections: Int? = nil
    ) -> [Path] {
        let depth = abs(depth)
        if depth < scaleLimit { return [self] }
        guard let extrusion = straightExtrusion(
            depth: depth,
            twist: twist,
            taper: taper,
            sections: sections,
            isCancelled: { false }
        ) else { return [] }
        return extrusion.contours.map {
            $0.rotated(by: extrusion.orientation).translated(by: extrusion.origin)
        }
    }

    /// Creates an array of contours by extruding one path along another path.
    /// Each subpath of a compound guide is sampled independently.
    /// - Parameters:
    ///   - along: The path along which to extrude the shape.
    ///   - twist: Angular twist to apply along the extrusion.
    ///   - taper: The scale of the profile at the end of the extrusion.
    ///   - align: The alignment mode to use for the extruded shape.
    ///   - miterLimit: The miter threshold beyond which a corner is beveled.
    func extrusionContours(
        along: Path,
        twist: Angle = .zero,
        taper: Vector = .one,
        align: Alignment = .default,
        miterLimit: MiterLimit = .infinity
    ) -> [Path] {
        let guides = along.subpaths
        if guides.count > 1 {
            return guides.flatMap {
                extrusionContours(along: $0, twist: twist, taper: taper, align: align, miterLimit: miterLimit)
            }
        }
        return extrusionContoursWithOffsets(
            along: along,
            twist: twist,
            taper: taper,
            align: align,
            miterLimit: miterLimit
        ) { false }.contours
    }

    /// Creates an array of circular contours by lathing this profile around a path.
    /// - Parameters:
    ///   - along: The path to use as the lathe axis.
    ///   - slices: The number of radial slices that make up each contour.
    ///   - miterLimit: The miter threshold beyond which a corner is beveled.
    func latheContours(along: Path, slices: Int = 16, miterLimit: MiterLimit = .infinity) -> [Path] {
        latheContoursWithOffsets(along: along, slices: slices, miterLimit: miterLimit).contours
    }
}

extension Path.Alignment: Codable {
    public init(from decoder: Decoder) throws {
        self = try decodeStringEnum(Self.self, from: decoder)
    }
}

extension Path {
    /// Samples a straight extrusion in XY profile coordinates. The transforms map reference
    /// vertices to the sampled sections, and the orientation and origin place them in 3D.
    func straightExtrusion(
        depth: Double,
        twist: Angle,
        taper: Vector,
        sections: Int?,
        isCancelled: CancellationHandler
    ) -> (contours: [Path], transforms: [(Vertex) -> Vertex], orientation: Rotation, origin: Vector)? {
        guard let plane, depth.isFinite, twist.isFinite,
              Vector(taper.x, taper.y).isFinite, taper.x >= 0, taper.y >= 0,
              let sectionCount = sections ?? Int(exactly: ceil(abs(twist / .twoPi) * 16))
        else { return nil }
        let sections = max(1, sectionCount)
        let orientation = rotationBetweenNormalizedVectors(.unitZ, plane.normal)
        let origin = plane.origin
        let profile = plane == .xy ? self : mapPoints {
            let p = ($0.position - origin).rotated(by: -orientation)
            return $0.withPosition([p.x, p.y])
        }
        let angularRate = -twist.radians / depth
        let xRate = (taper.x - 1) / depth, yRate = (taper.y - 1) / depth
        let transforms: [(Vertex) -> Vertex] = (0 ... sections).map { index in
            let fraction = Double(index) / Double(sections)
            let r = Rotation.roll(twist * fraction)
            let sx = 1 - fraction + taper.x * fraction
            let sy = 1 - fraction + taper.y * fraction
            let z = depth * (fraction - 0.5)
            return { source in
                let p = source.position.rotated(by: r)
                var vertex = source.withPosition([p.x * sx, p.y * sy, z])
                if source.normal.z == 0 {
                    // Apply the inverse transpose of the sweep derivative to side normals.
                    let n = source.normal.rotated(by: r)
                    let nx = n.x * sy, ny = n.y * sx
                    let dx = xRate * p.x - angularRate * sx * p.y
                    let dy = yRate * p.y + angularRate * sy * p.x
                    let nz = -nx * dx - ny * dy
                    let normal = Vector(nx, ny, nz)
                    vertex.normal = normal.isFinite ? normal : .zero
                }
                return vertex
            }
        }
        var shapes = [profile.translated(by: [0, 0, -depth / 2])]
        for transform in transforms.dropFirst() {
            guard !isCancelled() else { return nil }
            var isFinite = true
            let section = profile.mapPoints {
                let position = transform(Vertex($0.position)).position
                guard position.isFinite else {
                    isFinite = false
                    return $0
                }
                return $0.withPosition(position)
            }
            guard isFinite else { return nil }
            shapes.append(section)
        }
        return (shapes, transforms, orientation, origin)
    }

    /// Samples contours and their normalized distances along a guide, including bevels.
    /// For tapered sweeps, the transforms map vertices of the input profile into each contour.
    /// A tapered closed guide includes both profiles at the seam and repeats the first to join them.
    func extrusionContoursWithOffsets(
        along: Path,
        twist: Angle,
        taper: Vector,
        align: Alignment,
        miterLimit: MiterLimit,
        isCancelled: CancellationHandler
    ) -> (contours: [Path], offsets: [Double], transforms: [(Vertex) -> Vertex]) {
        let isTapered = taper.x != 1 || taper.y != 1
        guard !isTapered || (
            isPlanar && Vector(taper.x, taper.y).isFinite && taper.x >= 0 && taper.y >= 0
        ) else { return ([], [], []) }
        let isCyclic = along.isClosed && !isTapered
        let points = along.points
        var contourOffsets = [Double]()
        var distances = [0.0]
        for (a, b) in zip(points, points.dropFirst()) {
            distances.append(distances.last! + a.position.distance(from: b.position))
        }
        switch points.count {
        case 0:
            return ([], [], [])
        case 1:
            return ([translated(by: points[0].position)], [0], [])
        default:
            break
        }

        // Get initial shape orientation
        var shape = self
        var shapeNormal: Vector
        var guideRotation = Rotation.identity
        var profileRotation = Rotation.identity
        let taperAxes = isTapered ? rotationBetweenNormalizedVectors(.unitZ, faceNormal) : .identity
        let pathPlane = along.flatteningPlane
        switch (shape.flatteningPlane, pathPlane) {
        case (.xy, .xy):
            guideRotation = .pitch(.halfPi)
            shapeNormal = .unitY
        case (.yz, .yz):
            guideRotation = .roll(.halfPi)
            shapeNormal = -.unitY
        case (.xz, .xz):
            guideRotation = .roll(.halfPi)
            shapeNormal = .unitX
        case (.xy, _):
            shapeNormal = .unitZ
        case (.yz, _):
            shapeNormal = .unitX
        case (.xz, _):
            shapeNormal = .unitY
        }
        shape.rotate(by: guideRotation)
        profileRotation = guideRotation

        // Get alignment mode
        let axisAligned: Bool
        switch align {
        case .axis:
            axisAligned = true
        case .tangent:
            axisAligned = false
        case .default:
            var aligned = true
            var p0 = points[0]
            for p1 in points.dropFirst() {
                let v = p1.position - p0.position
                let l = v.projected(onto: pathPlane.rawValue).length
                if l < v.length * 0.9 {
                    aligned = false
                    break
                }
                p0 = p1
            }
            axisAligned = aligned
        }

        func rotateShape(by rotation: Rotation, twisting: Bool = false) {
            if isTapered {
                profileRotation = rotation * profileRotation
                if !twisting {
                    guideRotation = rotation * guideRotation
                }
            }
            shape.rotate(by: rotation)
            shapeNormal.rotate(by: rotation)
        }

        func lengthAndDirection(from a: PathPoint, to b: PathPoint) -> (length: Double, direction: Vector?) {
            var ab = b.position - a.position
            let length = ab.length
            if axisAligned {
                let projected = ab.projected(onto: pathPlane.rawValue)
                if !projected.isZero {
                    ab = projected
                }
            }
            return (length, ab.direction)
        }

        // Interpolate tilt along straight sections, keeping corners and ends unchanged
        let vertexCount = isCyclic ? points.count - 1 : points.count
        let edges = zip(points, points.dropFirst()).map { lengthAndDirection(from: $0, to: $1) }
        let seam: (normal: Vector, stretch: (distance: Double, along: Vector))?
        if isTapered, along.isClosed, let incoming = edges.last?.direction, let outgoing = edges.first?.direction {
            let (axis, angle) = axisAndAngleBetweenNormalizedVectors(incoming, outgoing)
            let halfAngle = angle / 2
            let normal = incoming.rotated(by: Rotation(unchecked: axis, angle: halfAngle))
            let stretchAxis = incoming.rotated(by: Rotation(unchecked: axis, angle: halfAngle - .halfPi))
            seam = (normal, (1 / cos(halfAngle), stretchAxis))
        } else {
            seam = nil
        }
        let corners = (0 ..< vertexCount).filter { index in
            if !isCyclic, index == 0 || index == vertexCount - 1 {
                return true
            }
            guard let incoming = edges[(index + edges.count - 1) % edges.count].direction,
                  let outgoing = edges[index].direction
            else {
                return true
            }
            return !incoming.isApproximatelyEqual(to: outgoing)
        }
        func cornerTilt(at index: Int, incoming: Bool) -> Rotation {
            if !isCyclic, index == 0 || index == vertexCount - 1 {
                return .identity
            }
            guard let n1 = edges[(index + edges.count - 1) % edges.count].direction,
                  let n2 = edges[index].direction
            else {
                return .identity
            }
            let (axis, angle) = axisAndAngleBetweenNormalizedVectors(n1, n2)
            let tilt = angle / (angle > miterLimit.angle ? 3 : 2)
            return Rotation(unchecked: axis, angle: incoming ? tilt : -tilt)
        }
        var contourTilts = [Int: Rotation]()
        let runEnds = isCyclic ? corners + corners.prefix(1).map { $0 + vertexCount } : corners
        for (start, end) in zip(runEnds, runEnds.dropFirst()) where end > start + 1 {
            let length = (start ..< end).reduce(0.0) { $0 + edges[$1 % edges.count].length }
            guard length > epsilon else { continue }
            let startTilt = cornerTilt(at: start, incoming: false)
            let endTilt = cornerTilt(at: end % vertexCount, incoming: true)
            var distance = 0.0
            for index in start + 1 ..< end {
                distance += edges[(index - 1) % edges.count].length
                contourTilts[index % vertexCount] = startTilt.interpolated(with: endTilt, by: distance / length)
            }
        }

        typealias Contour = (path: Path, transform: ((Vertex) -> Vertex)?)
        let length = along.length
        func scaleFactors(at distance: Double) -> Vector {
            let fraction = length > epsilon ? min(max(distance / length, 0), 1) : 0
            return [1 - fraction + taper.x * fraction, 1 - fraction + taper.y * fraction, 1]
        }
        func taperFrame() -> Rotation {
            guideRotation * taperAxes
        }
        func taperedShape(at distance: Double) -> Path {
            guard isTapered else { return shape }
            let frame = taperFrame(), scale = scaleFactors(at: distance)
            return shape.mapPoints { point in
                point.withPosition(point.position.rotated(by: -frame).scaled(by: scale).rotated(by: frame))
            }
        }

        func transformedShape(
            for p: PathPoint,
            _ scale: (distance: Double, along: Vector)?,
            at distance: Double = 0,
            tilt: Rotation = .identity,
            snappingTo snapPoint: Vector? = nil
        ) -> Contour {
            if isTapered {
                let frame = taperFrame(), factors = scaleFactors(at: distance)
                let toTaperFrame = -frame * profileRotation
                let fromTaperFrame = tilt * frame
                let stretchDirection = scale?.along.direction
                let stretch = scale?.distance ?? 1
                func position(_ position: Vector) -> Vector {
                    var result = position.rotated(by: toTaperFrame).scaled(by: factors)
                        .rotated(by: fromTaperFrame)
                    if let direction = stretchDirection {
                        result += direction * result.dot(direction) * (stretch - 1)
                    }
                    result += p.position
                    return snapPoint.flatMap { result.isApproximatelyEqual(to: $0) ? $0 : nil } ?? result
                }
                let contour = mapPoints { point in
                    let color = p.color.map { (point.color ?? .white) * $0 } ?? point.color
                    return point.withPosition(position(point.position)).withColor(color)
                }
                let transform: (Vertex) -> Vertex = { source in
                    var vertex = source.withPosition(position(source.position))
                    let n = source.normal.rotated(by: toTaperFrame)
                    var normal = Vector(n.x * factors.y, n.y * factors.x, n.z * factors.x * factors.y)
                        .rotated(by: fromTaperFrame)
                    if let direction = stretchDirection {
                        normal += direction * normal.dot(direction) * (1 / stretch - 1)
                    }
                    vertex.normal = normal
                    if let color = p.color {
                        vertex.color = source.color * color
                    }
                    return vertex
                }
                return (contour, transform)
            }
            var shape = shape.rotated(by: tilt)
            if let color = p.color {
                shape = shape.mapColors { ($0 ?? .white) * color }
            }
            if let (distance, along) = scale, let line = Line(origin: .zero, direction: along) {
                shape.stretch(by: distance, along: line)
            }
            shape.translate(by: p.position)
            if let snapPoint {
                shape = shape.mapPoints {
                    $0.position.isApproximatelyEqual(to: snapPoint) ? $0.withPosition(snapPoint) : $0
                }
            }
            return (shape, nil)
        }

        func projectionRange(of shape: Path, along axis: Vector) -> (min: Double, max: Double) {
            var result = (min: Double.infinity, max: -Double.infinity)
            for p in shape.points {
                let projection = p.position.dot(axis)
                result.min = min(result.min, projection)
                result.max = max(result.max, projection)
            }
            if result.min == .infinity {
                return (0, 0)
            }
            return result
        }

        func snapCoincidentPoints(in shapes: [Path]) -> [Path] {
            var points = [Vector]()
            func snap(_ position: Vector) -> Vector {
                if let match = points.first(where: { $0.isApproximatelyEqual(to: position) }) {
                    return match
                }
                points.append(position)
                return position
            }
            return shapes.map { shape in
                shape.mapPoints { $0.withPosition(snap($0.position)) }
            }
        }

        func twistShape(_ distance: Double) {
            let angle = twist * (distance / length)
            rotateShape(by: Rotation(unchecked: shapeNormal, angle: angle), twisting: true)
        }

        func transformedShapes(for index: Int, firstOnly: Bool = false) -> [Contour] {
            assert(index > 0)
            let p0 = points[index > 1 ? index - 2 : points.count - 2]
            let p1 = points[index - 1]
            let p2 = points[index]
            let (incomingLength, n1) = lengthAndDirection(from: p0, to: p1)
            let (outgoingLength, n2) = lengthAndDirection(from: p1, to: p2)
            let distance = distances[index - 1]
            twistShape(incomingLength)
            guard let n1, let n2 else {
                appendPoint(index - 1)
                return [transformedShape(for: p1, nil, at: distance)]
            }
            if let tilt = contourTilts[index - 1] {
                let normal = shapeNormal.rotated(by: tilt)
                let cosine = normal.dot(n2)
                let scale: (Double, Vector)? = abs(cosine) > epsilon ?
                    (1 / abs(cosine), n2 - normal * cosine) : nil
                appendPoint(index - 1)
                return [transformedShape(for: p1, scale, at: distance, tilt: tilt)]
            }
            var (axis, angle) = axisAndAngleBetweenNormalizedVectors(n1, n2)
            func miteredShape() -> [Contour] {
                angle /= 2
                let r = Rotation(unchecked: axis, angle: angle)
                rotateShape(by: r)
                let stretchDistance = 1 / cos(angle)
                let stretchAxis = n1.rotated(by: Rotation(unchecked: axis, angle: angle - .halfPi))
                let results = [transformedShape(for: p1, (stretchDistance, stretchAxis), at: distance)]
                appendPoint(index - 1)
                rotateShape(by: r)
                return results
            }
            if angle > miterLimit.angle {
                let bevelAngle = angle / 3
                let stretchDistance = 1 / cos(bevelAngle)
                let shouldSeparateInnerCorner = angle < .halfPi - .radians(epsilon)
                let maximumInnerCornerGap = shouldSeparateInnerCorner ?
                    max(taperedShape(at: distance).bounds.size.length * 1e-5, scaleLimit * 2) : 0
                let incomingSideAxis = n1.rotated(by: Rotation(unchecked: axis, angle: -.halfPi))
                let cornerShape = taperedShape(at: distance)
                let incomingSideRange = projectionRange(of: cornerShape, along: incomingSideAxis)
                let outgoingSideAxis = n1.rotated(by: Rotation(unchecked: axis, angle: angle - .halfPi))
                let outgoingShape = cornerShape.rotated(by: Rotation(unchecked: axis, angle: angle))
                let outgoingSideRange = projectionRange(of: outgoingShape, along: outgoingSideAxis)
                let innerCorner = Line(
                    origin: p1.position + incomingSideAxis * incomingSideRange.min,
                    direction: n1
                ).flatMap { incomingLine in
                    Line(
                        origin: p1.position + outgoingSideAxis * outgoingSideRange.min,
                        direction: n2
                    ).flatMap { incomingLine.intersection(with: $0) }
                }
                let bevelRotation = Rotation(unchecked: axis, angle: bevelAngle)
                rotateShape(by: bevelRotation)
                let incomingAxis = n1.rotated(by: Rotation(unchecked: axis, angle: bevelAngle - .halfPi))
                let incomingRange = projectionRange(of: taperedShape(at: distance), along: incomingAxis)
                let incomingAdvanceToCorner: Double? = innerCorner.flatMap {
                    let denominator = n1.dot(incomingAxis)
                    guard abs(denominator) > epsilon else {
                        return nil
                    }
                    let incomingSupport = incomingRange.min * stretchDistance
                    let advance = (
                        p1.position.dot(incomingAxis) + incomingSupport - $0.dot(incomingAxis)
                    ) / denominator
                    return advance.isFinite ? advance : nil
                }
                let rawIncomingAdvance = incomingAdvanceToCorner ??
                    incomingRange.max * tan(angle / 2)
                let incomingGap = min(max(rawIncomingAdvance / 2, 0), maximumInnerCornerGap)
                let incomingLimit = incomingLength / 2
                let incomingAdvance = min(
                    max(rawIncomingAdvance - incomingGap, 0),
                    incomingLimit
                )
                rotateShape(by: bevelRotation)
                let outgoingAxis = n1.rotated(by: Rotation(unchecked: axis, angle: bevelAngle * 2 - .halfPi))
                let outgoingRange = projectionRange(of: taperedShape(at: distance), along: outgoingAxis)
                let outgoingAdvanceToCorner: Double? = innerCorner.flatMap {
                    let denominator = n2.dot(outgoingAxis)
                    guard abs(denominator) > epsilon else {
                        return nil
                    }
                    let outgoingSupport = outgoingRange.min * stretchDistance
                    let advance = (
                        $0.dot(outgoingAxis) - p1.position.dot(outgoingAxis) - outgoingSupport
                    ) / denominator
                    return advance.isFinite ? advance : nil
                }
                let rawOutgoingAdvance = outgoingAdvanceToCorner ??
                    outgoingRange.max * tan(angle / 2)
                let outgoingGap = min(max(rawOutgoingAdvance / 2, 0), maximumInnerCornerGap)
                let outgoingLimit = outgoingLength / 2
                let outgoingAdvance = min(
                    max(rawOutgoingAdvance - outgoingGap, 0),
                    outgoingLimit
                )
                let advance = min(incomingAdvance, outgoingAdvance)
                let outgoing = firstOnly ? nil : transformedShape(
                    for: p1.withPosition(p1.position + n2 * advance),
                    (stretchDistance, outgoingAxis),
                    at: distance + advance,
                    snappingTo: shouldSeparateInnerCorner || outgoingAdvanceToCorner == nil ? nil : innerCorner
                )
                rotateShape(by: -bevelRotation)
                let incoming = transformedShape(
                    for: p1.withPosition(p1.position - n1 * advance),
                    (stretchDistance, incomingAxis),
                    at: distance - advance,
                    snappingTo: shouldSeparateInnerCorner || incomingAdvanceToCorner == nil ? nil : innerCorner
                )
                rotateShape(by: bevelRotation)
                guard let outgoing else {
                    appendPoint(index - 1, offset: -advance)
                    rotateShape(by: bevelRotation)
                    return [incoming]
                }
                appendPoint(index - 1, offset: -advance)
                appendPoint(index - 1, offset: advance)
                rotateShape(by: bevelRotation)
                return [incoming, outgoing]
            }
            return miteredShape()
        }

        // Prepare initial shape
        var contours = [Contour]()
        var shapeToPointIndex: [Int] = []
        func appendPoint(_ index: Int, offset: Double = 0) {
            shapeToPointIndex.append(index)
            contourOffsets.append(distances[index] + offset)
        }
        do {
            var p0p1 = (points[1].position - points[0].position)
            if align == .axis {
                let projected = p0p1.projected(onto: pathPlane.rawValue)
                if !projected.isZero {
                    p0p1 = projected
                }
            }
            if let p0p1 = p0p1.direction {
                rotateShape(by: rotationBetweenNormalizedVectors(shapeNormal, p0p1))
            }
        }
        let initialShape = shape

        if isCyclic {
            for i in 2 ..< points.count {
                guard !isCancelled() else { return ([], [], []) }
                contours += transformedShapes(for: i)
            }
            contours += transformedShapes(for: 1)
            contours += transformedShapes(for: 2, firstOnly: true)
        } else {
            // A tapered loop has distinct sections on either side of its seam.
            // Miter both into the same plane so the loft can join them there.
            func endpoint(_ point: PathPoint, distance: Double) -> Contour {
                let tilt = seam.map {
                    rotationBetweenNormalizedVectors(shape.faceNormal, $0.normal)
                } ?? .identity
                return transformedShape(for: point, seam?.stretch, at: distance, tilt: tilt)
            }
            contours.append(endpoint(points[0], distance: 0))
            appendPoint(0)
            for i in 2 ..< points.count {
                guard !isCancelled() else { return ([], [], []) }
                contours += transformedShapes(for: i)
            }
            let last2 = points.suffix(2).map(\.position)
            twistShape((last2[1] - last2[0]).length)
            contours.append(endpoint(points.last!, distance: length))
            appendPoint(points.count - 1)
        }
        var shapes = contours.map(\.path)
        var transforms = contours.compactMap(\.transform)

        if isCyclic {
            // Compute final shape
            shape = initialShape
            shapeNormal = shape.faceNormal
            twistShape(length)
            let expected = transformedShapes(for: 2, firstOnly: true)[0].path

            func rotationBetween(_ a: Path?, _ b: Path, checkSign: Bool = true) -> Rotation {
                guard let a else { return .identity }
                let b = b.rotated(by: rotationBetweenNormalizedVectors(a.faceNormal, b.faceNormal))
                let points0 = a.points, points1 = b.points
                let delta = (points0[1].position - points0[0].position)
                    .angle(with: points1[1].position - points1[0].position)
                let rotation = Rotation(unchecked: b.faceNormal, angle: delta)
                if checkSign, rotationBetween(
                    a,
                    b.rotated(by: rotation),
                    checkSign: false
                ).angle > delta {
                    // TODO: this is pretty weird - find better solution
                    return Rotation(unchecked: b.faceNormal, angle: -delta)
                }
                return rotation
            }

            // Fix up angles
            let last = shapes.last!
            shapes[shapes.count - 1] = expected
            if !last.isApproximatelyEqual(to: expected) {
                let r = rotationBetween(expected, last)
                let delta = r.axis.dot(shapeNormal) > 0 ? r.angle : -r.angle
                var distance = 0.0
                var prev = points[0].position
                for i in 0 ..< shapes.count - 1 {
                    let position = points[shapeToPointIndex[i]].position
                    distance += position.distance(from: prev)
                    prev = position
                    var shape = shapes[i]
                    let offset = shape.bounds.center
                    shape.translate(by: -offset)
                    let angle = delta * (distance / length)
                    shape.rotate(by: .init(unchecked: shapeNormal, angle: angle))
                    shape.translate(by: offset)
                    shapes[i] = shape
                }
            }
        }

        // Remove the extra closing sample and wrap closed path offsets to 0...1
        contourOffsets = Array(contourOffsets.prefix(shapes.count))
        if isCyclic, let first = contourOffsets.first {
            var previous = first
            var offset = -first
            for i in contourOffsets.indices {
                let distance = contourOffsets[i]
                if distance < previous { offset += length }
                contourOffsets[i] = distance + offset
                previous = distance
            }
        }
        contourOffsets = contourOffsets.map { length > epsilon ? $0 / length : 0 }

        // Double up shapes at sharp corners
        let startIndex = isCyclic ? 0 : 1
        let shouldDoubleClosingShape = isCyclic && !points[shapeToPointIndex[shapes.count - 1]].isCurved
        for i in (startIndex ..< shapes.count - 1).reversed() where !points[shapeToPointIndex[i]].isCurved {
            shapes.insert(shapes[i], at: i)
            contourOffsets.insert(contourOffsets[i], at: i)
            if isTapered { transforms.insert(transforms[i], at: i) }
        }
        if shouldDoubleClosingShape {
            shapes.append(shapes[shapes.count - 1])
            contourOffsets.append(contourOffsets.last!)
        }
        if isTapered, along.isClosed {
            shapes.append(shapes[0])
            transforms.append(transforms[0])
            contourOffsets.append(1)
        }
        return (isCyclic ? snapCoincidentPoints(in: shapes) : shapes, contourOffsets, transforms)
    }

    /// Returns contours and normalized distances along the profile and axis.
    func latheContoursWithOffsets(
        along: Path,
        slices: Int,
        miterLimit: MiterLimit = .infinity,
        preparedProfileBounds: Bounds? = nil
    ) -> (contours: [Path], contourOffsets: [Double], axisOffsets: [Double]) {
        let axis = along.points.reduce(into: [PathPoint]()) { points, point in
            guard let previous = points.last else {
                points.append(point)
                return
            }
            if !point.position.isApproximatelyEqual(to: previous.position) {
                points.append(point)
            }
        }
        switch axis.count {
        case 0:
            return ([], [], [])
        case 1:
            let profile = preparedProfileBounds == nil ? latheProfile : self
            return profile.latheContoursWithOffsets(
                along: .line(axis[0].position, axis[0].position + .unitY),
                slices: slices,
                miterLimit: miterLimit,
                preparedProfileBounds: preparedProfileBounds
            )
        default:
            break
        }

        let profile = preparedProfileBounds == nil ? latheProfile : self
        guard profile.points.count > 1 else {
            return ([], [], [])
        }
        var profilePoints = profile.points
        if profile.isClosed,
           let start = profilePoints.indices.dropLast().first(where: {
               abs(profilePoints[$0].position.x) < epsilon &&
                   abs(profilePoints[$0 + 1].position.x) >= epsilon
           })
        {
            // Start at the axis so loft can fill the ends
            profilePoints.removeLast()
            profilePoints = Array(profilePoints[start...]) + profilePoints[..<start]
            while profilePoints.count > 1,
                  abs(profilePoints[profilePoints.count - 1].position.x) < epsilon,
                  abs(profilePoints[profilePoints.count - 2].position.x) < epsilon
            {
                profilePoints.removeLast()
            }
        }
        // Let loft fill flat ends so they stay perpendicular to the path
        if profilePoints.count > 1,
           abs(profilePoints[0].position.x) < epsilon,
           profilePoints[0].position.y.isApproximatelyEqual(to: profilePoints[1].position.y)
        {
            profilePoints.removeFirst()
        }
        if profilePoints.count > 1,
           abs(profilePoints[profilePoints.count - 1].position.x) < epsilon,
           profilePoints[profilePoints.count - 1].position.y.isApproximatelyEqual(
               to: profilePoints[profilePoints.count - 2].position.y
           )
        {
            profilePoints.removeLast()
        }
        let bounds = preparedProfileBounds ?? profile.bounds
        let height = bounds.size.y
        guard height > epsilon else {
            // Sweep the disk using its outer radius
            guard profile.points.contains(where: { abs($0.position.x) < epsilon }),
                  let rim = profile.points.max(by: { abs($0.position.x) < abs($1.position.x) }),
                  abs(rim.position.x) > epsilon
            else {
                return ([], [], [])
            }
            return Path([
                rim.withPosition([rim.position.x, 1, 0]),
                rim.withPosition([rim.position.x, 0, 0]),
            ]).latheContoursWithOffsets(along: along, slices: slices, miterLimit: miterLimit)
        }

        var lengths = [Double]()
        var cumulativeLengths = [0.0]
        var directions = [Vector]()
        for (previous, point) in zip(axis, axis.dropFirst()) {
            let segment = point.position - previous.position
            let length = segment.length
            guard length > epsilon, let direction = segment.direction else {
                continue
            }
            lengths.append(length)
            cumulativeLengths.append((cumulativeLengths.last ?? 0) + length)
            directions.append(direction)
        }

        let axisLength = cumulativeLengths.last ?? 0
        guard axisLength > epsilon else {
            return ([], [], [])
        }

        let isClosed = along.isClosed
        func direction(atVertex index: Int) -> Vector {
            if isClosed, index == 0 || index == directions.count {
                return (directions.last! + directions[0]).direction ?? directions[0]
            }
            return switch index {
            case 0:
                directions[0]
            case directions.count:
                directions[directions.count - 1]
            default:
                (directions[index - 1] + directions[index]).direction ?? directions[index]
            }
        }

        // Keep bevel offsets on the original path for sampling the profile
        var sectionPoints: [PathPoint] = isClosed ? [] : [axis[0]]
        var sectionDistances: [Double] = isClosed ? [] : [0.0]
        var sectionNormals: [Vector] = isClosed ? [] : [directions[0]]
        var sectionDirections: [Vector] = isClosed ? [] : [directions[0]]
        var bevelSegments = Set<Int>()
        let maximumRadius = profilePoints.map { abs($0.position.x) }.max() ?? 0
        let cornerIndices = isClosed ? 0 ..< axis.count : 1 ..< axis.count - 1
        for index in cornerIndices {
            let incoming = (index + directions.count - 1) % directions.count
            let outgoing = index % directions.count
            let n1 = directions[incoming], n2 = directions[outgoing]
            let (turnAxis, angle) = axisAndAngleBetweenNormalizedVectors(n1, n2)
            if angle > miterLimit.angle, maximumRadius > epsilon {
                let tilt = angle / 3
                let advance = min(
                    maximumRadius * (tan(angle / 2) - tan(tilt)),
                    min(lengths[incoming], lengths[outgoing]) / 2
                )
                if advance > epsilon {
                    sectionPoints.append(axis[incoming].interpolated(
                        with: axis[index], by: 1 - advance / lengths[incoming]
                    ))
                    sectionDistances.append(cumulativeLengths[index] - advance)
                    sectionNormals.append(n1.rotated(by: Rotation(unchecked: turnAxis, angle: tilt)))
                    sectionDirections.append(n1)
                    bevelSegments.insert(sectionPoints.count - 1)
                    sectionPoints.append(axis[index].interpolated(
                        with: axis[outgoing + 1], by: advance / lengths[outgoing]
                    ))
                    sectionDistances.append(cumulativeLengths[index] + advance)
                    sectionNormals.append(n1.rotated(by: Rotation(unchecked: turnAxis, angle: tilt * 2)))
                    sectionDirections.append(n2)
                    continue
                }
            }
            sectionPoints.append(axis[index])
            sectionDistances.append(cumulativeLengths[index])
            sectionNormals.append(direction(atVertex: index))
            sectionDirections.append(n2)
        }
        if !isClosed {
            sectionPoints.append(axis.last!)
            sectionDistances.append(axisLength)
            sectionNormals.append(directions.last!)
            sectionDirections.append(directions.last!)
        }

        var previousDirection = sectionNormals[0]
        var frame = rotationBetweenNormalizedVectors(.unitZ, previousDirection)
        var frames = [frame]
        for normal in sectionNormals.dropFirst() {
            frame = rotationBetweenNormalizedVectors(previousDirection, normal) * frame
            frames.append(frame)
            previousDirection = normal
        }

        if isClosed {
            // Spread the closing rotation around the loop
            let closingIndex = frames.count - (bevelSegments.contains(0) ? 2 : 1)
            let firstAxis = Vector.unitX.rotated(by: frames[0])
            let lastAxis = Vector.unitX.rotated(by: frames[closingIndex])
            let correction = rotationBetweenNormalizedVectors(lastAxis, firstAxis)
            let angle = correction.axis.dot(sectionNormals[0]) < 0 ? -correction.angle : correction.angle
            for index in frames.indices {
                let t = (sectionDistances[index] - sectionDistances[0]) / axisLength
                frames[index] = Rotation(unchecked: sectionNormals[index], angle: angle * t) * frames[index]
            }
            frames[closingIndex] = frames[0]
            if closingIndex + 1 < frames.count {
                frames[closingIndex + 1] = frames[1]
            }
        }

        func pointAndFrame(at distance: Double) -> (point: PathPoint, frame: Rotation, direction: Vector) {
            let distance = min(max(distance, 0), axisLength)
            for index in sectionPoints.indices where distance.isApproximatelyEqual(to: sectionDistances[index]) {
                return (sectionPoints[index], frames[index], sectionDirections[index])
            }
            for index in sectionPoints.indices.dropLast() {
                let start = sectionDistances[index]
                let end = sectionDistances[index + 1]
                if distance <= end {
                    let t = (distance - start) / (end - start)
                    let direction = bevelSegments.contains(index) ?
                        sectionDirections[index].lerp(sectionDirections[index + 1], t).normalized() :
                        (sectionPoints[index + 1].position - sectionPoints[index].position).normalized()
                    return (
                        sectionPoints[index].interpolated(with: sectionPoints[index + 1], by: t),
                        frames[index].interpolated(with: frames[index + 1], by: t),
                        direction
                    )
                }
            }
            return (sectionPoints.last!, frames.last!, sectionDirections.last!)
        }

        // Keep points at the same height to preserve flat caps and inner walls
        var samples = [(point: PathPoint, axisPoint: PathPoint, frame: Rotation, direction: Vector, distance: Double)]()
        func appendSample(_ point: PathPoint, at distance: Double) {
            let (axisPoint, frame, direction) = pointAndFrame(at: distance)
            samples.append((point, axisPoint, frame, direction, distance))
        }
        var previousPoint = profilePoints[0]
        var previousAxisDistance = axisLength * (previousPoint.position.y - bounds.min.y) / height
        appendSample(previousPoint, at: previousAxisDistance)
        for point in profilePoints.dropFirst() {
            let axisDistance = axisLength * (point.position.y - bounds.min.y) / height
            let start = min(previousAxisDistance, axisDistance)
            let end = max(previousAxisDistance, axisDistance)
            let intermediateDistances = sectionDistances.filter {
                $0 > start + epsilon && $0 < end - epsilon
            }
            for distance in axisDistance < previousAxisDistance ? intermediateDistances
                .reversed() : intermediateDistances
            {
                let t = (distance - previousAxisDistance) / (axisDistance - previousAxisDistance)
                appendSample(previousPoint.interpolated(with: point, by: t), at: distance)
            }
            appendSample(point, at: axisDistance)
            previousPoint = point
            previousAxisDistance = axisDistance
        }
        let slices = max(3, slices)
        var contourOffsets = [0.0]
        for (previous, sample) in zip(samples, samples.dropFirst()) {
            contourOffsets.append(contourOffsets.last! + previous.point.position.distance(from: sample.point.position))
        }
        let profileLength = contourOffsets.last ?? 0
        contourOffsets = contourOffsets.map { profileLength > epsilon ? $0 / profileLength : 0 }
        var contours = samples.map { profilePoint, axisPoint, frame, direction, distance in
            let radius = abs(profilePoint.position.x)
            let color = profilePoint.color.map { profileColor in
                axisPoint.color.map { profileColor * $0 } ?? profileColor
            } ?? axisPoint.color
            guard radius >= epsilon else {
                return Path([.point(axisPoint.position, color: color)])
            }
            func section(frame: Rotation, direction: Vector) -> Path {
                var contour = Path.circle(radius: radius, segments: slices, color: color)
                    .rotated(by: .roll(-.halfPi))
                    .rotated(by: frame)
                let normal = contour.faceNormal
                let cosine = normal.dot(direction)
                if abs(cosine) > epsilon,
                   let stretchAxis = Line(origin: .zero, direction: direction - normal * cosine)
                {
                    contour.stretch(by: 1 / abs(cosine), along: stretchAxis)
                }
                return contour
            }
            var contour = section(frame: frame, direction: direction)
            if let index = bevelSegments.first(where: {
                distance > sectionDistances[$0] && distance < sectionDistances[$0 + 1]
            }) {
                // Keep bevel sides straight when adding profile points
                let t = (distance - sectionDistances[index]) /
                    (sectionDistances[index + 1] - sectionDistances[index])
                let a = section(frame: frames[index], direction: sectionDirections[index])
                let b = section(frame: frames[index + 1], direction: sectionDirections[index + 1])
                contour = Path(zip(a.points, b.points).map { $0.interpolated(with: $1, by: t) })
            }
            return contour.translated(by: axisPoint.position)
        }
        if isClosed,
           let firstSample = samples.first, let lastSample = samples.last,
           abs(firstSample.distance - lastSample.distance).isApproximatelyEqual(to: axisLength),
           abs(firstSample.point.position.x).isApproximatelyEqual(to: abs(lastSample.point.position.x)),
           let first = contours.first, let last = contours.last,
           first.points.count == last.points.count
        {
            // Match the closing points without changing their other properties
            contours[contours.count - 1] = Path(zip(last.points, first.points).map {
                $0.withPosition($1.position)
            })
        }
        return (contours, contourOffsets, samples.map { $0.distance / axisLength })
    }
}

private extension Path {
    /// Samples a quadratic Bézier spline from sanitized control points.
    /// - Parameters:
    ///   - points: The sanitized points, including the closing duplicate for a closed path.
    ///   - hasDetail: Whether to sample the spline. When false, returns the control polygon
    ///     without inserting midpoints between adjacent curved points.
    ///   - detailAt: The sampling detail at an index in `points`. Nonpositive detail
    ///     keeps that control point in the sampled path.
    static func sampleCurve(_ points: [PathPoint], hasDetail: Bool, detailAt: (Int) -> Int) -> Path {
        guard hasDetail, points.count > 2 else {
            return Path(unchecked: points, plane: nil)
        }
        enum ArcRange {
            case lhs, rhs, all
        }

        func arc(
            _ p0: PathPoint,
            _ p1: PathPoint,
            _ p2: PathPoint,
            _ detail: Int,
            _ range: ArcRange = .all
        ) -> [PathPoint] {
            guard detail > 0 else {
                return range == .lhs ? [p0, p1] : [p1]
            }
            let detail = detail + 1
            assert(detail >= 2)
            let steps: [Double]
            switch range {
            case .all:
                // excludes start and end points
                steps = (1 ..< detail).map { Double($0) / Double(detail) }
            case .lhs:
                // includes start and end point
                let range = 0 ..< Int(ceil(Double(detail) / 2))
                steps = range.map { Double($0) / Double(detail) } + [0.5]
            case .rhs:
                // excludes end point
                let range = detail / 2 + 1 ..< detail
                steps = [0.5] + range.map { Double($0) / Double(detail) }
            }

            return steps.map {
                var texcoord: Vector?
                if let t0 = p0.texcoord, let t1 = p1.texcoord, let t2 = p2.texcoord {
                    texcoord = [
                        quadraticBezier(t0.x, t1.x, t2.x, $0),
                        quadraticBezier(t0.y, t1.y, t2.y, $0),
                        quadraticBezier(t0.z, t1.z, t2.z, $0),
                    ]
                }
                var color: Color?
                if p0.color != nil || p1.color != nil || p2.color != nil {
                    color = [
                        p0.color ?? .white,
                        p1.color ?? .white,
                        p2.color ?? .white,
                    ].lerp($0)
                }
                return .curve(
                    quadraticBezier(p0.position.x, p1.position.x, p2.position.x, $0),
                    quadraticBezier(p0.position.y, p1.position.y, p2.position.y, $0),
                    quadraticBezier(p0.position.z, p1.position.z, p2.position.z, $0),
                    texcoord: texcoord,
                    color: color
                )
            }
        }

        var result = [PathPoint]()
        let count = points.count
        let isClosed = pointsAreClosed(unchecked: points)
        let start = isClosed ? 0 : 1, end = count - 1
        var (p0, p1) = isClosed ? (points[count - 2], points[0]) : (points[0], points[1])
        if !isClosed {
            if p0.isCurved, count >= 3 {
                let detail = detailAt(0)
                let pe = extrapolate(points[2], p1, p0)
                if p1.isCurved {
                    result += arc(pe.lerp(p0, 0.5), p0, p0.lerp(p1, 0.5), detail, .rhs)
                } else {
                    result += arc(pe, p0, p1, detail, .rhs)
                }
            } else {
                result.append(p0)
            }
        }
        for i in start ..< end {
            let p2 = points[(i + 1) % count]
            let detail = detailAt(i)
            switch (p0.isCurved, p1.isCurved, p2.isCurved) {
            case (false, true, false):
                result += arc(p0, p1, p2, detail > 0 ? detail + 1 : 0)
            case (true, true, true):
                let p0p1 = p0.lerp(p1, 0.5)
                result.append(p0p1)
                result += arc(p0p1, p1, p1.lerp(p2, 0.5), detail)
            case (true, true, false):
                let p0p1 = p0.lerp(p1, 0.5)
                result.append(p0p1)
                result += arc(p0p1, p1, p2, detail)
            case (false, true, true):
                result += arc(p0, p1, p1.lerp(p2, 0.5), detail)
            case (_, false, _):
                result.append(p1)
            }
            p0 = p1
            p1 = p2
        }
        if !isClosed {
            let p2 = points.last!
            if p2.isCurved, count >= 3 {
                let detail = detailAt(count - 1)
                p1 = p0
                let pe = extrapolate(points[count - 3], p1, p2)
                if p1.isCurved {
                    result += arc(p1.lerp(p2, 0.5), p2, p2.lerp(pe, 0.5), detail, .lhs)
                } else {
                    result += arc(p1, p2, pe, detail, .lhs).dropFirst()
                }
            } else {
                result.append(p2)
            }
        } else {
            result.append(result[0])
        }
        let path = Path(result)
        assert(path.isClosed == isClosed)
        return path
    }
}
