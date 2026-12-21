//
//  PointComparable.swift
//  Euclid
//
//  Created by Nick Lockwood on 21/04/2025.
//  Copyright © 2025 Nick Lockwood. All rights reserved.
//

/// Protocol for point-comparable types.
public protocol PointComparable {
    /// Returns the nearest point on the receiver to the specified point.
    /// - Parameter point: The point to compare with.
    /// - Returns: The nearest point on the receiver to the specified point.
    func nearestPoint(to point: Vector) -> Vector

    /// Returns the distance between the receiver and the specified point.
    /// - Parameter point: The point to compare with.
    /// - Returns: The distance between the receiver and the point. The value is always positive
    ///   if the receiver is not touching the point, or zero if it touches or intersects the point.
    func distance(from point: Vector) -> Double

    /// Returns a true if the point touches or intersects the receiver.
    /// - Parameter point: The point to compare with.
    /// - Returns: `true` if the point and receiver intersect, and `false` otherwise.
    func intersects(_ point: Vector) -> Bool
}

public extension PointComparable {
    func distance(from point: Vector) -> Double {
        nearestPoint(to: point).distance(from: point)
    }

    func intersects(_ point: Vector) -> Bool {
        nearestPoint(to: point).isApproximatelyEqual(to: point)
    }

    /// Returns the nearest point if it intersects the receiver.
    /// - Parameter point: The point to compare with.
    /// - Returns: The nearest point on the receiver that touches the point, or `nil` otherwise.
    func intersection(with point: Vector) -> Vector? {
        intersects(point) ? point : nil
    }
}

extension Bounds: PointComparable {
    public func nearestPoint(to point: Vector) -> Vector {
        hasNegativeVolume ? min : point.clamped(to: min ... max)
    }

    public func intersects(_ point: Vector) -> Bool {
        hasNegativeVolume ? false : (min ... max).contains(point)
    }
}

extension Vector: PointComparable {
    public func nearestPoint(to _: Vector) -> Vector {
        self
    }

    public func distance(from point: Vector) -> Double {
        (self - point).length
    }

    public func intersects(_ point: Vector) -> Bool {
        isApproximatelyEqual(to: point)
    }
}

extension Vertex: PointComparable {
    public func nearestPoint(to _: Vector) -> Vector {
        position
    }

    public func intersects(_ point: Vector) -> Bool {
        position.isApproximatelyEqual(to: point)
    }
}

extension PathPoint: PointComparable {
    public func nearestPoint(to _: Vector) -> Vector {
        position
    }

    public func intersects(_ point: Vector) -> Bool {
        position.isApproximatelyEqual(to: point)
    }
}

extension Line: PointComparable {
    public func nearestPoint(to point: Vector) -> Vector {
        origin + direction * (point - origin).dot(direction)
    }

    public func distance(from point: Vector) -> Double {
        direction.cross(point - origin).length
    }
}

extension LineSegment: PointComparable {
    public func nearestPoint(to point: Vector) -> Vector {
        let (length, direction) = lengthAndDirection
        switch (point - start).dot(direction) {
        case ..<0: return start
        case length...: return end
        case let distance: return start + direction * distance
        }
    }

    public func intersects(_ point: Vector) -> Bool {
        intersects(point, includingEndpoints: true)
    }
}

extension Plane: PointComparable {
    public func nearestPoint(to point: Vector) -> Vector {
        point - normal * point.signedDistance(from: self)
    }

    public func distance(from point: Vector) -> Double {
        abs(point.signedDistance(from: self))
    }

    public func intersects(_ point: Vector) -> Bool {
        point.intersects(self)
    }
}

extension Polygon: PointComparable {
    public func nearestPoint(to point: Vector) -> Vector {
        let projection = plane.nearestPoint(to: point)
        return nearestCoplanarPoint(to: projection)
    }

    public func distance(from point: Vector) -> Double {
        let distance = point.signedDistance(from: plane)
        if intersectsCoplanarPoint(point - plane.normal * distance) {
            return abs(distance)
        }
        // TODO: can we use a shortcut to exit early?
        // e.g. if nearer to edge than vertex, must be closest point
        return orderedEdges.distance(from: point)
    }

