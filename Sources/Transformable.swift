//
//  Transformable.swift
//  Euclid
//
//  Created by Nick Lockwood on 16/05/2025.
//  Copyright © 2025 Nick Lockwood. All rights reserved.
//

/// Protocol for transformable types.
public protocol Transformable {
    /// Returns a rotated copy of the value.
    /// - Parameter rotation: A rotation to apply to the value.
    func rotated(by rotation: Rotation) -> Self

    /// Returns a translated copy of the value.
    /// - Parameter distance: An offset vector to apply to the value.
    func translated(by distance: Vector) -> Self

    /// Returns a scaled copy of the value.
    /// - Parameter scale: A vector scale factor to apply to the value.
    func scaled(by scale: Vector) -> Self

    /// Returns a scaled copy of the value.
    /// - Parameter factor: A uniform scale factor to apply to the value.
    func scaled(by factor: Double) -> Self

    /// Returns a transformed copy of the value.
    /// - Parameter transform: A transform to apply to the value.
    func transformed(by transform: Transform) -> Self
}

public extension Transformable {
    func transformed(by transform: Transform) -> Self {
        scaled(by: transform.scale)
            .rotated(by: transform.rotation)
            .translated(by: transform.translation)
    }

    /// Rotate the value in place.
    /// - Parameter rotation: A rotation to apply to the value.
    mutating func rotate(by rotation: Rotation) {
        self = rotated(by: rotation)
    }

    /// Translate the value in place.
    /// - Parameter distance: A translation to apply to the value.
    mutating func translate(by distance: Vector) {
        self = translated(by: distance)
    }

    /// Scale the value in place.
    /// - Parameter scale: A vector scale factor to apply to the value.
    mutating func scale(by scale: Vector) {
        self = scaled(by: scale)
    }

    /// Scale the value in place.
    /// - Parameter factor: A uniform scale factor to apply to the value.
    mutating func scale(by factor: Double) {
        self = scaled(by: factor)
    }

    /// Transform the value in place.
    /// - Parameter transform: A transform to apply to the value.
    mutating func transform(by transform: Transform) {
        self = transformed(by: transform)
    }

    /// Returns a transformed copy of the value.
    static func * (lhs: Self, rhs: Transform) -> Self {
        lhs.transformed(by: rhs)
    }

    /// Transform the value in place.
    static func *= (lhs: inout Self, rhs: Transform) {
        lhs.transform(by: rhs)
    }
}

extension Transform: Transformable {
    public func rotated(by rotation: Rotation) -> Transform {
        Transform(
            scale: scale,
            rotation: self.rotation * rotation,
            translation: translation
        )
    }

    public func translated(by distance: Vector) -> Transform {
        Transform(
            scale: scale,
            rotation: rotation,
            translation: translation + distance.scaled(by: scale).rotated(by: rotation)
        )
    }

    public func scaled(by scale: Vector) -> Transform {
        Transform(
            scale: self.scale.scaled(by: scale),
            rotation: rotation,
            translation: translation
        )
    }

    public func scaled(by factor: Double) -> Transform {
        Transform(
            scale: scale * factor,
            rotation: rotation,
            translation: translation
        )
    }

    public func transformed(by transform: Transform) -> Transform {
        transform
            .translated(by: translation)
            .scaled(by: scale)
            .rotated(by: rotation)
    }
}

