//
//  Bounds.swift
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

/// An axially-aligned bounding box in 3D space.
/// Used for efficient intersection elimination between more complex shapes.
public struct Bounds: Hashable, Sendable {
    /// The minimum coordinate of the bounds.
    public let min: Vector
    /// The maximum coordinate of the bounds.
    public let max: Vector

    /// Creates a bounds with min and max coordinates.
    /// - Parameters:
    ///   - min: The minimum coordinate value.
    ///   - max: The maximum coordinate value.
    /// - Note: If the value for max is less than the value for min, the bounds is considered to be empty.
    public init(min: Vector, max: Vector) {
        self.min = min
        self.max = max
    }
}

extension Bounds: CustomDebugStringConvertible, CustomReflectable {
    public var debugDescription: String {
        self == .empty ? "Bounds.empty" : "Bounds(min: \(min.components), max: \(max.components))"
    }

    public var customMirror: Mirror {
        Mirror(self, children: [:], displayStyle: .struct)
    }
}

extension Bounds: Codable {
    private enum CodingKeys: CodingKey {
        case min, max
    }

    /// Creates a new vector by decoding from the given decoder.
    /// - Parameter decoder: The decoder to read data from.
    public init(from decoder: Decoder) throws {
        let min, max: Vector
        if var container = try? decoder.unkeyedContainer() {
            min = try Vector(from: &container)
            max = try Vector(from: &container)
        } else {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            min = try container.decode(Vector.self, forKey: .min)
            max = try container.decode(Vector.self, forKey: .max)
        }
        self.init(min: min, max: max)
    }

    /// Encodes this bounds into the given encoder.
    /// - Parameter encoder: The encoder to write data to.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.unkeyedContainer()
        try min.encode(to: &container)
        try max.encode(to: &container)
    }
}

public extension Bounds {
    /// An empty bounds.
    static let empty: Bounds = .init(
        min: .init(size: .infinity),
        max: .init(size: -.infinity)
    )

    /// Creates a bounds from two points.
    /// - Parameters:
    ///   - p0: The first point.
    ///   - p1: The second point.
    /// - Note: Unlike the `init(min:max:)` constructor, the order of the points doesn't matter.
    init(_ p0: Vector, _ p1: Vector) {
        self.min = Euclid.min(p0, p1)
        self.max = Euclid.max(p0, p1)
    }

    /// Creates a bounds from a ``Bounded`` object.
    /// - Parameter bounded: A bounded object.
    init(_ bounded: some Bounded) {
        self = bounded.bounds
    }

    /// Creates a bounds from a homogenous collection of ``Bounded`` objects.
    /// - Parameter bounded: A collection of bounded objects.
    init(_ bounded: some Collection<some Bounded>) {
        self = bounded.reduce(.empty) { $0.union($1.bounds) }
    }

    /// Creates a bounds from a heterogeneous collection of ``Bounded`` objects.
    /// - Parameter bounded: A collection of bounded objects.
    init(_ bounded: some Collection<any Bounded>) {
        self = bounded.reduce(.empty) { $0.union($1.bounds) }
    }

    /// Creates a bounds from a collection of points.
    /// - Parameter points: A collection of points that the bounds contains.
    init(_ points: some Collection<Vector>) {
        self = points.reduce(.empty) {
            Bounds(min: Euclid.min($0.min, $1), max: Euclid.max($0.max, $1))
        }
    }

    /// Creates a bounds from a collection of vertices.
    /// - Parameter points: A collection of points that the bounds contains.
    init(_ points: some Collection<Vertex>) {
        self = points.reduce(.empty) {
            Bounds(min: Euclid.min($0.min, $1.position), max: Euclid.max($0.max, $1.position))
        }
    }

    /// Creates a bounds from a collection of path points.
    /// - Parameter points: A collection of points that the bounds contains.
    init(_ points: some Collection<PathPoint>) {
        self = points.reduce(.empty) {
            Bounds(min: Euclid.min($0.min, $1.position), max: Euclid.max($0.max, $1.position))
        }
    }

    /// Creates a bounds from a collection of polygons.
    /// - Parameter polygons: A collection of polygons that the bounds contains.
    init(_ polygons: some Collection<Polygon>) {
        var min = Bounds.empty.min
        var max = Bounds.empty.max
        for polygon in polygons {
            for vertex in polygon.vertices {
                min = Euclid.min(min, vertex.position)
                max = Euclid.max(max, vertex.position)
            }
        }
        self.init(min: min, max: max)
    }

    /// Creates a bounds from a collection of bounds.
    /// - Parameter bounds: A collection of existing bounds that the bounds contains.
    init(_ bounds: some Collection<Bounds>) {
        self = bounds.reduce(.empty) { $0.union($1) }
    }

    /// Whether both corners have finite coordinates. The ``empty`` sentinel has infinite coordinates.
    var isFinite: Bool {
        min.isFinite && max.isFinite
    }

    /// Whether the bounds has an inverted axis or collapses to a single point.
    var isEmpty: Bool {
        size == .zero
    }

    /// The size of the bounds. The minimum returned size is zero, even if max < min.
    var size: Vector {
        hasNegativeVolume ? .zero : max - min
    }

    /// The center of the bounds. If the bounds is empty this will return the zero vector.
    var center: Vector {
        hasNegativeVolume ? .zero : min + size / 2
    }

    /// The points that make up the corners of the bounds.
    var corners: [Vector] {
        [
            min,
            [min.x, max.y, min.z],
            [max.x, max.y, min.z],
            [max.x, min.y, min.z],
            [min.x, min.y, max.z],
            [min.x, max.y, max.z],
            max,
            [max.x, min.y, max.z],
        ]
    }

