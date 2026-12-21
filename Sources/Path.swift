//
//  Path.swift
//  Euclid
//
//  Created by Nick Lockwood on 03/07/2018.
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

/// A path made up of a sequence of straight line segments between points.
///
/// A ``Path`` can be either open (a *polyline*) or closed (a *polygon*), but should not be
/// self-intersecting or otherwise degenerate.
///
/// A path may be formed from multiple subpaths, which can be accessed via the ``Path/subpaths`` property.
/// A closed ``Path`` can be converted to one or more ``Polygon``s, but it can also be used for other
/// purposes, such as defining a cross-section or profile of a 3D shape.
///
/// Paths are typically 2-dimensional, but because ``PathPoint`` positions have a Z coordinate, they are
/// not *required* to be. Even a flat ``Path`` (where all points lie on the same plane) can be translated or
/// rotated so that its points do not necessarily lie on the *XY* plane.
public struct Path: Hashable, Sendable {
    private let storage: Storage

    /// The plane upon which all path points lie. Will be nil for non-planar paths.
    public let plane: Plane?

    /// The winding rule used to fill coplanar contours and self-intersections.
    /// Empty paths use ``WindingRule/default``.
    public var windingRule: WindingRule = .default {
        didSet { windingRule = normalizedWindingRule(windingRule) }
    }
}

extension Path: CustomDebugStringConvertible, CustomReflectable {
    public var debugDescription: String {
        let windingRuleSuffix = windingRule == .default ? "" : ".withWindingRule(.\(windingRule))"
        switch storage {
        case .points([]):
            return "Path.empty"
        case let .points(points):
            let v = points.map {
                "\n\t\("\($0)".dropFirst("PathPoint".count)),"
            }.joined()
            return "Path([\(v)\n])\(windingRuleSuffix)"
        case let .subpaths(subpaths):
            let p = subpaths.map {
                "\n\t\("\($0)".replacingOccurrences(of: "\n", with: "\n\t")),"
            }.joined()
            return "Path(subpaths: [\(p)\n])\(windingRuleSuffix)"
        }
    }

    public var customMirror: Mirror {
        Mirror(self, children: [
            "isClosed": isClosed,
            "plane": plane as Any,
        ], displayStyle: .struct)
    }
}

extension Path: Codable {
    private enum CodingKeys: CodingKey {
        case points, subpaths, windingRule
    }

    /// Creates a new path by decoding from the given decoder.
    /// - Parameter decoder: The decoder to read data from.
    public init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: CodingKeys.self) {
            let points = try container.decodeIfPresent([PathPoint].self, forKey: .points)
            if var subpaths = try container.decodeIfPresent([Path].self, forKey: .subpaths) {
                if let points {
                    subpaths.insert(Path(points), at: 0)
                }
                self.init(subpaths: subpaths)
            } else {
                self.init(points ?? [])
            }
            let windingRule = try container.decodeIfPresent(WindingRule.self, forKey: .windingRule) ?? .default
            self.windingRule = normalizedWindingRule(windingRule)
        } else {
            let container = try decoder.singleValueContainer()
            let points = try container.decode([PathPoint].self)
            self.init(points)
        }
    }

    /// Encodes this path into the given encoder.
    /// - Parameter encoder: The encoder to write data to.
    public func encode(to encoder: Encoder) throws {
        let subpaths = subpaths
        if subpaths.count < 2, windingRule == .default {
            try (subpaths.first?.points ?? []).encode(to: encoder)
        } else {
            var container = encoder.container(keyedBy: CodingKeys.self)
            if subpaths.count < 2 {
                try container.encode(subpaths.first?.points ?? [], forKey: .points)
            } else {
                try container.encode(subpaths, forKey: .subpaths)
            }
            if windingRule != .default {
                try container.encode(windingRule, forKey: .windingRule)
            }
        }
    }
}

public extension Path {
    /// The winding rule used when filling a path.
    enum WindingRule: String, CaseIterable, Hashable, Codable, Sendable {
        /// Use the operation's automatic fill heuristic.
        case `default`
        /// Fill a point if a ray from it crosses an odd number of contour edges.
        case evenOdd
        /// Fill regions whose signed winding count is nonzero.
        case nonZero
    }

    /// An empty path.
    static let empty: Path = .init([])

    /// A Boolean value that indicates whether the path is empty (has no points).
    /// - Note: This is not the same as checking if the path is closed or has zero area.
    var isEmpty: Bool {
        switch storage {
        case let .points(points): points.isEmpty
        case let .subpaths(subpaths): subpaths.allSatisfy(\.isEmpty)
        }
    }

    /// The array of points that makes up this path.
    /// - Note: If the path has subpaths then the points returned may not represent a single contour.
    var points: [PathPoint] {
        switch storage {
        case let .points(points): points
        case let .subpaths(subpaths): subpaths.flatMap(\.points)
        }
    }

    /// An array of the subpaths that make up the path.
    /// - Note: For paths without nested subpaths, this will return an array containing only `self`.
    var subpaths: [Path] {
        switch storage {
        case .points: [self]
        case let .subpaths(subpaths): subpaths
        }
    }

    /// Indicates whether the path is a closed path.
    /// - Note: Empty and single-point paths are closed. A compound path is closed only if all its subpaths are closed.
    var isClosed: Bool {
        switch storage {
        case let .points(points): pointsAreClosed(unchecked: points)
        case let .subpaths(subpaths): subpaths.allSatisfy(\.isClosed)
        }
    }

    /// A Boolean value that indicates whether all the path's points lie on a single plane.
    var isPlanar: Bool {
        plane != nil
    }

    /// A Boolean value that indicates whether any of the path's points have colors.
    var hasColors: Bool {
        points.contains(where: { $0.color != nil })
    }

    /// A Boolean value that indicates whether the path's points have texture coordinates.
    var hasTexcoords: Bool {
        points.contains(where: { $0.texcoord != nil })
    }

    /// The total length of the path or subpaths.
    var length: Double {
        switch storage {
        case let .points(points):
            var prev = points.first?.position ?? .zero
            return points.dropFirst().reduce(0.0) {
                let position = $1.position
                defer { prev = position }
                return $0 + position.distance(from: prev)
            }
        case let .subpaths(subpaths):
            return subpaths.reduce(0) { $0 + $1.length }
        }
    }

    /// Returns an interpolated point at a normalized distance along the path or subpaths.
    /// - Parameter t: The fraction of the total path length, from 0 to 1, excluding gaps between subpaths.
    /// - Returns: An interpolated path point, or `nil` if the path is empty. Values outside 0 to 1
    ///   are clamped for open paths, or wrapped if all subpaths are closed.
    func interpolatedPoint(by t: Double) -> PathPoint? {
        interpolatedPoint(at: t * length)
    }

    /// Returns an interpolated point at the specified distance along the path or subpaths.
    /// - Parameter distance: The distance from the start of the path.
    /// - Returns: An interpolated path point, clamped to the path ends for open paths,
    ///   or wrapped around the total length if all subpaths are closed.
    func interpolatedPoint(at distance: Double) -> PathPoint? {
        let points = points
        guard let first = points.first else {
            return nil
        }
        let length = length
        guard length > 0 else {
            return first
        }

        var remaining: Double
        if isClosed {
            remaining = distance.truncatingRemainder(dividingBy: length)
            if remaining < 0 {
                remaining += length
            }
        } else if distance <= 0 {
            return first
        } else if distance >= length {
            return points.last
        } else {
            remaining = distance
        }

        for subpath in subpaths {
            guard var previousPoint = subpath.points.first else {
                continue
            }
            for point in subpath.points.dropFirst() {
                let segmentLength = (point.position - previousPoint.position).length
                let tolerance = min(epsilon, segmentLength / 2)
                if remaining < tolerance { return previousPoint }
                if abs(remaining - segmentLength) < tolerance { return point }
                if remaining <= segmentLength {
                    var interpolatedPoint = previousPoint.interpolated(
                        with: point,
                        by: segmentLength > 0 ? remaining / segmentLength : 0
                    )
                    let tangent = point.position - previousPoint.position
                    interpolatedPoint.orientation = Rotation(forward: tangent, up: tangent.cross(subpath.faceNormal))
                    return interpolatedPoint
                }
                remaining -= segmentLength
                previousPoint = point
            }
        }
        return isClosed ? first : points.last
    }