extension Mesh: Transformable {
    public func translated(by distance: Vector) -> Mesh {
        distance.isZero ? self : Mesh(
            unchecked: polygons.translated(by: distance),
            bounds: bounds.translated(by: distance).quantized,
            bsp: nil, // TODO: Make BSP transformable
            isConvex: isKnownConvex,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    public func rotated(by rotation: Rotation) -> Mesh {
        rotation.isIdentity ? self : Mesh(
            unchecked: polygons.rotated(by: rotation),
            bounds: nil,
            bsp: nil, // TODO: Make BSP transformable
            isConvex: isKnownConvex,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    public func scaled(by scale: Vector) -> Mesh {
        scale.isUniform ? scaled(by: scale.x) : applying(scale: scale)
    }

    public func scaled(by factor: Double) -> Mesh {
        factor.isApproximatelyEqual(to: 1) ? self : applying(scale: .init(size: factor))
    }

    /// Returns a transformed copy of the mesh.
    /// - Parameter transform: A transform to apply to the mesh.
    public func transformed(by transform: Transform) -> Mesh {
        transform.isIdentity ? self : applying(
            scale: transform.scale,
            rotation: transform.rotation,
            translation: transform.translation
        )
    }
}

private extension Mesh {
    func applying(scale: Vector, rotation: Rotation = .identity, translation: Vector = .zero) -> Mesh {
        let isUniform = scale.isUniform
        let scale = (isUniform ? Vector(size: scale.x) : scale).clampedToScaleLimit()
        let skipScale = isUniform && scale.x.isApproximatelyEqual(to: 1)
        let (scaled, repaired) = skipScale ? (polygons, false) :
            polygons.scaledPreservingPlanarity(by: scale, isUniform: isUniform)
        let polygons = scaled.rotated(by: rotation).translated(by: translation)
        var transformedBounds: Bounds?
        if rotation.isIdentity, !repaired {
            // Match vertex rounding after each step so touching faces share exact bounds.
            let scaledBounds = skipScale ? bounds : bounds.scaled(by: scale).quantized
            transformedBounds = translation.isZero ? scaledBounds : scaledBounds.translated(by: translation).quantized
        }
        return Mesh(
            unchecked: polygons,
            bounds: transformedBounds,
            bsp: nil, // TODO: Make BSP transformable
            isConvex: !repaired && isKnownConvex,
            isWatertight: repaired ? nil : watertightIfSet,
            isPlanar: repaired ? nil : planarIfSet,
            submeshes: repaired ? nil : submeshesIfEmpty
        )
    }
}

private extension Bounds {
    var quantized: Bounds {
        Bounds(min: min._quantized(), max: max._quantized())
    }
}

private extension [Polygon] {
    func scaledPreservingPlanarity(by scale: Vector, isUniform: Bool) -> (polygons: [Polygon], repaired: Bool) {
        let flip = isFlippedScale(scale)
        let inverse = Vector(1 / scale.x, 1 / scale.y, 1 / scale.z)
        var result = [Polygon]()
        result.reserveCapacity(count)
        var repaired = false
        for polygon in self {
            let scaled = isUniform ? polygon.vertices.scaled(by: scale.x) : polygon.vertices.scaled(by: scale)
            let vertices = flip ? scaled.reversed() : scaled
            let normal = isUniform ? (flip ? -polygon.plane.normal : polygon.plane.normal) :
                polygon.plane.normal.scaled(by: inverse).normalized()
            let plane = Plane(unchecked: normal, pointOnPlane: vertices.centroid)
            // Scaling can amplify small deviations from the original face plane.
            if !vertices.allSatisfy(plane.intersects) {
                repaired = true
                result += .init(vertices, material: polygon.material) { false }
                continue
            }
            result.append(Polygon(
                unchecked: vertices,
                plane: plane,
                isConvex: polygon.isConvex,
                sanitizeNormals: false,
                material: polygon.material
            ))
        }
        return (result, repaired)
    }
}

extension Polygon: Transformable {
    public func translated(by distance: Vector) -> Polygon {
        distance.isZero ? self : Polygon(
            unchecked: vertices.translated(by: distance),
            normal: plane.normal,
            isConvex: isConvex,
            sanitizeNormals: false,
            material: material
        )
    }

    public func rotated(by rotation: Rotation) -> Polygon {
        rotation.isIdentity ? self : Polygon(
            unchecked: vertices.rotated(by: rotation),
            normal: plane.normal.rotated(by: rotation),
            isConvex: isConvex,
            sanitizeNormals: false,
            material: material
        )
    }

    public func scaled(by scale: Vector) -> Polygon {
        if scale.isUniform {
            // optimization - avoids scaling normals
            return scaled(by: scale.x)
        }
        let scale = scale.clampedToScaleLimit()
        let vertices = vertices.scaled(by: scale)
        let vn = Vector(1 / scale.x, 1 / scale.y, 1 / scale.z)
        return Polygon(
            unchecked: isFlippedScale(scale) ? vertices.reversed() : vertices,
            normal: plane.normal.scaled(by: vn).normalized(),
            isConvex: isConvex,
            sanitizeNormals: false,
            material: material
        )
    }

    public func scaled(by factor: Double) -> Polygon {
        if factor.isApproximatelyEqual(to: 1) {
            return self
        }
        let factor = factor.clampedToScaleLimit()
        let vertices = vertices.scaled(by: factor)
        return Polygon(
            unchecked: factor < 0 ? vertices.reversed() : vertices,
            normal: factor < 0 ? -plane.normal : plane.normal,
            isConvex: isConvex,
            sanitizeNormals: false,
            material: material
        )
    }
}

extension Line: Transformable {
    public func translated(by distance: Vector) -> Self {
        .init(unchecked: origin.translated(by: distance), direction: direction)
    }

    public func rotated(by rotation: Rotation) -> Self {
        .init(unchecked: origin.rotated(by: rotation), direction: direction.rotated(by: rotation))
    }

    public func scaled(by scale: Vector) -> Self {
        .init(unchecked: origin.scaled(by: scale), direction: direction.scaled(by: scale).normalized())
    }

    public func scaled(by factor: Double) -> Self {
        .init(unchecked: origin.scaled(by: factor), direction: factor < 0 ? -direction : direction)
    }
}

extension LineSegment: Transformable {
    public func translated(by distance: Vector) -> Self {
        .init(unchecked: start.translated(by: distance), end.translated(by: distance))
    }

    public func rotated(by rotation: Rotation) -> Self {
        .init(unchecked: start.rotated(by: rotation), end.rotated(by: rotation))
    }

    public func scaled(by scale: Vector) -> Self {
        .init(unchecked: start.scaled(by: scale), end.scaled(by: scale))
    }

    public func scaled(by factor: Double) -> Self {
        .init(unchecked: start.scaled(by: factor), end.scaled(by: factor))
    }
}

extension Vertex: Transformable {
    public func translated(by distance: Vector) -> Vertex {
        Vertex(unchecked: position + distance, normal, texcoord, color)
    }

    public func rotated(by rotation: Rotation) -> Vertex {
        Vertex(
            unchecked: position.rotated(by: rotation),
            normal.rotated(by: rotation),
            texcoord,
            color
        )
    }

    public func scaled(by scale: Vector) -> Vertex {
        let vn = Vector(1 / scale.x, 1 / scale.y, 1 / scale.z)
        return Vertex(
            unchecked: position.scaled(by: scale),
            normal.scaled(by: vn).normalized(),
            texcoord,
            color
        )
    }

    public func scaled(by factor: Double) -> Vertex {
        Vertex(
            unchecked: position * factor,
            factor < 0 ? -normal : normal,
            texcoord,
            color
        )
    }
}

extension Vector: Transformable {
    public func translated(by distance: Vector) -> Vector {
        self + distance
    }

    public func rotated(by rotation: Rotation) -> Vector {
        rotation.rotate(self)
    }

    public func scaled(by scale: Vector) -> Vector {
        [x * scale.x, y * scale.y, z * scale.z]
    }

    public func scaled(by factor: Double) -> Vector {
        self * factor
    }
}

extension PathPoint: Transformable {
    public func translated(by distance: Vector) -> PathPoint {
        withPosition(position + distance)
    }

    public func rotated(by rotation: Rotation) -> PathPoint {
        withPosition(position.rotated(by: rotation))
    }

    public func scaled(by scale: Vector) -> PathPoint {
        withPosition(position.scaled(by: scale))
    }

    public func scaled(by factor: Double) -> PathPoint {
        withPosition(position * factor)
    }

    public func transformed(by transform: Transform) -> PathPoint {
        withPosition(position.transformed(by: transform))
    }
}

extension Path: Transformable {
    public func translated(by distance: Vector) -> Path {
        distance.isZero ? self : mapPoints(
            unchecked: { $0.translated(by: distance) },
            plane: plane?.translated(by: distance)
        )
    }

    public func rotated(by rotation: Rotation) -> Path {
        rotation.isIdentity ? self : mapPoints(
            unchecked: { $0.rotated(by: rotation) },
            plane: plane?.rotated(by: rotation)
        )
    }

    public func scaled(by scale: Vector) -> Path {
        if scale.isUniform {
            return scaled(by: scale.x)
        }
        let scale = scale.clampedToScaleLimit()
        var plane = plane
        if isFlippedScale(scale) {
            let subpaths = subpaths
            if subpaths.count > 1 {
                return Path(subpaths: subpaths.scaled(by: scale), windingRule: windingRule)
            }
            plane = plane?.inverted()
        }
        let scaledPlane = plane?.scaled(by: scale)
        return mapPoints(unchecked: { $0.scaled(by: scale) }, plane: scaledPlane)
    }

    public func scaled(by factor: Double) -> Path {
        let factor = factor.clampedToScaleLimit()
        guard !factor.isApproximatelyEqual(to: 1) else {
            return self
        }
        let plane = plane?.scaled(by: factor)
        return mapPoints(unchecked: { $0.scaled(by: factor) }, plane: plane)
    }
}

extension Plane: Transformable {
    public func translated(by distance: Vector) -> Plane {
        distance.isZero ? self : Plane(unchecked: normal, pointOnPlane: normal * w + distance)
    }

    public func rotated(by rotation: Rotation) -> Plane {
        rotation.isIdentity ? self : Plane(unchecked: normal.rotated(by: rotation), w: w)
    }

    public func scaled(by scale: Vector) -> Plane {
        if scale.isUniform {
            return scaled(by: scale.x)
        }
        let scale = scale.clampedToScaleLimit()
        let p = (normal * w).scaled(by: scale)
        let vn = Vector(1 / scale.x, 1 / scale.y, 1 / scale.z)
        return Plane(unchecked: normal.scaled(by: vn).normalized(), pointOnPlane: p)
    }

    public func scaled(by factor: Double) -> Plane {
        factor.isApproximatelyEqual(to: 1) ? self : Plane(
            unchecked: normal,
            w: w * factor.clampedToScaleLimit()
        )
    }
}

extension Bounds: Transformable {
    public func translated(by distance: Vector) -> Bounds {
        Bounds(min: min + distance, max: max + distance)
    }

    /// Returns a rotated copy of the bounds.
    /// - Parameter rotation: A rotation to apply to the bounds.
    /// - Note: Because a bounds must be axially-aligned, rotating by an angle that is not a multiple of
    ///   90 degrees will result in the bounds being increased in size. Rotating it back again will not reduce
    ///   the size, so this is a potentially irreversible operation. In general, after rotating a shape it is better
    ///   to recalculate the bounds rather than trying to rotate the previous bounds.
    public func rotated(by rotation: Rotation) -> Bounds {
        hasNegativeVolume ? self : Bounds(corners.rotated(by: rotation))
    }

    public func scaled(by scale: Vector) -> Bounds {
        let scale = scale.clampedToScaleLimit()
        return hasNegativeVolume ? self : Bounds(min.scaled(by: scale), max.scaled(by: scale))
    }

    public func scaled(by factor: Double) -> Bounds {
        let factor = factor.clampedToScaleLimit()
        return hasNegativeVolume ? self : Bounds(min * factor, max * factor)
    }
}

extension Array: Transformable where Element: Transformable {
    public func translated(by distance: Vector) -> [Element] {
        distance.isZero ? self : map { $0.translated(by: distance) }
    }

    public func rotated(by rotation: Rotation) -> [Element] {
        rotation.isIdentity ? self : map { $0.rotated(by: rotation) }
    }

    public func scaled(by scale: Vector) -> [Element] {
        scale.isUniform ? scaled(by: scale.x) : map { $0.scaled(by: scale) }
    }

    public func scaled(by factor: Double) -> [Element] {
        factor.isApproximatelyEqual(to: 1) ? self : map { $0.scaled(by: factor) }
    }

    public func transformed(by transform: Transform) -> [Element] {
        if transform.isIdentity {
            return self
        } else if transform.scale.isOne {
            if transform.rotation.isIdentity {
                return translated(by: transform.translation)
            } else if transform.translation.isZero {
                return rotated(by: transform.rotation)
            }
        } else if transform.rotation.isIdentity, transform.translation.isZero {
            return scaled(by: transform.scale)
        }
        return map { $0.transformed(by: transform) }
    }
}