    public func intersects(_ point: Vector) -> Bool {
        bounds.inset(by: -epsilon).intersects(point) && plane.intersects(point) ?
            intersectsCoplanarPoint(point) : false
    }
}

extension Mesh: PointComparable {
    public func nearestPoint(to point: Vector) -> Vector {
        nearestPoint(to: point, isCancelled: { false })
    }

    /// Returns the nearest point on the mesh to the specified point.
    /// - Parameters:
    ///   - point: The point to compare with.
    ///   - isCancelled: A closure that returns `true` when the operation should stop.
    /// - Returns: The nearest point on the mesh, or the best partial result if cancelled.
    public func nearestPoint(to point: Vector, isCancelled: CancellationHandler) -> Vector {
        if isPlanar {
            return polygons.nearestPoint(to: point, isCancelled: isCancelled)
        }
        guard isKnownConvex else {
            return bsp(isCancelled: isCancelled).nearestPoint(to: point, isCancelled: isCancelled)
        }
        var result = point
        var shortest = Double.infinity
        var outside = false
        for (index, polygon) in polygons.enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                return result
            }
            switch point.compare(with: polygon.plane) {
            case .front:
                outside = true
                fallthrough
            case .coplanar, .spanning:
                let nearest = polygon.nearestPoint(to: point)
                let distance = nearest.distance(from: point)
                if distance < shortest {
                    if distance < epsilon {
                        return point
                    }
                    shortest = distance
                    result = nearest
                }
            case .back:
                break
            }
        }
        return outside ? result : point
    }

    public func distance(from point: Vector) -> Double {
        self == .empty ? .infinity : (nearestPoint(to: point) - point).length
    }

    public func intersects(_ point: Vector) -> Bool {
        intersects(point, isCancelled: { false })
    }

    /// Returns whether the specified point intersects the mesh.
    /// - Parameters:
    ///   - point: The point to test for intersection with the mesh.
    ///   - isCancelled: A closure that returns `true` when the operation should stop.
    /// - Returns: `true` if the point intersects the mesh, or `false` otherwise.
    public func intersects(_ point: Vector, isCancelled: CancellationHandler) -> Bool {
        if !bounds.intersects(point) {
            return false
        }
        guard isKnownConvex else {
            return bsp(isCancelled: isCancelled).intersects(point, isCancelled: isCancelled)
        }
        var coplanar = false
        for (index, polygon) in polygons.enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                return false
            }
            switch point.compare(with: polygon.plane) {
            case .coplanar, .spanning:
                if polygon.intersects(point) { return true }
                coplanar = true
            case .front:
                return false
            case .back:
                break
            }
        }
        return !coplanar
    }
}

extension Collection where Element: PointComparable {
    func nearestPoint(to point: Vector) -> Vector {
        reduce((distance: Double.infinity, nearest: Vector.zero)) {
            let nearest = $1.nearestPoint(to: point)
            let distance = point.distance(from: nearest)
            return distance < $0.distance ? (distance, nearest) : $0
        }.nearest
    }

    func distance(from point: Vector) -> Double {
        reduce(.infinity) { Swift.min($0, $1.distance(from: point)) }
    }
}

extension Collection<Polygon> {
    /// Returns the nearest point on the polygons while polling for cancellation.
    func nearestPoint(to point: Vector, isCancelled: Euclid.CancellationHandler) -> Vector {
        var result = point
        var shortest = Double.infinity
        for (index, polygon) in enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                break
            }
            let nearest = polygon.nearestPoint(to: point)
            let distance = point.distance(from: nearest)
            if distance < shortest {
                shortest = distance
                result = nearest
            }
        }
        return result
    }

    /// Returns whether any polygon intersects the point while polling for cancellation.
    func intersects(_ point: Vector, isCancelled: Euclid.CancellationHandler) -> Bool {
        for (index, polygon) in enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                return false
            }
            if polygon.intersects(point) {
                return true
            }
        }
        return false
    }
}