    /// Select distances independently within each subpath, retaining original interior points.
    /// Open paths clamp to their endpoints; closed paths wrap. Omitted ends select a full
    /// circuit for closed paths, or the remaining portion of an open path.
    /// Point orientations are sampled from the source path. Later operations may recalculate them.
    /// Descending bounds reverse the selected path and its orientations.
    /// - Parameters:
    ///   - start: The distance from the start of each subpath.
    ///   - end: The end distance, or `nil` to select the remaining path or a full closed circuit.
    ///   - step: Optional distance between samples. Negative steps sample from the selected end.
    ///     Without a step, the original interior points are retained. Closed contours remain closed.
    ///     Open endpoints are included only when reached by a step.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: The selected path. Multiple circuits form separate subpaths.
    ///   Invalid distances or a zero or nonfinite step return an empty path.
    func interpolated(
        from start: Double = 0, to end: Double? = nil, step: Double? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Path {
        guard start.isFinite, end?.isFinite != false,
              step.map({ $0.isFinite && $0 != 0 }) != false, !isCancelled()
        else { return .empty }
        return Path(unchecked: .subpaths(subpaths.flatMap { path -> [Path] in
            let length = path.length
            guard length > 0 else { return [path] }
            if let end, end < start {
                let selected = path.interpolated(
                    from: end,
                    to: start,
                    step: step.map { -$0 },
                    isCancelled: isCancelled
                )
                if step != nil { return selected.subpaths }
                return selected.subpaths.reversed().map { subpath in
                    let points = subpath.points.reversed().map { point -> PathPoint in
                        var point = point
                        if let orientation = point.orientation {
                            point.orientation = Rotation(forward: -orientation.forward, up: orientation.up)
                        }
                        return point
                    }
                    return Path(unchecked: .points(points), plane: nil, preserveOrientations: true)
                }
            }
            let origin = path.isClosed ? start : min(max(start, 0), length)
            let finish = end.map { path.isClosed ? $0 : min(max($0, 0), length) } ??
                (path.isClosed ? origin + length : length)
            var offset = origin
            if path.isClosed {
                offset = origin.truncatingRemainder(dividingBy: length)
                if offset < 0 { offset += length }
            }
            // Avoid a round trip through offset + length for a complete circuit.
            // Rounding can otherwise make it appear to contain an additional lap.
            let distance = path.isClosed && end == nil ? length : finish - origin
            guard distance.isFinite else { return [] }
            // Repeated vertices in a single point array imply subpath boundaries.
            // Split complete laps explicitly so no connecting edges are lost.
            if path.isClosed, distance > length {
                var remaining = distance
                var laps = [Path]()
                while remaining > length {
                    if isCancelled() { return [] }
                    laps.append(path.interpolated(from: offset, step: step, isCancelled: isCancelled))
                    remaining -= length
                }
                if remaining > 0 {
                    laps.append(path.interpolated(
                        from: offset,
                        to: offset + remaining,
                        step: step,
                        isCancelled: isCancelled
                    ))
                }
                if let step, step < 0 { laps.reverse() }
                return laps.flatMap(\.subpaths)
            }
            if let step, distance > 0 {
                var points = [PathPoint]()
                var index = 0.0
                let closed = path.isClosed && distance == length
                while true {
                    if isCancelled() { return [] }
                    let travelled = index * abs(step)
                    let atEnd = travelled.isApproximatelyEqual(to: distance)
                    guard travelled <= distance || atEnd else { break }
                    if atEnd, closed { break }
                    let position = step > 0 ? min(travelled, distance) : max(distance - travelled, 0)
                    if var point = path.interpolatedPoint(at: offset + position) {
                        if step < 0, let orientation = point.orientation {
                            point.orientation = Rotation(forward: -orientation.forward, up: orientation.up)
                        }
                        points.append(point)
                    }
                    if atEnd { break }
                    let next = index + 1
                    guard next > index else { break }
                    index = next
                }
                if closed, let first = points.first { points.append(first) }
                return [Path(unchecked: .points(sanitizePoints(points)), plane: nil, preserveOrientations: true)]
            }
            guard let first = path.interpolatedPoint(at: offset) else { return [path] }
            var points = [first]
            var corners = [(distance: Double, point: PathPoint)]()
            var position = 0.0
            for index in path.points.indices.dropFirst() {
                position += (path.points[index].position - path.points[index - 1].position).length
                var relative = position - offset
                if path.isClosed, relative <= 0 { relative += length }
                if relative > 0 { corners.append((relative, path.points[index])) }
            }
            corners.sort { $0.distance < $1.distance }
            for corner in corners where corner.distance < distance {
                // Interpolation can snap the start to this vertex. Repeating it
                // would be interpreted as a separate, degenerate subpath.
                if corner.point.position != points.last?.position {
                    points.append(corner.point)
                }
            }
            if distance > 0, let last = path.interpolatedPoint(at: offset + distance),
               last.position != points.last?.position
            {
                points.append(last)
            }
            return [Path(unchecked: .points(sanitizePoints(points)), plane: nil, preserveOrientations: true)]
        }), plane: nil, windingRule: windingRule)
    }

    /// The face normal vector for the path.
    /// - Note: If path is non-planar then this returns an average/approximate normal.
    var faceNormal: Vector {
        plane?.normal ?? faceNormalForPoints(points.map(\.position))
    }

    /// Returns a copy of the polygon with transformed points
    /// - Parameter transform: A closure to be applied to each point in the path.
    func mapPoints(_ transform: (PathPoint) -> PathPoint) -> Path {
        mapPoints(unchecked: transform, plane: nil)
    }

    /// Returns a copy of the polygon with transformed point colors
    /// - Parameter transform: A closure to be applied to each color in the path.
    func mapColors(_ transform: (Color?) -> Color?) -> Path {
        mapPoints(unchecked: { $0.withColor(transform($0.color)) }, plane: plane)
    }

    /// Returns a copy of the path with the specified color applied to each point.
    /// - Parameter color: The color to apply to each point in the path.
    func withColor(_ color: Color?) -> Path {
        mapColors { _ in color }
    }

    /// Returns a copy of the path with the specified winding rule.
    func withWindingRule(_ windingRule: WindingRule) -> Path {
        var path = self
        path.windingRule = windingRule
        return path
    }

    /// Closes the path by joining last point to first.
    /// - Returns: The closed path, or `self` if the path is already closed or empty.
    func closed() -> Path {
        if isClosed {
            return self
        }
        switch storage {
        case var .points(points):
            if points.endpointsMeetWithinJoiningTolerance {
                points[points.count - 1] = points[0]
            } else {
                points.append(points[0])
            }
            return .init(unchecked: .points(sanitizePoints(points)), plane: plane, windingRule: windingRule)
        case let .subpaths(subpaths):
            return .init(unchecked: .subpaths(subpaths.map { $0.closed() }), plane: plane, windingRule: windingRule)
        }
    }

    /// Flips the path along its plane and reverses the path points.
    /// - Returns: The inverted path.
    func inverted() -> Path {
        switch storage {
        case let .points(points):
            .init(
                unchecked: .points(sanitizePoints(points.reversed())),
                plane: plane?.inverted(),
                windingRule: windingRule
            )
        case let .subpaths(subpaths):
            .init(
                unchecked: .subpaths(subpaths.map { $0.inverted() }),
                plane: plane?.inverted(),
                windingRule: windingRule
            )
        }
    }

    /// Creates a path from a collection of path points.
    /// - Parameter points: An ordered collection of ``PathPoint`` making up the path.
    init(_ points: some Collection<PathPoint>) {
        self.init(Array(points), plane: nil)
    }

    /// Creates a path from a collection of points with the specified winding rule.
    /// - Parameters:
    ///   - points: An ordered collection of ``PathPoint`` making up the path.
    ///   - windingRule: The winding rule used to fill the path.
    init(_ points: some Collection<PathPoint>, windingRule: WindingRule) {
        self.init(points)
        self.windingRule = normalizedWindingRule(windingRule)
    }

    /// Creates a composite path from a collection of subpaths.
    /// - Parameter subpaths: A collection of paths.
    init(subpaths: some Collection<Path>) {
        let subpaths = subpaths.flatMap(\.subpaths).filter { !$0.isEmpty }
        guard subpaths.count > 1 else {
            self = subpaths.first ?? .empty
            return
        }
        var pathpoints: [[PathPoint]] = subpaths.map { $0.points }
        outer: do {
            for (i, p) in pathpoints.enumerated() where !pointsAreClosed(unchecked: p) {
                let position = p.last!.position
                let tolerance = p.endJoinTolerance
                for (j, q) in pathpoints.enumerated() where i != j && !pointsAreClosed(unchecked: q) {
                    if position.isApproximatelyEqual(
                        to: q.first!.position, absoluteTolerance: min(tolerance, q.startJoinTolerance)
                    ) {
                        pathpoints[i][pathpoints[i].count - 1].isCurved = p.last!.isCurved || q.first!.isCurved
                        pathpoints[i] += q.dropFirst()
                    } else if position.isApproximatelyEqual(
                        to: q.last!.position, absoluteTolerance: min(tolerance, q.endJoinTolerance)
                    ) {
                        pathpoints[i][pathpoints[i].count - 1].isCurved = p.last!.isCurved || q.last!.isCurved
                        pathpoints[i] += q.dropLast().reversed()
                    } else {
                        continue
                    }
                    let end = pathpoints[i].count - 1
                    if pathpoints[i].endpointsMeetWithinJoiningTolerance {
                        pathpoints[i][end].position = p[0].position
                    }
                    pathpoints.remove(at: j)
                    continue outer
                }
            }
        }
        self.init(unchecked: .subpaths(pathpoints.map {
            Path(unchecked: .points(sanitizePoints($0)), plane: nil)
        }), plane: nil)
    }

    /// Creates a composite path that fills its contours using the specified winding rule.
    /// - Parameters:
    ///   - subpaths: A collection of paths.
    ///   - windingRule: The winding rule used to fill the composite path.
    init(subpaths: some Collection<Path>, windingRule: WindingRule) {
        self.init(subpaths: subpaths)
        self.windingRule = normalizedWindingRule(windingRule)
    }

    /// Creates a closed path from a polygon.
    /// - Parameter polygon: A ``Polygon`` to convert to a path.
    init(_ polygon: Polygon) {
        let hasTexcoords = polygon.hasTexcoords
        let hasVertexColors = polygon.hasVertexColors
        let points = polygon.vertices.map {
            PathPoint(
                $0.position,
                texcoord: hasTexcoords ? $0.texcoord : nil,
                color: hasVertexColors ? $0.color : nil
            )
        }
        self.init(unchecked: points + [points[0]], plane: polygon.plane)
    }

    /// Creates a path from a collection of path points with a common color.
    /// - Parameters:
    ///   - points: An ordered collection of ``PathPoint`` making up the path.
    ///   - windingRule: The winding rule used to fill the path.
    ///   - color: A ``Color`` to apply to the path's points.
    init(_ points: some Collection<PathPoint>, windingRule: WindingRule = .default, color: Color?) {
        self.init(points.map { $0.withColor(color) }, windingRule: windingRule)
    }

    /// Creates a path from a line segment.
    /// - Parameters:
    ///   - segment: The ``LineSegment`` defining the path.
    ///   - color: An optional ``Color`` to apply to the path's points.
    init(_ segment: LineSegment, color: Color? = nil) {
        self.init([.point(segment.start, color: color), .point(segment.end, color: color)])
    }

    /// Creates a path from a set of line segments.
    /// - Parameters:
    ///   - segments: An unsorted, undirected collection of``LineSegment``s to convert to a path.
    ///   - color: An optional ``Color`` to apply to the path's points.
    init(_ segments: some Collection<LineSegment>, color: Color? = nil) {
        self.init(subpaths: segments.map { Path($0, color: color) })
    }

    /// Returns one or more polygons needed to fill the path.
    /// - Parameters:
    ///   - material: An optional ``Polygon/Material-swift.typealias`` to apply to the polygons.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: An array of polygons needed to fill the path, or an empty array if path is not closed.
    /// - Note: Polygon normals are calculated automatically based on the curvature of the path points.
    ///   If the path points do not include textcoords, they will be calculated automatically based on the
    ///   path point positions relative to the bounding rectangle of the path.
    func facePolygons(
        material: Mesh.Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> [Polygon] {
        if requiresFillResolution, windingRule != .default || subpaths.count == 1 {
            let polygons = filledPolygons(material: material, isCancelled: isCancelled)
            return windingRule == .default ? polygons : applyingFaceAttributes(to: polygons)
        }
        guard subpaths.count <= 1 else {
            var polygons = [Polygon]()
            for subpath in subpaths {
                guard !isCancelled() else {
                    return []
                }
                polygons += subpath.facePolygons(material: material, isCancelled: isCancelled)
            }
            return polygons
        }
        guard let vertices = faceVertices else {
            return []
        }
        return [Polygon](vertices, material: material, isCancelled: isCancelled)
    }

    /// An array of vertices suitable for constructing a polygon from the path.
    /// - Note: Vertices include normals and uv coordinates normalized to the bounding
    ///   rectangle of the path. Returns `nil` if path is not closed, or has subpaths.
    var faceVertices: [Vertex]? {
        let count = points.count
        guard isClosed, subpaths.count <= 1, count > 1 else {
            return nil
        }
        var hasTexcoords = true
        var vertices = (0 ..< count - 1).map { i in
            let p1 = points[i]
            let texcoord = p1.texcoord
            hasTexcoords = hasTexcoords && texcoord != nil
            let normal = plane?.normal ?? faceNormalForPoints(
                [points[i > 0 ? i - 1 : count - 2].position, p1.position, points[i + 1].position]
            )
            return Vertex(
                unchecked: p1.position,
                normal,
                texcoord,
                p1.color
            )
        }
        guard !verticesAreDegenerate(vertices) else {
            return nil
        }
        if hasTexcoords {
            return vertices
        }
        var min = Vector(.infinity, .infinity)
        var max = Vector(-.infinity, -.infinity)
        let flatteningPlane = flatteningPlane
        vertices = vertices.map {
            let uv = flatteningPlane.flattenPoint($0.position)
            min.x = Swift.min(min.x, uv.x)
            min.y = Swift.min(min.y, uv.y)
            max.x = Swift.max(max.x, uv.x)
            max.y = Swift.max(max.y, uv.y)
            return Vertex(unchecked: $0.position, $0.normal, uv, $0.color)
        }
        let uvScale = Vector(max.x - min.x, max.y - min.y)
        return vertices.map {
            let uv = Vector(
                ($0.texcoord.x - min.x) / uvScale.x,
                1 - ($0.texcoord.y - min.y) / uvScale.y,
                0
            )
            return Vertex(unchecked: $0.position, $0.normal, uv, $0.color)
        }
    }

    /// An array of vertices suitable for constructing a set of edge polygons for the path.
    /// - Note: Returns an empty array if the path has subpaths.
    var edgeVertices: [Vertex] {
        edgeVertices(for: .default)
    }

    /// An array of vertices suitable for constructing a set of edge polygons for the path.
    /// - Note: Returns an empty array if the path has subpaths.
    /// - Parameter wrapMode: The wrap mode to use for generating texture coordinates.
    /// - Returns: The edge vertices, or an empty array if path has subpaths.
    func edgeVertices(for wrapMode: Mesh.WrapMode) -> [Vertex] {
        guard subpaths.count <= 1 else {
            return [] // Not supported for compound paths
        }

        guard points.count > 1 else {
            return points.first.map { [Vertex($0)] } ?? []
        }

        // get path length
        var totalLength = 0.0
        var minY = 0.0
        var maxY = 0.0
        switch wrapMode {
        case .shrink, .default:
            var prev = points[0].position
            totalLength = points.dropFirst().reduce(0) { total, point in
                defer { prev = point.position }
                return total + point.distance(from: prev)
            }
        case .tube:
            minY = Double.infinity
            maxY = -Double.infinity
            for point in points {
                minY = Swift.min(minY, point.position.y)
                maxY = Swift.max(maxY, point.position.y)
            }
            totalLength = maxY - minY
        case .box, .none:
            break
        }

        let count = isClosed ? points.count - 1 : points.count
        var p1 = isClosed ? points[count - 1] : (
            count > 2 ?
                extrapolate(points[2], points[1], points[0]) :
                extrapolate(points[1], points[0])
        )
        var p2 = points[0]
        var p1p2 = p2.position - p1.position
        var n1: Vector!
        var vertices = [Vertex]()
        var v = 0.0
        let endIndex = count
        let faceNormal = faceNormal
        for i in 0 ..< endIndex {
            p1 = p2
            p2 = i < points.count - 1 ? points[i + 1] :
                (isClosed ? points[1] : (
                    count > 2 ?
                        extrapolate(points[i - 2], points[i - 1], points[i]) :
                        extrapolate(points[i - 1], points[i])
                ))
            let p0p1 = p1p2
            p1p2 = p2.position - p1.position
            let n0 = n1 ?? p0p1.cross(faceNormal).normalized()
            n1 = p1p2.cross(faceNormal).normalized()
            let uv: Vector
            switch wrapMode {
            case .shrink, .default:
                uv = [0, v]
                v += p1p2.length / totalLength
            case .tube:
                uv = totalLength > epsilon ? [0, (maxY - p1.position.y) / totalLength] : .zero
            case .box, .none:
                uv = .zero
            }
            if p1.isCurved {
                let v = Vertex(
                    unchecked: p1.position,
                    (n0 + n1).normalized(),
                    uv,
                    p1.color
                )
                vertices.append(v)
                vertices.append(v)
            } else {
                vertices.append(Vertex(unchecked: p1.position, n0, uv, p1.color))
                vertices.append(Vertex(unchecked: p1.position, n1, uv, p1.color))
            }
        }
        var first = vertices.removeFirst()
        if isClosed {
            switch wrapMode {
            case .shrink, .default:
                first.texcoord = [0, v]
            case .tube, .box, .none:
                break
            }
            vertices.append(first)
        } else {
            vertices.removeLast()
        }
        return vertices
    }

    /// Returns the ordered array of path edges.
    var orderedEdges: [LineSegment] {
        switch storage {
        case let .subpaths(subpaths):
            subpaths.flatMap(\.orderedEdges)
        case let .points(points):
            points.orderedEdges
        }
    }

    /// An unordered set of path edges.
    /// The direction of each edge is normalized relative to the origin to simplify edge-equality comparisons.
    var undirectedEdges: Set<LineSegment> {
        Set(orderedEdges.map(LineSegment.init(undirected:)))
    }

    /// Returns a copy of the path uniformly scaled about the origin to the specified length.
    /// - Parameter length: The target length, excluding gaps between subpaths.
    /// - Returns: The scaled path, or `self` if its length is zero.
    /// - Note: Uses the same minimum scale as `scaled(by:)`. Negative lengths also reflect the path.
    func withLength(_ length: Double) -> Path {
        let currentLength = self.length
        guard currentLength > 0 else {
            return self
        }
        return scaled(by: length / currentLength)
    }

    /// Returns the path recentered on the origin.
    func withNormalizedPosition() -> (path: Path, offset: Vector) {
        let offset = points.centroid
        return offset.isZero ? (self, .zero) : (translated(by: -offset), offset)
    }

    /// Returns a copy of the path with added points to support a twist.
    /// - Parameters:
    ///   - detail: The target number of segments per full rotation.
    ///   - twist: The total twist angle to apply along the path.
    /// - Returns: A path with additional points inserted where needed, or `self` if no extra detail is required.
    ///
    /// Use this method to subdivide path segments before extruding a shape with a twist, so the
    /// extrusion has enough intermediate cross-sections to represent the rotation smoothly.
    func withDetail(_ detail: Int, forTwist twist: Angle) -> Path {
        guard detail > 2, twist != .zero, var prev = points.first else {
            return self
        }
        let subpaths = subpaths
        guard subpaths.count == 1 else {
            return Path(subpaths: subpaths.map {
                $0.withDetail(detail, forTwist: twist)
            }, windingRule: windingRule)
        }
        let total = length
        let maxStep = Angle.twoPi / max(1, Double(detail / 2))
        var split = false
        let path = Path([prev] + points.dropFirst().flatMap { point -> [PathPoint] in
            defer { prev = point }
            let length = (point.position - prev.position).length
            let step = abs(twist) * (length / total)
            if step >= maxStep {
                split = true
                return [prev.lerp(point, 0.5).curved(), point]
            }
            return [point]
        }).withWindingRule(windingRule)
        return split ? path.withDetail(detail, forTwist: twist) : path
    }

    /// Returns a copy of the path with over-limit corners split into bevels.
    /// - Parameters:
    ///   - miterLimit: The miter threshold beyond which a corner is beveled.
    ///   - strokeWidth: The stroke width used to calculate bevel point positions.
    func withMiterLimit(_ miterLimit: MiterLimit, forStrokeWidth strokeWidth: Double) -> Path {
        guard miterLimit.ratio.isFinite, strokeWidth > 0 else {
            return self
        }
        switch storage {
        case let .subpaths(subpaths):
            return .init(unchecked: .subpaths(subpaths.map {
                $0.withMiterLimit(miterLimit, forStrokeWidth: strokeWidth)
            }), plane: plane, windingRule: windingRule)
        case let .points(points):
            let isClosed = pointsAreClosed(unchecked: points)
            let count = isClosed ? points.count - 1 : points.count
            guard count > 2 else {
                return self
            }
            let miterAngle = miterLimit.angle
            var result = [PathPoint]()
            result.reserveCapacity(points.count)
            for i in 0 ..< count {
                let p1 = points[i]
                guard isClosed || i > 0 && i < count - 1 else {
                    result.append(p1)
                    continue
                }
                let p0 = points[i > 0 ? i - 1 : count - 1]
                let p2 = points[i < count - 1 ? i + 1 : 0]
                let incoming = (p1.position - p0.position).lengthAndDirection
                let outgoing = (p2.position - p1.position).lengthAndDirection
                guard let n1 = incoming.direction, let n2 = outgoing.direction else {
                    result.append(p1)
                    continue
                }
                let angle = angleBetweenNormalizedVectors(n1, n2)
                guard angle > miterAngle else {
                    result.append(p1)
                    continue
                }
                let advance = min(
                    strokeWidth / 2 * tan(angle / 2),
                    incoming.length,
                    outgoing.length
                ) / 2
                guard advance > scaleLimit else {
                    result.append(p1)
                    continue
                }
                let incomingPoint = p0.lerp(p1, 1 - advance / incoming.length)
                    .curved(p1.isCurved)
                let outgoingPoint = p1.lerp(p2, advance / outgoing.length)
                    .curved(p1.isCurved)
                result.append(incomingPoint)
                result.append(outgoingPoint)
            }
            if isClosed, let first = result.first {
                result.append(first)
            }
            return .init(unchecked: .points(sanitizePoints(result)), plane: plane, windingRule: windingRule)
        }
    }
}

struct PathContainmentIndex {
    private let entries: [(point: Vector?, bounds: Bounds, polygon: Polygon?)]

    init(_ paths: [Path]) {
        self.entries = paths.map { ($0.points.first?.position, $0.bounds, Polygon($0)) }
    }

    func depth(of index: Int) -> Int {
        containingPathIndexes(for: index).count
    }

    /// Returns the indexes of paths whose filled area contains the first point of the indexed path.
    func containingPathIndexes(for index: Int) -> [Int] {
        guard entries.indices.contains(index),
              let point = entries[index].point
        else {
            return []
        }
        return entries.indices.filter { otherIndex in
            guard otherIndex != index,
                  entries[otherIndex].bounds.intersects(point),
                  entries[otherIndex].polygon?.intersects(point) == true
            else {
                return false
            }
            return true
        }
    }
}

public extension Polygon {
    /// Creates a single polygon from a path.
    /// - Parameters:
    ///   - shape: The ``Path`` to convert to a polygon.
    ///   - material: An optional ``Material-swift.typealias`` to apply to the polygon.
    ///
    /// Path may be convex or concave, but must be closed, planar and non-degenerate, and must not
    /// include subpaths. For a non-planar path, or one with subpaths, use ``Path/facePolygons(material:isCancelled:)``.
    init?(_ shape: Path, material: Material? = nil) {
        guard let vertices = shape.faceVertices, let plane = shape.plane else {
            return nil
        }
        self.init(
            unchecked: vertices,
            plane: plane,
            isConvex: nil,
            sanitizeNormals: false,
            material: material
        )
    }
}

extension Path {
    enum Storage: Hashable {
        case points([PathPoint])
        case subpaths([Path])
    }

    /// Used by Transformable functions
    /// This method validates the points and will create sub-paths if needed
    init(_ points: [PathPoint], plane: Plane?) {
        let subpaths = subpathsFor(points)
        self.init(unchecked: .subpaths(subpaths), plane: plane)
    }

    /// This method assumes points do not have subpaths and may assert if they do
    init(unchecked points: [PathPoint], plane: Plane?) {
        assert(subpathsFor(points).count <= 1)
        self.init(unchecked: .points(points), plane: plane)
    }

    init(
        unchecked storage: Storage,
        plane: Plane?,
        preserveOrientations: Bool = false,
        windingRule: WindingRule = .default
    ) {
        switch storage {
        case let .points(points):
            assert(sanitizePoints(points) == points)
            let computedPlane = plane ?? Plane(points: points.map(\.position))
            let points = preserveOrientations ? points : points.withOrientations(faceNormal: computedPlane?.normal)
            self.storage = .points(points)
            if let plane {
                assert(points.map(\.position).allSatisfy { plane.intersects($0) })
            }
            self.plane = computedPlane
        case let .subpaths(subpaths):
            switch subpaths.count {
            case 0:
                self.storage = .points([])
                self.plane = nil
            case 1:
                assert(sanitizePoints(subpaths[0].points) == subpaths[0].points)
                self = subpaths[0]
            default:
                assert(subpaths.allSatisfy { sanitizePoints($0.points) == $0.points })
                self.storage = storage
                if let plane {
                    self.plane = plane
                    assert(points.map(\.position).allSatisfy { plane.intersects($0) })
                } else {
                    let plane = subpaths.first?.plane
                    if subpaths.dropFirst().allSatisfy({
                        $0.plane.isApproximatelyEqual(to: plane) ||
                            // TODO: if plane is inverted, should we invert the path?
                            $0.plane.isApproximatelyEqual(to: plane?.inverted())
                    }) {
                        self.plane = plane
                    } else {
                        self.plane = nil
                    }
                }
            }
        }
        self.windingRule = normalizedWindingRule(windingRule)
    }

    /// Creates a path containing merged collinear segments and any isolated points.
    init(
        segments: Set<LineSegment>,
        isolatedPoints: Set<Vector>,
        plane: Plane,
        isCancelled: CancellationHandler
    ) {
        var merged = [LineSegment]()
        for segment in segments.sorted() {
            var segment = segment
            for index in merged.indices.reversed() {
                guard !isCancelled() else {
                    self = .empty
                    return
                }
                let other = merged[index]
                let line = Line(segment)
                guard line.distance(from: other.start) <= epsilon, line.distance(from: other.end) <= epsilon
                else { continue }
                let a = (other.start - segment.start).dot(line.direction)
                let b = (other.end - segment.start).dot(line.direction)
                let length = segment.length
                guard max(a, b) >= -epsilon, min(a, b) <= length + epsilon else { continue }
                let start = min(a, b) < 0 ? (a < b ? other.start : other.end) : segment.start
                let end = max(a, b) > length ? (a > b ? other.start : other.end) : segment.end
                if let union = LineSegment(undirected: start, end) {
                    segment = union
                    merged.remove(at: index)
                }
            }
            merged.append(segment)
        }
        var subpaths = merged.map { Path($0) }
        for point in isolatedPoints.sorted() {
            guard !isCancelled() else {
                self = .empty
                return
            }
            if !merged.contains(where: { $0.distance(from: point) <= epsilon }) {
                subpaths.append(Path([.point(point)]))
            }
        }
        if isCancelled() {
            self = .empty
        } else {
            self.init(unchecked: .subpaths(subpaths), plane: plane)
        }
    }

    /// Test if path is self-intersecting
    var isSimple: Bool {
        // TODO: what should we do about subpaths?
        !pointsAreSelfIntersecting(points.map(\.position))
    }

    /// Returns the most suitable FlatteningPlane for the path
    var flatteningPlane: FlatteningPlane {
        FlatteningPlane(normal: faceNormal)
    }

    // TODO: what about subpaths? What about winding rule?
    /// A Boolean value that indicates whether the path has no enclosed area.
    var hasZeroArea: Bool {
        points.vectorArea.length < epsilon
    }

    /// Returns a copy of the polygon with transformed points, preserving current plane
    func mapPoints(unchecked transform: (PathPoint) -> PathPoint, plane: Plane?) -> Path {
        switch storage {
        case let .points(points):
            .init(unchecked: .points(sanitizePoints(points.map(transform))), plane: plane, windingRule: windingRule)
        case let .subpaths(subpaths):
            .init(unchecked: .subpaths(subpaths.map {
                // subpaths can sometimes have an inverse plane to the overall path
                let plane = $0.plane == self.plane ? plane : plane?.inverted()
                return $0.mapPoints(unchecked: transform, plane: plane)
            }), plane: plane, windingRule: windingRule)
        }
    }

    // flattens z-axis
    // TODO: this is a hack and should be replaced by a better solution
    func flattened() -> Path {
        guard subpaths.count == 1 else {
            return Path(subpaths: subpaths.map { $0.flattened() }, windingRule: windingRule)
        }
        if points.allSatisfy({ $0.position.z == 0 }) {
            return self
        }
        let flatteningPlane = flatteningPlane
        return Path(unchecked: .points(sanitizePoints(points.map {
            PathPoint(
                flatteningPlane.flattenPoint($0.position),
                texcoord: $0.texcoord,
                color: $0.color,
                isCurved: $0.isCurved
            )
        })), plane: .xy, windingRule: windingRule)
    }

    /// Decomposes the filled area of a closed planar path into coplanar polygons.
    /// In `.default` mode, compound paths use even-odd winding and single contours use nonzero winding.
    /// - Parameters:
    ///   - clockwise: When specified, fill only regions with the given winding direction in the flattened plane.
    ///   - material: The material assigned to every returned polygon.
    ///   - isCancelled: Callback used to cancel the operation.
    func filledPolygons(
        clockwise: Bool? = nil,
        material: Mesh.Material?,
        isCancelled: CancellationHandler
    ) -> [Polygon] {
        guard isClosed, let plane, !isCancelled() else {
            return []
        }

        let usingEvenOddRule = windingRule == .evenOdd || (windingRule == .default && subpaths.count > 1)
        func isFilled(_ winding: Int) -> Bool {
            if let clockwise {
                return clockwise ? winding > 0 : winding < 0
            }
            return usingEvenOddRule ? !winding.isMultiple(of: 2) : winding != 0
        }

        let flatteningPlane = FlatteningPlane(normal: plane.normal)
        let contours = subpaths.map {
            $0.points.dropLast().map { flatteningPlane.flattenPoint($0.position) }
        }.filter { $0.count > 2 }

        struct ScanlineEdge {
            let id: Int
            let start: Vector
            let end: Vector
            let segment: LineSegment
            let bounds: Bounds
            let yMin: Double
            let yMax: Double
            let winding: Int

            init?(_ start: Vector, _ end: Vector, id: Int) {
                guard !start.y.isApproximatelyEqual(to: end.y),
                      let segment = LineSegment(start: start, end: end)
                else {
                    return nil
                }
                self.id = id
                self.start = start
                self.end = end
                self.segment = segment
                self.bounds = segment.bounds
                self.yMin = min(start.y, end.y)
                self.yMax = max(start.y, end.y)
                self.winding = start.y < end.y ? 1 : -1
            }

            func contains(_ y: Double) -> Bool {
                yMin < y && y < yMax
            }

            func x(at y: Double) -> Double {
                let t = (y - start.y) / (end.y - start.y)
                return start.x + (end.x - start.x) * t
            }
        }

        struct ScanlineSpan: Hashable {
            let leftEdgeID: Int
            let rightEdgeID: Int
        }

        struct PolygonPair: Hashable {
            let first: Int
            let second: Int

            init(_ first: Int, _ second: Int) {
                self.first = min(first, second)
                self.second = max(first, second)
            }
        }

        var nextEdgeID = 0
        let edges = contours.flatMap { contour -> [ScanlineEdge] in
            var edges = [ScanlineEdge]()
            var p0 = contour.last!
            for p1 in contour {
                if let edge = ScanlineEdge(p0, p1, id: nextEdgeID) {
                    edges.append(edge)
                    nextEdgeID += 1
                }
                p0 = p1
            }
            return edges
        }
        guard !edges.isEmpty else {
            return []
        }

        var yValues = edges.flatMap { [$0.yMin, $0.yMax] }
        var intersectionChecks = 0
        for i in edges.indices {
            for j in edges.indices.dropFirst(i + 1) {
                if intersectionChecks.isMultiple(of: cancellationCheckInterval), isCancelled() {
                    return []
                }
                intersectionChecks += 1
                guard edges[i].bounds.intersects(edges[j].bounds),
                      let intersection = edges[i].segment.intersection(with: edges[j].segment),
                      edges[i].yMin < intersection.y,
                      intersection.y < edges[i].yMax,
                      edges[j].yMin < intersection.y,
                      intersection.y < edges[j].yMax
                else {
                    continue
                }
                yValues.append(intersection.y)
            }
        }
        yValues.sort()
        yValues = yValues.reduce(into: []) { values, y in
            if let last = values.last, last.isApproximatelyEqual(to: y) {
                return
            }
            values.append(y)
        }
        guard !isCancelled() else {
            return []
        }

        var polygons = [Polygon]()
        var scanlineLevelsByPolygon = [(Double, Double)]()
        var pointsByScanline = [Double: Set<Vector>]()
        var previousPolygonIndexBySpan = [ScanlineSpan: Int]()
        for (index, levels) in zip(yValues, yValues.dropFirst()).enumerated()
            where levels.1 - levels.0 > epsilon
        {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                return []
            }
            let (y0, y1) = levels
            let y = (y0 + y1) / 2
            let activeEdges = edges.filter { $0.contains(y) }.sorted {
                let x0 = $0.x(at: y), x1 = $1.x(at: y)
                if x0.isApproximatelyEqual(to: x1) {
                    return $0.winding < $1.winding
                }
                return x0 < x1
            }

            var winding = 0
            var startEdge: ScanlineEdge?
            var polygonIndexBySpan = [ScanlineSpan: Int]()
            for edge in activeEdges {
                let previousWinding = winding
                winding += edge.winding
                let wasFilled = isFilled(previousWinding)
                let nowFilled = isFilled(winding)
                if !wasFilled, nowFilled {
                    startEdge = edge
                } else if wasFilled, !nowFilled, let leftEdge = startEdge {
                    let x0Left = leftEdge.x(at: y0)
                    let x0Right = edge.x(at: y0)
                    let x1Right = edge.x(at: y1)
                    let x1Left = leftEdge.x(at: y1)
                    guard abs(edge.x(at: y) - leftEdge.x(at: y)) > epsilon else {
                        continue
                    }
                    let vertices = [
                        flatteningPlane.unflattenPoint([x0Left, y0], onto: plane),
                        flatteningPlane.unflattenPoint([x0Right, y0], onto: plane),
                        flatteningPlane.unflattenPoint([x1Right, y1], onto: plane),
                        flatteningPlane.unflattenPoint([x1Left, y1], onto: plane),
                    ].removingAdjacentDuplicates()
                    if vertices.count > 2, let polygon = Polygon(vertices, material: material) {
                        let polygon = polygon.plane.normal.dot(plane.normal) < 0 ? polygon.inverted() : polygon
                        let span = ScanlineSpan(leftEdgeID: leftEdge.id, rightEdgeID: edge.id)
                        if let index = previousPolygonIndexBySpan[span],
                           let merged = polygons[index].merge(polygon)
                        {
                            polygons[index] = merged
                            scanlineLevelsByPolygon[index].1 = y1
                            polygonIndexBySpan[span] = index
                        } else {
                            polygonIndexBySpan[span] = polygons.count
                            polygons.append(polygon)
                            scanlineLevelsByPolygon.append((y0, y1))
                        }
                        for point in vertices {
                            let flattenedY = flatteningPlane.flattenPoint(point).y
                            if flattenedY.isApproximatelyEqual(to: y0) {
                                pointsByScanline[y0, default: []].insert(point)
                            } else if flattenedY.isApproximatelyEqual(to: y1) {
                                pointsByScanline[y1, default: []].insert(point)
                            }
                        }
                    }
                    startEdge = nil
                }
            }
            previousPolygonIndexBySpan = polygonIndexBySpan
        }

        guard polygons.count > 1 else {
            return polygons
        }

        // A contour vertex anywhere in the path adds a global scanline, which can subdivide otherwise
        // unrelated spans. Align T-junctions between bands, then merge exclusively across horizontal
        // scanline boundaries. This removes scanline artifacts without generally detessellating the fill.
        for (index, levels) in scanlineLevelsByPolygon.enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() { return [] }
            let bounds = polygons[index].bounds.inset(by: -epsilon)
            let points = pointsByScanline[levels.0, default: []]
                .union(pointsByScanline[levels.1, default: []])
                .filter { bounds.intersects($0) }
            polygons[index].insertEdgePoints(Array(points), isCancelled: isCancelled)
        }
        var polygonIndicesByScanlineEdge = [LineSegment: [Int]]()
        for (index, polygon) in polygons.enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() { return [] }
            for edge in polygon.undirectedEdges {
                let start = flatteningPlane.flattenPoint(edge.start)
                let end = flatteningPlane.flattenPoint(edge.end)
                if start.y.isApproximatelyEqual(to: end.y) {
                    polygonIndicesByScanlineEdge[edge, default: []].append(index)
                }
            }
        }