    /// An unordered set of bounds edges.
    /// The direction of each edge is normalized relative to the origin to simplify edge-equality comparisons.
    var undirectedEdges: Set<LineSegment> {
        let corners = corners
        return [
            LineSegment(uncheckedUndirected: corners[0], corners[1]),
            LineSegment(uncheckedUndirected: corners[0], corners[3]),
            LineSegment(uncheckedUndirected: corners[0], corners[4]),
            LineSegment(uncheckedUndirected: corners[1], corners[2]),
            LineSegment(uncheckedUndirected: corners[1], corners[5]),
            LineSegment(uncheckedUndirected: corners[2], corners[3]),
            LineSegment(uncheckedUndirected: corners[6], corners[2]),
            LineSegment(uncheckedUndirected: corners[6], corners[5]),
            LineSegment(uncheckedUndirected: corners[6], corners[7]),
            LineSegment(uncheckedUndirected: corners[7], corners[3]),
            LineSegment(uncheckedUndirected: corners[7], corners[4]),
            LineSegment(uncheckedUndirected: corners[5], corners[4]),
        ]
    }

    /// Creates a new bounds that contains both the specified bounds and this one.
    /// Inverted bounds are ignored. Point bounds contribute their position.
    /// - Parameter other: The other bounds to be included.
    /// - Returns: The combined bounds.
    func union(_ other: Bounds) -> Bounds {
        if hasNegativeVolume {
            return other.hasNegativeVolume ? .empty : other
        } else if other.hasNegativeVolume {
            return self
        }
        return Bounds(
            min: Euclid.min(min, other.min),
            max: Euclid.max(max, other.max)
        )
    }

    /// Expands this bounds (if necessary) to contain the specified bounds.
    /// - Parameter other: The bounds to be included.
    mutating func formUnion(_ other: Bounds) {
        self = union(other)
    }

    /// Creates a new bounds representing the intersection between the specified bounds and this one.
    /// - Parameter other: The bounds with which to intersect.
    /// - Returns: The combined bounds, which may be empty if the bounds don't intersect.
    func intersection(_ other: Bounds) -> Bounds {
        Bounds(min: Euclid.max(min, other.min), max: Euclid.min(max, other.max))
    }

    /// Reduces the bounds to contain just the intersection of itself and the specified bounds.
    /// - Parameter other: The bounds with which to intersect.
    mutating func formIntersection(_ other: Bounds) {
        self = intersection(other)
    }

    /// Returns a Boolean value that indicates whether the two bounds intersect.
    /// - Parameter other: The bounds to compare.
    /// - Returns: `true` if the bounds intersect, and `false` otherwise.
    func intersects(_ other: Bounds) -> Bool {
        !(
            other.max.x + epsilon < min.x || other.min.x > max.x + epsilon ||
                other.max.y + epsilon < min.y || other.min.y > max.y + epsilon ||
                other.max.z + epsilon < min.z || other.min.z > max.z + epsilon
        )
    }

    /// Returns a Boolean value that indicates whether the specified bounds is fully contained by the receiver.
    /// - Parameter other: The bounds to compare.
    /// - Returns: `true` if the specified bounds is fully inside the receiver, and `false` otherwise.
    func contains(_ other: Bounds) -> Bool {
        min.x <= other.min.x + epsilon && max.x >= other.max.x - epsilon &&
            min.y <= other.min.y + epsilon && max.y >= other.max.y - epsilon &&
            min.z <= other.min.z + epsilon && max.z >= other.max.z - epsilon
    }

    /// Creates a new bounds representing the Minkowski sum of the specified bounds and this one.
    /// - Parameter other: The bounds with which to form the Minkowski sum.
    /// - Returns: The combined bounds.
    func minkowskiSum(with other: Bounds) -> Bounds {
        if isEmpty {
            other
        } else if other.isEmpty {
            self
        } else {
            .init(min: min + other.min, max: max + other.max)
        }
    }

    /// Expands the bounds to the Minkowski sum of the specified bounds and this one.
    /// - Parameter other: The bounds with which to form the Minkowski sum.
    mutating func formMinkowskiSum(with other: Bounds) {
        self = minkowskiSum(with: other)
    }

    /// Returns a new bounds inset by the specified distance.
    /// - Parameter distance: The distance to inset the bounds by. Use negative values to expand the bounds.
    /// - Returns: The inset bounds.
    func inset(by distance: Vector) -> Bounds {
        Bounds(min: min + distance, max: max - distance)
    }

    /// Returns a new bounds inset by the specified amount.
    /// - Parameter distance: The amount to inset the bounds by. Use a negative value to expand the bounds.
    /// - Returns: The inset bounds.
    func inset(by distance: Double) -> Bounds {
        inset(by: Vector(size: distance))
    }
}

extension Bounds {
    /// A Boolean value that indicates the bounds has a negative volume.
    var hasNegativeVolume: Bool {
        max.x < min.x || max.y < min.y || max.z < min.z
    }

    /// Planes representing the edges of the bounds.
    /// If the bounds is empty this will return an empty array.
    var edgePlanes: [Plane] {
        isEmpty ? [] : [
            Plane(unchecked: -.unitX, pointOnPlane: min),
            Plane(unchecked: -.unitY, pointOnPlane: min),
            Plane(unchecked: -.unitZ, pointOnPlane: min),
            Plane(unchecked: .unitX, pointOnPlane: max),
            Plane(unchecked: .unitY, pointOnPlane: max),
            Plane(unchecked: .unitZ, pointOnPlane: max),
        ]
    }
}