        var visitedPairs = Set<PolygonPair>()
        let pairs = polygonIndicesByScanlineEdge.keys.sorted().compactMap { edge -> PolygonPair? in
            guard let indices = polygonIndicesByScanlineEdge[edge], indices.count == 2 else {
                return nil
            }
            let pair = PolygonPair(indices[0], indices[1])
            return visitedPairs.insert(pair).inserted ? pair : nil
        }
        guard !isCancelled() else {
            return []
        }
        var parents = Array(polygons.indices)
        var mergedPolygons = polygons.map(Optional.some)
        func root(of index: Int) -> Int {
            var index = index
            while parents[index] != index {
                index = parents[index]
            }
            return index
        }
        for (index, pair) in pairs.enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() { return [] }
            let first = root(of: pair.first)
            let second = root(of: pair.second)
            guard first != second else {
                continue
            }
            let kept = min(first, second)
            let removed = max(first, second)
            guard let a = mergedPolygons[kept],
                  let b = mergedPolygons[removed],
                  a.material == b.material,
                  a.plane.isApproximatelyEqual(to: b.plane),
                  let merged = a.merge(
                      unchecked: b,
                      ensureConvex: false,
                      allowDisjointSharedVertices: true,
                      allowRepeatedVertexPositions: true
                  )
            else {
                continue
            }
            mergedPolygons[kept] = merged
            mergedPolygons[removed] = nil
            parents[removed] = kept
        }
        var result = mergedPolygons.compactMap { $0 }
        // The adjacency pass above is bounded by the original scanline graph. Orthogonal paths can be
        // exhaustively merged without producing costly high-vertex curved polygons.
        guard edges.allSatisfy({ $0.start.x.isApproximatelyEqual(to: $0.end.x) }) else {
            return result
        }
        while true {
            if isCancelled() {
                return []
            }
            var indicesByEdge = [LineSegment: [Int]]()
            for (index, polygon) in result.enumerated() {
                for edge in polygon.undirectedEdges {
                    let start = flatteningPlane.flattenPoint(edge.start)
                    let end = flatteningPlane.flattenPoint(edge.end)
                    if start.y.isApproximatelyEqual(to: end.y) {
                        indicesByEdge[edge, default: []].append(index)
                    }
                }
            }
            var didMerge = false
            for edge in indicesByEdge.keys.sorted() {
                guard let indices = indicesByEdge[edge], indices.count == 2,
                      let merged = result[indices[0]].merge(result[indices[1]])
                else {
                    continue
                }
                result[indices[0]] = merged
                result.remove(at: indices[1])
                didMerge = true
                break
            }
            if !didMerge {
                return result
            }
        }
    }

    /// Returns whether the contours can be resolved together by a winding rule.
    var requiresFillResolution: Bool {
        isClosed && plane != nil && (subpaths.count > 1 || !isSimple)
    }

    /// Returns whether the original contours already describe the boundary selected by the fill rule.
    var hasResolvedFillBoundary: Bool {
        let contours = subpaths
        guard contours.count > 1, plane != nil,
              contours.allSatisfy({ $0.isClosed && $0.isSimple && !$0.hasZeroArea }),
              !subpathsTouchOrIntersect,
              !subpathsHavePartiallyOverlappingInteriors
        else {
            return false
        }
        guard windingRule == .nonZero else { return true }
        let containment = PathContainmentIndex(contours)
        let normal = faceNormal
        let windings = contours.map { $0.faceNormal.dot(normal) > 0 ? 1 : -1 }
        return contours.indices.allSatisfy { index in
            let outside = containment.containingPathIndexes(for: index).reduce(0) { $0 + windings[$1] }
            return outside == 0 || outside + windings[index] == 0
        }
    }

    func applyingFaceAttributes(to polygons: [Polygon]) -> [Polygon] {
        guard subpaths.count > 1 || (windingRule != .default && requiresFillResolution) else {
            return polygons
        }
        let subpathPoints = subpaths.map {
            Array($0.points.dropLast($0.isClosed ? 1 : 0))
        }
        let allPoints = subpathPoints.flatMap { $0 }
        let hasExplicitTexcoords = allPoints.allSatisfy { $0.texcoord != nil }
        let flatteningPlane = flatteningPlane
        let flattenedPoints = allPoints.map {
            flatteningPlane.flattenPoint($0.position)
        }
        let bounds = Bounds(flattenedPoints)
        let uvScale = bounds.size
        func vertex(for point: PathPoint) -> Vertex {
            var vertex = Vertex(point)
            if !hasExplicitTexcoords {
                let flattened = flatteningPlane.flattenPoint(point.position)
                vertex.texcoord = [
                    (flattened.x - bounds.min.x) / uvScale.x,
                    1 - (flattened.y - bounds.min.y) / uvScale.y,
                    0,
                ]
            }
            return vertex
        }
        let sourceEdges = subpathPoints.flatMap { points -> [(Vertex, Vertex)] in
            let vertices = points.map(vertex(for:))
            guard vertices.count > 1 else {
                return []
            }
            return vertices.indices.map {
                (vertices[$0], vertices[($0 + 1) % vertices.count])
            }
        }
        return polygons.mapVertices { vertex in
            guard let source = sourceEdges.first(where: {
                LineSegment(unchecked: $0.0.position, $0.1.position).intersects(vertex.position)
            }) else {
                return vertex
            }
            let edge = LineSegment(unchecked: source.0.position, source.1.position)
            let distance = (vertex.position - edge.start).dot(edge.direction)
            let t = min(1, max(0, distance / edge.length))
            let attributes = source.0.lerp(source.1, t)
            return vertex.withTexcoord(attributes.texcoord).withColor(attributes.color)
        }
    }

    /// Reconstructs the path around the filled area represented by `polygons`.
    func filledAreaBoundary(from polygons: [Polygon]) -> Path {
        let boundary = Path(
            unchecked: .subpaths(polygons.outlinePaths),
            plane: plane
        ).restoringCurvature(from: self)
        guard windingRule != .default, !boundary.isEmpty, hasColors || hasTexcoords else {
            return boundary
        }
        let edges = subpaths.flatMap { path in
            let points = path.points
            return zip(points, points.dropFirst()).compactMap { a, b in
                LineSegment(start: a.position, end: b.position).map { ($0, a, b) }
            }
        }
        return boundary.mapPoints(unchecked: { point in
            guard let (edge, a, b) = edges.first(where: { $0.0.intersects(point.position) }) else {
                return point
            }
            let distance = (point.position - edge.start).dot(edge.direction)
            let attributes = a.lerp(b, min(1, max(0, distance / edge.length)))
            var point = point
            point.color = attributes.color
            point.texcoord = attributes.texcoord
            return point
        }, plane: boundary.plane)
    }

    /// Returns true when any path point is reused or any subpath edge intersects an earlier subpath edge.
    var subpathsTouchOrIntersect: Bool {
        var previousEdges = [LineSegment]()
        var vertices = Set<Vector>()
        for subpath in subpaths {
            let positions = subpath.points.dropLast(subpath.isClosed ? 1 : 0).map(\.position)
            for position in positions {
                guard vertices.insert(position).inserted else {
                    return true
                }
            }
            for edge in subpath.orderedEdges {
                if previousEdges.contains(where: {
                    lineIntersection(edge.start, edge.end, true, $0.start, $0.end, true) != nil
                }) {
                    return true
                }
            }
            previousEdges += subpath.orderedEdges
        }
        return false
    }

    /// Returns true when subpath interiors partially overlap. Boundary-only contact and full
    /// containment do not count because those cases can still preserve contour correspondence.
    var subpathsHavePartiallyOverlappingInteriors: Bool {
        for (polygon, other, _) in subpathPolygonPairs {
            guard polygon.bounds.intersects(other.bounds),
                  polygon.hasPartialInteriorOverlap(with: other)
            else {
                continue
            }
            return true
        }
        return false
    }

    /// Returns every unique pair of subpaths that can each be represented by a polygon.
    ///
    /// Each tuple contains the polygons for two distinct subpaths and a Boolean indicating whether
    /// their source subpaths share a vertex position. Duplicate closing points are excluded from
    /// that comparison. Pairs involving an open, degenerate, or otherwise non-polygonal subpath
    /// are omitted.
    var subpathPolygonPairs: [(Polygon, Polygon, Bool)] {
        let polygons = subpaths.map { Polygon($0) }
        var result = [(Polygon, Polygon, Bool)]()
        for i in subpaths.indices {
            guard let polygon = polygons[i] else {
                continue
            }
            for j in subpaths.indices.dropFirst(i + 1) {
                guard let other = polygons[j] else {
                    continue
                }
                result.append((polygon, other, subpaths[i].hasCoincidentPoints(with: subpaths[j])))
            }
        }
        return result
    }

    /// Returns whether the paths share a vertex position, ignoring duplicate closing points.
    func hasCoincidentPoints(with other: Path) -> Bool {
        let vertices = Set(points.dropLast(isClosed ? 1 : 0).map(\.position))
        return other.points.dropLast(other.isClosed ? 1 : 0).contains {
            vertices.contains($0.position)
        }
    }

    /// Returns original subpaths with every odd-depth contour flipped so non-zero winding
    /// produces the same filled area as even-odd composition.
    var oddEvenOrientedSubpaths: [Path] {
        let subpaths = subpaths.filter { !$0.isEmpty }
        let entries = subpaths.map {
            (
                points: Array($0.points.dropLast($0.isClosed ? 1 : 0).map(\.position)),
                bounds: $0.bounds,
                polygon: Polygon($0)
            )
        }
        let flatteningPlane = flatteningPlane
        return subpaths.enumerated().map { index, subpath -> Path in
            let depth = entries.indices.filter { otherIndex in
                guard otherIndex != index,
                      let polygon = entries[otherIndex].polygon
                else {
                    return false
                }
                let insideCount = entries[index].points.filter {
                    entries[otherIndex].bounds.intersects($0) && polygon.intersects($0)
                }.count
                return insideCount > entries[index].points.count / 2
            }.count
            let isClockwise = flattenedPointsAreClockwise(subpath.points.map {
                flatteningPlane.flattenPoint($0.position)
            })
            let shouldBeClockwise = depth.isMultiple(of: 2)
            return isClockwise == shouldBeClockwise ? subpath : subpath.inverted()
        }
    }

    /// Returns the outline of the filled area.
    func fillBoundary(isCancelled: CancellationHandler = { false }) -> Path {
        filledAreaBoundary(from: filledPolygons(material: nil, isCancelled: isCancelled))
    }

    func restoringCurvature(from source: Path) -> Path {
        struct CurvedEdge {
            let subpathIndex: Int
            let edgeIndex: Int
            let edgeCount: Int
            let segment: LineSegment

            var direction: Vector { segment.direction }

            func isAdjacent(to other: CurvedEdge, at point: Vector) -> Bool {
                guard subpathIndex == other.subpathIndex,
                      segment.start == point || segment.end == point,
                      other.segment.start == point || other.segment.end == point
                else {
                    return false
                }
                let nextIndex = (edgeIndex + 1) % edgeCount
                let otherNextIndex = (other.edgeIndex + 1) % other.edgeCount
                return nextIndex == other.edgeIndex || otherNextIndex == edgeIndex
            }
        }
        let curvedEdges = source.subpaths.enumerated().flatMap { subpathIndex, subpath -> [CurvedEdge] in
            let points = subpath.points
            let edgeCount = max(0, points.count - 1)
            return zip(points.indices, zip(points, points.dropFirst())).compactMap { edgeIndex, points in
                let (p0, p1) = points
                guard p0.isCurved || p1.isCurved else {
                    return nil
                }
                return CurvedEdge(
                    subpathIndex: subpathIndex,
                    edgeIndex: edgeIndex,
                    edgeCount: edgeCount,
                    segment: LineSegment(unchecked: p0.position, p1.position)
                )
            }
        }
        guard !curvedEdges.isEmpty else {
            return self
        }
        func matchingCurvedEdges(for segment: LineSegment) -> [CurvedEdge] {
            curvedEdges.filter {
                $0.segment.intersects(segment.start) && $0.segment.intersects(segment.end)
            }
        }
        func isCurved(_ point: Vector, between incoming: LineSegment, and outgoing: LineSegment) -> Bool {
            let incomingMatches = matchingCurvedEdges(for: incoming)
            let outgoingMatches = matchingCurvedEdges(for: outgoing)
            guard !incomingMatches.isEmpty, !outgoingMatches.isEmpty else {
                return false
            }
            for match in incomingMatches {
                for other in outgoingMatches {
                    if match.subpathIndex == other.subpathIndex, match.edgeIndex == other.edgeIndex {
                        return true
                    }
                    if match.isAdjacent(to: other, at: point) {
                        return true
                    }
                    if abs(match.direction.dot(other.direction)) > 1 - epsilon {
                        return true
                    }
                }
            }
            return false
        }
        func pointsWithRestoredCurvature(_ points: [PathPoint]) -> [PathPoint] {
            let isClosed = pointsAreClosed(unchecked: points)
            guard points.count > (isClosed ? 3 : 2) else {
                return points
            }
            let indices = isClosed ? points.indices.dropLast() : points.indices[...]
            var result = indices.map { i in
                guard isClosed || (i > 0 && i < points.count - 1) else {
                    return points[i]
                }
                let previousIndex = i == 0 ? points.count - 2 : i - 1
                let nextIndex = isClosed && i == points.count - 2 ? 0 : i + 1
                guard let incoming = LineSegment(
                    start: points[previousIndex].position,
                    end: points[i].position
                ), let outgoing = LineSegment(
                    start: points[i].position,
                    end: points[nextIndex].position
                ) else {
                    return points[i]
                }
                return isCurved(points[i].position, between: incoming, and: outgoing) ?
                    points[i].curved() : points[i]
            }
            if isClosed, let first = result.first {
                result.append(first)
            }
            return result
        }
        switch storage {
        case let .points(points):
            return Path(unchecked: .points(pointsWithRestoredCurvature(points)), plane: plane, windingRule: windingRule)
        case let .subpaths(subpaths):
            return Path(unchecked: .subpaths(subpaths.map {
                $0.restoringCurvature(from: source)
            }), plane: plane, windingRule: windingRule)
        }
    }

    func clippedToYAxis() -> Path {
        guard subpaths.count == 1 else {
            return Path(subpaths: subpaths.map { $0.clippedToYAxis() }, windingRule: windingRule)
        }
        var points = points
        guard !points.isEmpty else {
            return self
        }
        // flip path if it mostly lies right of the origin
        var leftOfOrigin = 0
        var rightOfOrigin = 0
        for p in points {
            if p.position.x > 0 {
                rightOfOrigin += 1
            } else if p.position.x < 0 {
                leftOfOrigin += 1
            }
        }
        if isClosed {
            if points[0].position.x > 0 {
                rightOfOrigin -= 1
            } else if points[0].position.x < 0 {
                leftOfOrigin -= 1
            }
        }
        if rightOfOrigin > leftOfOrigin {
            // Mirror the path about Y axis
            points = points.map {
                var point = $0
                point.position.x = -point.position.x
                return point
            }
        }
        // clip path to Y axis
        var i = points.count - 1
        while i > 0 {
            let p0 = points[i]
            let p1 = points[i - 1]
            if p0.position.x > 0 {
                if p0 == p1 {
                    points.remove(at: i)
                } else if abs(p1.position.x) < epsilon {
                    points.remove(at: i)
                } else if p1.position.x > 0 {
                    points.remove(at: i)
                    points.remove(at: i - 1)
                    i -= 1
                } else {
                    let p0p1 = p0.position - p1.position
                    let dy = p0p1.y / p0p1.x * -p1.position.x
                    points[i].position = [0, p1.position.y + dy]
                    continue
                }
            } else if p1.position.x > 0 {
                if p1 == p0 {
                    points.remove(at: i - 1)
                } else if p0.position.x >= 0 {
                    if i == 1 ||
                        (p1.position.y == p0.position.y && p1.position.z == p0.position.z)
                    {
                        points.remove(at: i - 1)
                    }
                } else {
                    let p0p1 = p1.position - p0.position
                    let dy = p0p1.y / p0p1.x * -p0.position.x
                    points[i - 1].position = [0, p0.position.y + dy]
                    continue
                }
            }
            i -= 1
        }
        return Path(
            unchecked: .points(points),
            plane: nil, // Might have changed if path is self-intersecting
            windingRule: windingRule
        )
    }
}

private extension Path {
    func normalizedWindingRule(_ windingRule: WindingRule) -> WindingRule {
        windingRule == .default || isEmpty ? .default : windingRule
    }
}

extension Collection<Polygon> {
    var outlinePaths: [Path] {
        var edges = boundingEdges
        var paths = [Path]()
        let plane = first?.plane
        let normal = plane?.normal ?? .zero
        while !edges.isEmpty {
            let firstEdge = edges.removeFirst()
            var points = [PathPoint(firstEdge.start), PathPoint(firstEdge.end)]
            while points.last!.position != points[0].position {
                let position = points.last!.position
                let indices = edges.indices.filter { edges[$0].start == position }
                let index: [LineSegment].Index?
                if indices.count > 1 {
                    let previousPosition = points[points.count - 2].position
                    let incoming = position - previousPosition
                    index = indices.max {
                        incoming.cross(edges[$0].end - position).dot(normal) <
                            incoming.cross(edges[$1].end - position).dot(normal)
                    }
                } else {
                    index = indices.first
                }
                if let index {
                    points.append(.point(edges.remove(at: index).end))
                } else {
                    break
                }
            }
            paths += subpathsFor(points.rotatedToCanonicalStart())
        }
        return paths.sorted { lhs, rhs in
            lhs.points.map(\.position).lexicographicallyPrecedes(
                rhs.points.map(\.position),
                by: <
            )
        }
    }
}

private extension [PathPoint] {
    var startJoinTolerance: Double {
        guard let first, let second = dropFirst().first else { return 0 }
        return Swift.min(epsilon, (second.position - first.position).length / 2)
    }

    var endJoinTolerance: Double {
        guard let last, let penultimate = dropLast().last else { return 0 }
        return Swift.min(epsilon, (last.position - penultimate.position).length / 2)
    }

    var endpointsMeetWithinJoiningTolerance: Bool {
        guard let first, let last else { return false }
        let tolerance = Swift.min(startJoinTolerance, endJoinTolerance)
        return first.position.isApproximatelyEqual(to: last.position, absoluteTolerance: tolerance)
    }

    func rotatedToCanonicalStart() -> [PathPoint] {
        guard first?.position == last?.position else {
            return self
        }
        let points = dropLast()
        guard let startIndex = points.indices.min(by: { self[$0].position < self[$1].position }) else {
            return self
        }
        let rotated = Array(self[startIndex ..< points.endIndex] + self[points.startIndex ..< startIndex])
        return rotated + [rotated[0]]
    }

    func withOrientations(faceNormal: Vector?) -> [PathPoint] {
        guard count > 1 else {
            return map {
                var point = $0
                point.orientation = nil
                return point
            }
        }

        let faceNormal = faceNormal ?? faceNormalForPoints(map(\.position))
        var result = self
        let isClosed = pointsAreClosed(unchecked: self)
        let lastConnectedIndex = isClosed ? count - 2 : count - 1

        func direction(from start: Int, to end: Int) -> Vector? {
            (self[end].position - self[start].position).direction
        }

        for index in indices {
            let incoming: Vector? = if index == 0 {
                isClosed ? direction(from: lastConnectedIndex, to: 0) : nil
            } else {
                direction(from: index - 1, to: index)
            }

            let outgoing: Vector? = if index == count - 1 {
                isClosed ? result[0].orientation?.forward : nil
            } else if isClosed, index == lastConnectedIndex {
                direction(from: index, to: 0)
            } else {
                direction(from: index, to: index + 1)
            }

            let tangent: Vector? = switch (incoming, outgoing) {
            case let (incoming?, outgoing?): (incoming + outgoing).direction ?? outgoing
            case let (nil, outgoing?): outgoing
            case let (incoming?, nil): incoming
            case (nil, nil): nil
            }

            result[index].orientation = tangent.flatMap {
                Rotation(forward: $0, up: $0.cross(faceNormal))
            }
        }

        if isClosed {
            result[result.count - 1].orientation = result[0].orientation
        }

        return result
    }
}
