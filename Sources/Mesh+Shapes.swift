//
//  Mesh+Shapes.swift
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

// MARK: 3D shapes

public extension Mesh {
    /// Alignment mode to use when extruding along a path.
    typealias Alignment = Path.Alignment

    /// The face generation policy for Euclid to use when creating a mesh.
    enum Faces: String, CaseIterable, Hashable, Sendable {
        /// The default face generation behavior. Context-dependent.
        case `default`
        /// Generate front faces.
        case front
        /// Generate back faces.
        case back
        /// Generate both the front and back faces.
        case frontAndBack
    }

    /// The texture wrapping mode to use when generating a mesh.
    enum WrapMode: String, CaseIterable, Hashable, Sendable {
        /// The default wrap behavior. Context-dependent.
        case `default`
        /// Texture is shrink-wrapped.
        case shrink
        /// Texture is tube-wrapped.
        case tube
        /// Texture is box-wrapped.
        case box
        /// Do not generate texture coordinates.
        case none
    }

    /// Creates an axis-aligned cuboidal mesh.
    /// - Parameters:
    ///   - center: The center point of the mesh.
    ///   - size: The size of the cuboid mesh.
    ///   - faces: The direction of the generated polygon faces.
    ///   - wrapMode: The way that texture coordinates are calculated for the cube.
    ///   - material: The optional material for the mesh.
    static func cube(
        center: Vector = .zero,
        size: Vector,
        faces: Faces = .default,
        wrapMode: WrapMode = .default,
        material: Material? = nil
    ) -> Mesh {
        let coordinates: [(indices: [Int], normal: Vector)] = [
            ([5, 1, 3, 7], .unitX),
            ([0, 4, 6, 2], -.unitX),
            ([6, 7, 3, 2], .unitY),
            ([0, 1, 5, 4], -.unitY),
            ([4, 5, 7, 6], .unitZ),
            ([1, 0, 2, 3], -.unitZ),
        ]
        let polygons: [Polygon] = coordinates.map { indices, normal in
            Polygon(
                unchecked: indices.enumerated().map { index, i in
                    let pos = center + Vector(
                        i & 1 > 0 ? 0.5 : -0.5,
                        i & 2 > 0 ? 0.5 : -0.5,
                        i & 4 > 0 ? 0.5 : -0.5
                    ).scaled(by: size)
                    let texcoord: Vector = switch wrapMode {
                    case .default, .box:
                        [
                            (1 ... 2).contains(index) ? 1 : 0,
                            (0 ... 1).contains(index) ? 1 : 0,
                        ]
                    case .shrink, .tube, .none:
                        .zero
                    }
                    return Vertex(unchecked: pos, normal, texcoord, nil)
                },
                normal: normal,
                isConvex: true,
                sanitizeNormals: false,
                material: material
            )
        }
        let halfSize = size / 2
        let bounds = Bounds(
            min: center - halfSize,
            max: center + halfSize
        )
        let mesh = switch faces {
        case .front, .default:
            Mesh(
                unchecked: polygons,
                bounds: bounds,
                bsp: nil,
                isConvex: true,
                isWatertight: true,
                isPlanar: false,
                submeshes: []
            )
        case .back:
            Mesh(
                unchecked: polygons.inverted(),
                bounds: bounds,
                bsp: nil,
                isConvex: false,
                isWatertight: true,
                isPlanar: false,
                submeshes: []
            )
        case .frontAndBack:
            Mesh(
                unchecked: polygons + polygons.inverted(),
                bounds: bounds,
                bsp: nil,
                isConvex: false,
                isWatertight: true,
                isPlanar: false,
                submeshes: []
            )
        }
        switch wrapMode {
        case .default, .box, .none:
            return mesh
        case .shrink:
            return mesh.sphereMapped()
        case .tube:
            return mesh.cylinderMapped()
        }
    }

    /// Creates an axis-aligned cubical mesh.
    /// - Parameters:
    ///   - center: The center point of the mesh.
    ///   - size: The size of the mesh.
    ///   - faces: The direction of the generated polygon faces.
    ///   - wrapMode: The way that texture coordinates are calculated for the cube.
    ///   - material: The optional material for the mesh.
    static func cube(
        center: Vector = .zero,
        size: Double = 1,
        faces: Faces = .default,
        wrapMode: WrapMode = .default,
        material: Material? = nil
    ) -> Mesh {
        cube(center: center, size: Vector(size: size), faces: faces, wrapMode: wrapMode, material: material)
    }

    /// Creates an icosahedron.
    /// - Parameters:
    ///   - radius: The radius of the icosahedron.
    ///   - faces: The direction the polygon faces.
    ///   - wrapMode: The mode in which texture coordinates are wrapped around the mesh.
    ///   - material: The optional material for the mesh.
    static func icosahedron(
        radius: Double = 0.5,
        faces: Faces = .default,
        wrapMode: WrapMode = .default,
        material: Material? = nil
    ) -> Mesh {
        let t = 1 + sqrt(2) / 2
        let coordinates: [Vector] = [
            .init(-1, t, 0),
            .init(1, t, 0),
            .init(-1, -t, 0),
            .init(1, -t, 0),

            .init(0, -1, t),
            .init(0, 1, t),
            .init(0, -1, -t),
            .init(0, 1, -t),

            .init(t, 0, -1),
            .init(t, 0, 1),
            .init(-t, 0, -1),
            .init(-t, 0, 1),
        ]
        let transform = Transform(scale: radius / sqrt(t * t + 1), rotation: .pitch(.atan(t)))
        let v = coordinates.map { Vertex($0.transformed(by: transform)) }
        func triangle(_ a: Vertex, _ b: Vertex, _ c: Vertex) -> Polygon {
            Polygon(
                unchecked: [a, b, c],
                plane: nil,
                isConvex: true,
                sanitizeNormals: true,
                material: material
            )
        }
        let triangles = [
            // 5 faces around point 0
            triangle(v[0], v[11], v[5]),
            triangle(v[0], v[5], v[1]),
            triangle(v[0], v[1], v[7]),
            triangle(v[0], v[7], v[10]),
            triangle(v[0], v[10], v[11]),

            // 5 adjacent faces
            triangle(v[1], v[5], v[9]),
            triangle(v[5], v[11], v[4]),
            triangle(v[11], v[10], v[2]),
            triangle(v[10], v[7], v[6]),
            triangle(v[7], v[1], v[8]),

            // 5 faces around point 3
            triangle(v[3], v[9], v[4]),
            triangle(v[3], v[4], v[2]),
            triangle(v[3], v[2], v[6]),
            triangle(v[3], v[6], v[8]),
            triangle(v[3], v[8], v[9]),

            // 5 adjacent faces
            triangle(v[4], v[9], v[5]),
            triangle(v[2], v[4], v[11]),
            triangle(v[6], v[2], v[10]),
            triangle(v[8], v[6], v[7]),
            triangle(v[9], v[8], v[1]),
        ]
        let mesh: Mesh
        let bounds = Bounds(triangles)
        switch faces {
        case .front, .default:
            mesh = Mesh(
                unchecked: triangles,
                bounds: bounds,
                bsp: nil,
                isConvex: true,
                isWatertight: true,
                isPlanar: false,
                submeshes: []
            )
        case .back:
            mesh = Mesh(
                unchecked: triangles.inverted(),
                bounds: bounds,
                bsp: nil,
                isConvex: false,
                isWatertight: true,
                isPlanar: false,
                submeshes: []
            )
        case .frontAndBack:
            mesh = Mesh(
                unchecked: triangles + triangles.inverted(),
                bounds: bounds,
                bsp: nil,
                isConvex: false,
                isWatertight: true,
                isPlanar: false,
                submeshes: []
            )
        }
        switch wrapMode {
        case .default, .shrink:
            return mesh.sphereMapped()
        case .tube:
            return mesh.cylinderMapped()
        case .box:
            return mesh.cubeMapped()
        case .none:
            return mesh
        }
    }

    /// Creates a sphere by subdividing an icosahedron.
    /// - Parameters:
    ///   - radius: The radius of the icosphere.
    ///   - subdivisions: The number of times to subdivide (each iteration quadruples the triangle count).
    ///   - faces: The direction the polygon faces.
    ///   - wrapMode: The mode in which texture coordinates are wrapped around the mesh.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func icosphere(
        radius: Double = 0.5,
        subdivisions: Int = 2,
        faces: Faces = .default,
        wrapMode: WrapMode = .default,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let icosahedron = icosahedron(
            radius: 1,
            faces: faces,
            wrapMode: .none,
            material: material
        )
        var triangles = icosahedron.polygons
        for _ in 0 ..< subdivisions {
            guard !isCancelled() else { return .empty }
            triangles = triangles.subdivide()
        }
        triangles = triangles.mapVertices {
            let direction = $0.position.normalized()
            return $0.withPosition(direction * radius).withNormal(direction)
        }
        let mesh = Mesh(
            unchecked: triangles,
            bounds: Bounds(min: .init(size: -radius), max: .init(size: radius)),
            bsp: nil,
            isConvex: true,
            isWatertight: true,
            isPlanar: false,
            submeshes: []
        )
        switch wrapMode {
        case .default, .shrink:
            return mesh.sphereMapped()
        case .tube:
            return mesh.cylinderMapped()
        case .box:
            return mesh.cubeMapped()
        case .none:
            return mesh
        }
    }

    /// Creates a spherical mesh.
    /// - Parameters:
    ///   - radius: The radius of the sphere.
    ///   - slices: The number of vertical slices that make up the sphere.
    ///   - stacks: The number of horizontal stacks that make up the sphere.
    ///   - poleDetail: Optionally add extra detail around poles to prevent texture warping
    ///   - faces: The direction the polygon faces.
    ///   - wrapMode: The way that texture coordinates are calculated for the sphere.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func sphere(
        radius: Double = 0.5,
        slices: Int = 16,
        stacks: Int? = nil,
        poleDetail: Int = 0,
        faces: Faces = .default,
        wrapMode: WrapMode = .default,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let stacks = max(2, stacks ?? (slices / 2))
        return lathe(
            unchecked: .arc(radius: radius, segments: stacks, isCancelled: isCancelled),
            slices: slices,
            poleDetail: poleDetail,
            addDetailForFlatPoles: false,
            faces: faces,
            wrapMode: wrapMode,
            material: material,
            isConvex: true,
            isWatertight: true,
            isCancelled: isCancelled
        )
    }

    /// Creates a cylindrical mesh.
    /// - Parameters:
    ///   - radius: The radius of the cylinder.
    ///   - height: The height of the cylinder.
    ///   - slices: The number of vertical slices that make up the cylinder.
    ///   - poleDetail: Optionally add extra detail around poles to prevent texture warping.
    ///   - faces: The direction of the generated polygon faces.
    ///   - wrapMode: The way that texture coordinates are calculated for the cylinder.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func cylinder(
        radius: Double = 0.5,
        height: Double = 1,
        slices: Int = 16,
        poleDetail: Int = 0,
        faces: Faces = .default,
        wrapMode: WrapMode = .default,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let radius = max(abs(radius), scaleLimit / 2)
        let wrapMode = wrapMode == .default ? .tube : wrapMode
        return lathe(
            unchecked: Path(unchecked: abs(height) > scaleLimit ? [
                .point(0, height / 2),
                .point(-radius, height / 2),
                .point(-radius, -height / 2),
                .point(0, -height / 2),
            ] : [
                .point(0, 0),
                .point(-radius, 0),
                .point(0, 0),
            ], plane: .xy),
            slices: slices,
            poleDetail: poleDetail,
            addDetailForFlatPoles: true,
            faces: faces,
            wrapMode: wrapMode,
            material: material,
            isConvex: true,
            isWatertight: true,
            isCancelled: isCancelled
        )
    }

    /// Creates a conical mesh.
    /// - Parameters:
    ///   - radius: The radius of the cone.
    ///   - height: The height of the cone.
    ///   - slices: The number of vertical slices that make up the cone.
    ///   - stacks: The number of horizontal stacks that make up the cone.
    ///   - poleDetail: Optionally add extra detail around top pole to prevent texture warping.
    ///   - addDetailAtBottomPole: Whether detail should be added at bottom pole.
    ///   - faces: The direction of the generated polygon faces.
    ///   - wrapMode: The way that texture coordinates are calculated for the cone.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Note: The default `nil` value for poleDetail will derive value automatically.
    ///   Use zero instead if you wish to add no extra detail at the poles.
    static func cone(
        radius: Double = 0.5,
        height: Double = 1,
        slices: Int = 16,
        stacks: Int = 1,
        poleDetail: Int? = nil,
        addDetailAtBottomPole: Bool = false,
        faces: Faces = .default,
        wrapMode: WrapMode = .default,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let radius = max(abs(radius), scaleLimit / 2)
        let stacks = max(1, stacks)
        let ystep = height / Double(stacks), xstep = radius / Double(stacks)
        let points = (0 ... stacks).map { i -> PathPoint in
            .point(Double(i) * xstep, height / 2 - Double(i) * ystep)
        } + [.point(0, -height / 2)]
        return lathe(
            unchecked: Path(unchecked: points, plane: .xy),
            slices: slices,
            poleDetail: poleDetail ?? 3,
            addDetailForFlatPoles: addDetailAtBottomPole,
            faces: faces,
            wrapMode: wrapMode == .default ? .tube : wrapMode,
            material: material,
            isConvex: true,
            isWatertight: true,
            isCancelled: isCancelled
        )
    }

    /// Creates a mesh by turning the specified path around the Y axis.
    ///
    /// * The profile path can be open or closed. Define a closed path by ending with
    ///   the same point that you started with.
    ///
    /// * The path can be placed on either side of the `Y` axis,
    ///   however the behavior is undefined for paths that cross the axis
    ///
    /// * Open paths that do not start and end on the `Y` axis will produce
    ///   a shape with a hole in it
    ///
    /// * Partial turns of closed profiles and open profiles that begin and end
    ///   on the `Y` axis are capped at both ends.
    ///
    /// - Parameters:
    ///   - profile: The path to use as the profile for the mesh.
    ///   - sweep: The signed angle from the negative X axis, limited to one revolution in either direction.
    ///   - slices: The number of slices that make up the lathed mesh.
    ///   - poleDetail: The number of segments used to make the pole.
    ///   - addDetailForFlatPoles: A Boolean value that indicates whether to add detail to the poles.
    ///   - faces: The direction of the generated polygon faces.
    ///   - wrapMode: The way that texture coordinates are calculated for the lathed mesh.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func lathe(
        _ profile: Path,
        sweep: Angle = .twoPi,
        slices: Int = 16,
        poleDetail: Int = 0,
        addDetailForFlatPoles: Bool = false,
        faces: Faces = .default,
        wrapMode: WrapMode = .default,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        lathe(
            unchecked: profile,
            sweep: sweep,
            slices: slices,
            poleDetail: poleDetail,
            addDetailForFlatPoles: addDetailForFlatPoles,
            faces: faces,
            wrapMode: wrapMode,
            material: material,
            isConvex: false, // TODO: Can we work out if profile is convex?
            isWatertight: nil, // TODO: Can we work this out?
            isCancelled: isCancelled
        )
    }

    /// Creates a mesh by turning the specified path around another path.
    ///
    /// The profile's vertical axis is mapped onto the length of the `along` path, and
    /// the generated contours are oriented perpendicular to that path.
    ///
    /// - Parameters:
    ///   - profile: The path to use as the profile for the mesh.
    ///   - along: The path to use as the lathe axis.
    ///   - slices: The number of radial slices that make up the lathed mesh.
    ///   - miterLimit: The miter threshold beyond which a corner is beveled.
    ///   - faces: The direction of the generated polygon faces.
    ///   - wrapMode: The way that texture coordinates are calculated for the lathed mesh.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func lathe(
        _ profile: Path,
        along: Path,
        slices: Int = 16,
        miterLimit: MiterLimit = .infinity,
        faces: Faces = .default,
        wrapMode: WrapMode = .default,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        func latheSection(_ profile: Path, bounds: Bounds? = nil, faces: Faces) -> Mesh {
            let (contours, contourOffsets, axisOffsets) = profile.latheContoursWithOffsets(
                along: along, slices: slices, miterLimit: miterLimit, preparedProfileBounds: bounds
            )
            return loft(
                contours,
                contourOffsets: wrapMode == .tube ? axisOffsets.map { 1 - $0 } : contourOffsets,
                faces: faces,
                material: material,
                isConvex: false,
                isWatertight: nil,
                preserveInnerShellWinding: false,
                isCancelled: isCancelled
            )
        }
        let mesh: Mesh
        if profile.windingRule != .default, profile.closed().requiresFillResolution {
            let profile = profile.latheProfile(isCancelled: isCancelled)
            let bounds = profile.bounds
            var meshes = [Mesh]()
            for contour in profile.subpaths {
                guard !isCancelled() else { return .empty }
                // The loft follows the profile up and down the axis. Repair each shell before
                // orienting the shells that represent holes inward.
                let section = latheSection(contour, bounds: bounds, faces: .front)
                    .withConsistentWinding(isCancelled: isCancelled)
                meshes.append(contour.faceNormal.z < 0 ? section.inverted() : section)
            }
            guard !isCancelled() else { return .empty }
            let front = Mesh.merge(meshes)
            mesh = switch faces {
            case .default, .front: front
            case .back: front.inverted()
            case .frontAndBack: front.merge(front.inverted())
            }
        } else {
            mesh = latheSection(profile, faces: faces)
        }
        switch wrapMode {
        case .default, .shrink, .tube:
            return mesh
        case .box:
            return mesh.cubeMapped()
        case .none:
            return mesh.withoutTexcoords()
        }
    }

    /// Creates a mesh by extruding a path along its face normal.
    /// - Parameters:
    ///   - shape: The path to extrude in order to create the mesh.
    ///   - depth: The depth of the extrusion.
    ///   - twist: Angular twist to apply along the extrusion.
    ///   - taper: The scale of the profile at the end of the extrusion.
    ///   - sections: Number of segments along the extrusion.
    ///   - faces: The direction of the generated polygon faces.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Note: Large twists between consecutive sections can cause self-intersection.
    static func extrude(
        _ shape: Path,
        depth: Double = 1,
        twist: Angle = .zero,
        taper: Vector = .one,
        sections: Int? = nil,
        faces: Faces = .default,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let normalizedShape = shape.windingRule == .default ? shape.removingRepeatedClosedPrefixTailForMeshing : shape
        let depth = abs(depth)
        if depth < scaleLimit {
            return fill(normalizedShape, faces: faces, material: material, isCancelled: isCancelled)
        }
        let extrusionShape: Path
        if shape.windingRule == .default, normalizedShape.shouldResolveExtrusionWithEvenOddBoundary {
            let boundary = normalizedShape.closed().fillBoundary(isCancelled: isCancelled)
            extrusionShape = Path(subpaths: boundary.oddEvenOrientedSubpaths)
        } else {
            extrusionShape = normalizedShape
        }
        guard !isCancelled() else {
            return .empty
        }
        let preserveProfileVertices = extrusionShape.hasSubdividedFillBoundary
        if preserveProfileVertices || taper.x != 1 || taper.y != 1 || (twist != .zero && extrusionShape.isPlanar) {
            return extrusionLoft(
                extrusionShape,
                depth: depth,
                twist: twist,
                taper: taper,
                sections: sections,
                faces: faces,
                material: material,
                preserveProfileVertices: preserveProfileVertices,
                isCancelled: isCancelled
            )
        }
        let faceNormal = extrusionShape.faceNormal
        let offset = faceNormal * depth
        let sections = max(1, sections ?? Int(ceil(abs(twist / .twoPi) * 16)))
        let step = offset / Double(sections)
        let rotation = Rotation(unchecked: faceNormal, angle: twist / Double(sections))
        var shape = extrusionShape.translated(by: -offset / 2)
        var shapes = [shape]
        for _ in 0 ..< sections {
            shape.translate(by: step)
            shape.rotate(by: rotation)
            shapes.append(shape)
        }
        let polygon = Polygon(shape)
        return loft(
            shapes,
            faces: faces,
            material: material,
            isConvex: polygon?.isConvex == true,
            isWatertight: polygon.map { _ in true }, // TODO: make less strict
            preserveInnerShellWinding: false,
            isCancelled: isCancelled
        )
    }

    /// Efficiently extrudes a collection of paths along their respective face normals, avoiding duplicate work.
    /// - Parameters:
    ///   - shapes: The collection of paths to extrude in order to create the mesh.
    ///   - depth: The depth of the extrusion.
    ///   - twist: Angular twist to apply along the extrusion.
    ///   - taper: The scale of each profile at the end of its extrusion.
    ///   - sections: Number of segments along the extrusion.
    ///   - faces: The direction of the generated polygon faces.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Note: Large twists between consecutive sections can cause self-intersection.
    static func extrude(
        _ shapes: some Collection<Path>,
        depth: Double = 1,
        twist: Angle = .zero,
        taper: Vector = .one,
        sections: Int? = nil,
        faces: Faces = .default,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        if shapes.count == 1, let shape = shapes.first {
            return extrude(
                shape,
                depth: depth,
                twist: twist,
                taper: taper,
                sections: sections,
                faces: faces,
                material: material,
                isCancelled: isCancelled
            )
        }
        let material = SendableMaterial(material)
        return .union(build(shapes, normalizePositions: twist == .zero && taper.x == 1 && taper.y == 1, using: {
            extrude(
                $0,
                depth: depth,
                twist: twist,
                taper: taper,
                sections: sections,
                faces: faces,
                material: material.value,
                isCancelled: isCancelled
            )
        }, isCancelled: isCancelled), isCancelled: isCancelled)
    }

    /// Creates a mesh by extruding one path along another path.
    /// - Parameters:
    ///   - shape: The shape to extrude into a mesh.
    ///   - along: The path along which to extrude the shape.
    ///   - twist: Angular twist to apply along the extrusion.
    ///   - taper: The scale of the profile at the end of the extrusion.
    ///   - align: The alignment mode to use for the extruded shape.
    ///   - miterLimit: The miter threshold beyond which a corner is beveled.
    ///   - faces: The direction of the generated polygon faces.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func extrude(
        _ shape: Path,
        along: Path,
        twist: Angle = .zero,
        taper: Vector = .one,
        align: Alignment = .default,
        miterLimit: MiterLimit = .infinity,
        faces: Faces = .default,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let subpaths = along.subpaths
        guard subpaths.count == 1 else {
            let material = SendableMaterial(material)
            return .merge(build(subpaths, using: {
                extrude(
                    shape,
                    along: $0,
                    twist: twist,
                    taper: taper,
                    align: align,
                    miterLimit: miterLimit,
                    faces: faces,
                    material: material.value,
                    isCancelled: isCancelled
                )
            }, isCancelled: isCancelled))
        }
        // A uniformly sampled straight guide normal to the profile is the depth
        // extrusion. Reuse its section correspondence when preserving outline vertices.
        let isTapered = taper.x != 1 || taper.y != 1
        if shape.plane == .xy, twist != .zero || isTapered || shape.hasSubdividedFillBoundary,
           let guide = along.uniformPositiveZGuide
        {
            return extrude(
                shape,
                depth: guide.depth,
                twist: twist,
                taper: taper,
                sections: guide.sections,
                faces: faces,
                material: material,
                isCancelled: isCancelled
            ).translated(by: guide.center)
        }
        // A resolved nonzero boundary also works with the default loft heuristic.
        // Keep its original contour vertices aligned through bends.
        let shape = shape.windingRule == .nonZero && shape.hasResolvedFillBoundary ?
            shape.withWindingRule(.default) : shape
        let extrusion = shape.extrusionContoursWithOffsets(
            along: along,
            twist: twist,
            taper: taper,
            align: align,
            miterLimit: miterLimit,
            isCancelled: isCancelled
        )
        let sectionTransforms = extrusion.transforms.isEmpty ? nil : extrusion.transforms
        return loft(
            extrusion.contours,
            contourOffsets: extrusion.offsets,
            faces: sectionTransforms != nil && faces == .default && !shape.isClosed ? .frontAndBack : faces,
            material: material,
            isConvex: false,
            isWatertight: nil,
            preserveInnerShellWinding: along.isClosed,
            sectionTransforms: sectionTransforms,
            reference: shape,
            isCancelled: isCancelled
        )
    }

    /// Efficiently extrudes a collection of paths along another path, avoiding duplicate work.
    /// - Parameters:
    ///   - shapes: The collection of paths to extrude in order to create the mesh.
    ///   - along: The path along which to extrude the shape.
    ///   - twist: Angular twist to apply along the extrusion.
    ///   - taper: The scale of each profile at the end of its extrusion.
    ///   - align: The alignment mode to use for the extruded shape.
    ///   - miterLimit: The miter threshold beyond which a corner is beveled.
    ///   - faces: The direction of the generated polygon faces.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func extrude(
        _ shapes: some Collection<Path>,
        along: Path,
        twist: Angle = .zero,
        taper: Vector = .one,
        align: Alignment = .default,
        miterLimit: MiterLimit = .infinity,
        faces: Faces = .default,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        if shapes.count == 1, let shape = shapes.first {
            return extrude(
                shape,
                along: along,
                twist: twist,
                taper: taper,
                align: align,
                miterLimit: miterLimit,
                faces: faces,
                material: material,
                isCancelled: isCancelled
            )
        }
        let material = SendableMaterial(material)
        return .union(build(shapes, normalizePositions: false, using: {
            extrude(
                $0,
                along: along,
                twist: twist,
                taper: taper,
                align: align,
                miterLimit: miterLimit,
                faces: faces,
                material: material.value,
                isCancelled: isCancelled
            )
        }, isCancelled: isCancelled), isCancelled: isCancelled)
    }

    /// Creates a mesh by connecting a series of 3D paths representing the cross sections.
    /// Junctions use smooth normals by default. Use duplicate contours to create a sharp join.
    /// - Parameters:
    ///   - shapes: The paths to connect.
    ///   - faces: The direction of the generated polygon faces.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func loft(
        _ shapes: [Path],
        faces: Faces = .default,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        loft(
            shapes,
            faces: faces,
            material: material,
            isConvex: false,
            isWatertight: nil,
            preserveInnerShellWinding: false,
            isCancelled: isCancelled
        )
    }

    /// Creates a mesh by filling a path to form one or more polygons.
    /// - Parameters:
    ///   - shape: The shape to be filled.
    ///   - faces: The direction the polygon faces.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func fill(
        _ shape: Path,
        faces: Faces = .default,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let polygons = shape.fillPolygons(material: material, isCancelled: isCancelled)
        let isConvex = polygons.count == 1 && polygons[0].isConvex
        let isPlanar = shape.isPlanar
        switch faces {
        case .front:
            return Mesh(
                unchecked: polygons,
                bounds: nil,
                bsp: nil,
                isConvex: isConvex, // A single polygon counts as convex
                isWatertight: false,
                isPlanar: isPlanar,
                submeshes: []
            )
        case .back:
            return Mesh(
                unchecked: polygons.inverted(),
                bounds: nil,
                bsp: nil,
                isConvex: isConvex, // A single polygon counts as convex
                isWatertight: false,
                isPlanar: isPlanar,
                submeshes: []
            )
        case .frontAndBack, .default:
            return Mesh(
                unchecked: polygons + polygons.inverted(),
                bounds: nil,
                bsp: nil,
                isConvex: isConvex,
                isWatertight: true,
                isPlanar: isPlanar,
                submeshes: []
            )
        }
    }

    /// Efficiently fills a collection of paths, avoiding unnecessary work if there are duplicates.
    /// - Parameters:
    ///   - shapes: The collection of paths to be filled.
    ///   - faces: The direction the polygon faces.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func fill(
        _ shapes: some Collection<Path>,
        faces: Faces = .default,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        if shapes.count == 1, let shape = shapes.first {
            return fill(shape, faces: faces, material: material, isCancelled: isCancelled)
        }
        let material = SendableMaterial(material)
        return .union(build(shapes, using: {
            fill($0, faces: faces, material: material.value, isCancelled: isCancelled)
        }, isCancelled: isCancelled), isCancelled: isCancelled)
    }

    /// Creates a mesh by stroking a path with the line width, detail, and material you provide.
    /// - Parameters:
    ///   - shape: The path to stroke.
    ///   - width: The line width of the stroke.
    ///   - miterLimit: The miter threshold beyond which a corner is beveled.
    ///   - detail: The number of sides to use for the cross-sectional shape of the stroked mesh.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func stroke(
        _ shape: Path,
        width: Double = 0.01,
        miterLimit: MiterLimit = 2,
        detail: Int = 2,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let path: Path
        let radius = width / 2
        switch detail {
        case 1, 2:
            path = .line([-radius, 0], [radius, 0])
        case let sides:
            path = .circle(radius: radius, segments: sides)
        }
        return extrude(
            path,
            along: shape,
            miterLimit: miterLimit,
            faces: detail == 2 ? .frontAndBack : .front,
            material: material,
            isCancelled: isCancelled
        )
    }

    /// Efficiently strokes a collection of paths, avoiding duplicate work.
    /// - Parameters:
    ///   - shapes: The paths to stroke.
    ///   - width: The line width of the stroke.
    ///   - miterLimit: The miter threshold beyond which a corner is beveled.
    ///   - detail: The number of sides to use for the cross-sectional shape of each stroked mesh.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func stroke(
        _ shapes: some Collection<Path>,
        width: Double = 0.01,
        miterLimit: MiterLimit = 2,
        detail: Int = 2,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let material = SendableMaterial(material)
        return .union(build(shapes, using: {
            stroke(
                $0,
                width: width,
                miterLimit: miterLimit,
                detail: detail,
                material: material.value,
                isCancelled: isCancelled
            )
        }, isCancelled: isCancelled), isCancelled: isCancelled)
    }

    /// Efficiently strokes a collection of line segments (useful for drawing wireframes).
    /// - Parameters:
    ///   - lines: A collection of ``LineSegment`` to stroke.
    ///   - width: The line width of the strokes.
    ///   - detail: The number of sides to use for the cross-sectional shape of the stroked mesh.
    ///   - material: The optional material for the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func stroke(
        _ lines: some Collection<LineSegment>,
        width: Double = 0.002,
        detail: Int = 3,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let radius = width / 2
        let detail = max(3, detail)
        let path = Path.circle(radius: radius, segments: detail)
        var bounds = Bounds.empty
        var polygons = [Polygon]()
        polygons.reserveCapacity(detail * lines.count)
        for line in lines where !isCancelled() {
            var shape = path
            if FlatteningPlane(normal: line.direction) == .xy {
                shape.rotate(by: .pitch(.halfPi))
            }
            shape.rotate(by: rotationBetweenNormalizedVectors(shape.faceNormal, line.direction))
            let shape0 = shape.translated(by: line.start)
            bounds.formUnion(shape0.bounds)
            let shape1 = shape.translated(by: line.end)
            bounds.formUnion(shape1.bounds)
            loft(
                unchecked: shape0, shape1,
                curvestart: true, curveend: true,
                isFlatJoin: shape0.sharesLoftPlane(with: shape1),
                uvstart: 0, uvend: 1,
                material: material,
                into: &polygons,
                isCancelled: isCancelled
            )
        }
        return Mesh(
            unchecked: polygons,
            bounds: bounds,
            bsp: nil,
            isConvex: false,
            isWatertight: nil,
            isPlanar: nil,
            submeshes: nil
        )
    }
}

extension Mesh.Faces: Codable {
    public init(from decoder: Decoder) throws {
        self = try decodeStringEnum(Self.self, from: decoder)
    }
}

extension Mesh.WrapMode: Codable {
    public init(from decoder: Decoder) throws {
        self = try decodeStringEnum(Self.self, from: decoder)
    }
}

private extension Collection<Path> {
    func normalizingCompoundPathsForLoft(isCancelled: Euclid.CancellationHandler) -> (
        shapes: [Path],
        usesResolvedBoundary: Bool,
        reorientedNestedContours: Bool
    ) {
        guard let first else {
            return ([], false, false)
        }

        func replacingFillBoundaries() -> (
            shapes: [Path],
            usesResolvedBoundary: Bool,
            reorientedNestedContours: Bool
        ) {
            var usesResolvedBoundary = false
            var reorientedNestedContours = false
            var shapes = [Path]()
            shapes.reserveCapacity(count)
            for shape in self {
                guard !isCancelled() else {
                    return ([], false, false)
                }
                if let boundary = shape.meshableFillBoundary(isCancelled: isCancelled) {
                    shapes.append(boundary)
                    usesResolvedBoundary = true
                } else if shape.windingRule == .default,
                          !shape.subpathsTouchOrIntersect,
                          !shape.subpathsHavePartiallyOverlappingInteriors,
                          shape.hasNestedSubpaths
                {
                    shapes.append(Path(subpaths: shape.oddEvenOrientedSubpaths))
                    usesResolvedBoundary = true
                    reorientedNestedContours = true
                } else {
                    shapes.append(shape)
                }
            }
            return (shapes, usesResolvedBoundary, reorientedNestedContours)
        }

        guard let firstBoundary = first.meshableFillBoundary(isCancelled: isCancelled) else {
            return replacingFillBoundaries()
        }
        var normalizedShapes = [Path]()
        normalizedShapes.reserveCapacity(count)
        for shape in self {
            guard !isCancelled() else {
                return ([], false, false)
            }
            guard shape.windingRule == first.windingRule,
                  let transform = shape.sectionTransform(relativeTo: first)
            else {
                return replacingFillBoundaries()
            }
            normalizedShapes.append(firstBoundary.mapPoints {
                $0.withPosition(transform($0.position))
            })
        }
        return (normalizedShapes, true, false)
    }
}

private extension Collection<Vector> {
    /// Classifies contour positions as a point, line, or two-dimensional profile.
    var contourDimension: Int {
        guard let origin = first,
              let furthest = dropFirst().max(by: {
                  ($0 - origin).lengthSquared < ($1 - origin).lengthSquared
              }),
              let axis = (furthest - origin).direction
        else { return 0 }
        // Allow for rounding when a collapsed contour is stored in a rotated plane.
        let tolerance = 4 * Swift.max(coordinatePrecision, Swift.max(origin.length, furthest.length).ulp)
        return contains { ($0 - origin).cross(axis).length > tolerance } ? 2 : 1
    }
}

private extension Path {
    /// Whether either contour defines a plane containing both contours.
    func sharesLoftPlane(with other: Path) -> Bool {
        func definesJoinPlane(_ contour: Path, containing other: Path) -> Bool {
            guard let plane = contour.plane, other.compare(with: plane) == .coplanar else {
                return false
            }
            return contour.points.lazy.map(\.position).contourDimension == 2
        }
        return definesJoinPlane(self, containing: other) || definesJoinPlane(other, containing: self)
    }

    /// Returns the depth, section count, and center of an evenly sampled positive Z guide
    /// with no color modulation.
    var uniformPositiveZGuide: (depth: Double, sections: Int, center: Vector)? {
        let points = points
        guard let start = points.first?.position, let end = points.last?.position,
              end.x == start.x, end.y == start.y, end.z > start.z
        else { return nil }
        let sections = points.count - 1
        let offset = end - start
        guard points.enumerated().allSatisfy({ index, point in
            (point.color == nil || point.color == .white) &&
                point.position.isApproximatelyEqual(to: start + offset * (Double(index) / Double(sections)))
        }) else { return nil }
        return (offset.z, sections, start + offset / 2)
    }

    var removingRepeatedClosedPrefixTailForMeshing: Path {
        let subpaths = subpaths
        if subpaths.count > 1, let first = subpaths.first, first.isClosed, first.points.count > 256 {
            let tail = subpaths.dropFirst().flatMap(\.points).map(\.position)
            let contour = first.points.dropLast(first.isClosed ? 1 : 0).map(\.position)
            if !tail.isEmpty, tail.count <= contour.count, contour.indices.contains(where: { start in
                tail.indices.allSatisfy { tailIndex in
                    tail[tailIndex].isApproximatelyEqual(
                        to: contour[(start + tailIndex) % contour.count]
                    )
                }
            }) {
                return first
            }
        }
        let points = points
        guard points.count > 256 else {
            return self
        }
        let trimmed = removingRepeatedClosedPrefixTail(from: points)
        guard trimmed.count < points.count else {
            return self
        }
        return Path(sanitizePoints(trimmed))
    }

    /// Builds front-facing polygons for `fill` and extrusion caps, with consistent attributes.
    func fillPolygons(material: Mesh.Material?, isCancelled: CancellationHandler) -> [Polygon] {
        guard !isCancelled() else {
            return []
        }
        let closedShape = closed()
        let closedSubpaths = closedShape.subpaths
        let subpaths = closedSubpaths.filter {
            Set($0.points.dropLast($0.isClosed ? 1 : 0).map(\.position)).count >= 3
        }
        let shape = subpaths.count == closedSubpaths.count ? closedShape : Path(
            subpaths: subpaths,
            windingRule: windingRule
        )
        let polygons: [Polygon]
        if windingRule != .default, shape.requiresFillResolution {
            polygons = shape.edgeAlignedFillPolygons(
                shape.filledPolygons(material: material, isCancelled: isCancelled),
                isCancelled: isCancelled
            )
        } else if subpaths.count <= 1 {
            polygons = shape.facePolygons(material: material)
        } else if shape.hasRepairableCoincidentContours {
            // Fill may need a rebuilt non-zero boundary instead of odd-even composition.
            // Compound paths only use this for SVG-style contours with coincident points.
            let nonZeroPolygons = shape.withWindingRule(.nonZero)
                .filledPolygons(material: material, isCancelled: isCancelled)
            if shape.filledAreaBoundary(from: nonZeroPolygons).subpaths.count > 1 {
                polygons = shape.edgeAlignedFillPolygons(nonZeroPolygons, isCancelled: isCancelled)
            } else {
                polygons = shape.filledPolygons(material: material, isCancelled: isCancelled)
            }
        } else {
            polygons = shape.filledPolygons(material: material, isCancelled: isCancelled)
        }
        return shape.applyingFaceAttributes(to: polygons)
    }

    /// Resolves the boundary for meshing. Automatic mode preserves the existing subpath matching heuristic.
    func meshableFillBoundary(isCancelled: CancellationHandler) -> Path? {
        let shouldResolve = windingRule == .default && subpaths.count > 1 ? isClosed : requiresFillResolution
        guard shouldResolve else {
            return nil
        }
        let shape = windingRule == .default ? withWindingRule(.nonZero) : self
        let polygons = shape.filledPolygons(material: nil, isCancelled: isCancelled)
        let precision = max(bounds.size.length * 1e-9, epsilon)
        let outlinePolygons = polygons.count > 1 ? polygons
            .insertingEdgeVertices(
                with: polygons.holeEdges(isCancelled: isCancelled),
                isCancelled: isCancelled
            )
            .mergingVertices(withPrecision: precision, isCancelled: isCancelled) : polygons
        let boundary = filledAreaBoundary(from: outlinePolygons)
        if windingRule != .default {
            return boundary
        }
        if subpaths.count > 1,
           subpathsHavePartiallyOverlappingInteriors,
           !hasRepairableCoincidentContours
        {
            return boundary.inverted()
        }
        return subpaths.count == 1 || canPreserveTopology(for: boundary) ? boundary : nil
    }

    /// Returns true when the rebuilt non-zero boundary can stand in for this path without
    /// breaking the subpath and vertex relationships used to generate mesh side faces.
    /// Curved paths are handled more conservatively because fill resolution rebuilds
    /// polygon outlines first, then restores curve markers by matching edges back to the source.
    func canPreserveTopology(for boundary: Path) -> Bool {
        if subpaths.count == 1 {
            return pointsAreAllCurved && boundary.subpathsTouchOrIntersect
        }
        if hasCurvedPoints {
            return boundary.subpaths.count > 1 && subpathsTouchOrIntersect && hasRepairableCoincidentContours
        }
        return boundary.subpaths.count > 1 && (
            !subpathsTouchOrIntersect || hasRepairableCoincidentContours
        )
    }

    var hasCurvedPoints: Bool {
        points.contains { $0.isCurved }
    }

    var pointsAreAllCurved: Bool {
        points.dropLast(isClosed ? 1 : 0).allSatisfy(\.isCurved)
    }

    var hasMixedCurvedAndStraightSubpaths: Bool {
        subpaths.contains { $0.hasCurvedPoints } && subpaths.contains { !$0.hasCurvedPoints }
    }

    var shouldResolveExtrusionWithEvenOddBoundary: Bool {
        guard subpaths.count > 1, !hasRepairableCoincidentContours else {
            return false
        }
        if hasNestedSubpaths || hasNestedSubpathBounds {
            return false
        }
        return (!hasCurvedPoints || hasMixedCurvedAndStraightSubpaths) &&
            (subpathsTouchOrIntersect || subpathsHavePartiallyOverlappingInteriors)
    }

    var hasRepairableCoincidentContours: Bool {
        subpathsHaveCoincidentPoints && !subpathsHavePartialInteriorOverlapWithoutCoincidentPoints
    }

    var hasNestedSubpaths: Bool {
        let subpaths = subpaths.filter { !$0.isEmpty }
        let entries = subpaths.map {
            (
                points: Array($0.points.dropLast($0.isClosed ? 1 : 0).map(\.position)),
                polygon: Polygon($0)
            )
        }
        for index in entries.indices {
            guard !entries[index].points.isEmpty else {
                continue
            }
            for otherIndex in entries.indices where otherIndex != index {
                guard let polygon = entries[otherIndex].polygon else {
                    continue
                }
                let insideCount = entries[index].points.filter {
                    polygon.bounds.intersects($0) && polygon.intersects($0)
                }.count
                if insideCount > entries[index].points.count / 2 {
                    return true
                }
            }
        }
        return false
    }

    var hasNestedSubpathBounds: Bool {
        let bounds = subpaths.filter { !$0.isEmpty }.map(\.bounds)
        for index in bounds.indices {
            for otherIndex in bounds.indices where otherIndex != index {
                if bounds[otherIndex].contains(bounds[index]) {
                    return true
                }
            }
        }
        return false
    }

    /// Returns true only when path point positions are reused, without checking edge intersections.
    /// This is narrower than `subpathsTouchOrIntersect` and is used when coincident points preserve
    /// enough correspondence to use the rebuilt boundary for mesh generation.
    var subpathsHaveCoincidentPoints: Bool {
        var vertices = Set<Vector>()
        for subpath in subpaths {
            let positions = subpath.points.dropLast(subpath.isClosed ? 1 : 0).map(\.position)
            for position in positions {
                guard vertices.insert(position).inserted else {
                    return true
                }
            }
        }
        return false
    }

    /// Returns true for area overlaps between independent subpaths. This distinguishes ordinary
    /// even-odd compound overlaps from coincident or doubled-back contours that need boundary repair.
    var subpathsHavePartialInteriorOverlapWithoutCoincidentPoints: Bool {
        for (polygon, other, pathsHaveCoincidentPoints) in subpathPolygonPairs {
            guard !pathsHaveCoincidentPoints,
                  polygon.bounds.intersects(other.bounds),
                  polygon.hasPartialInteriorOverlap(with: other)
            else {
                continue
            }
            return true
        }
        return false
    }

    /// Inserts split vertices so caps can share edges with the side walls.
    func edgeAlignedFillPolygons(_ polygons: [Polygon], isCancelled: CancellationHandler) -> [Polygon] {
        let precision = max(bounds.size.length * 1e-9, epsilon)
        return polygons.count > 1 ? polygons
            .insertingEdgeVertices(with: polygons.holeEdges, isCancelled: isCancelled)
            .mergingVertices(withPrecision: precision, isCancelled: isCancelled) : polygons
    }

    /// Derives an affine transform from corresponding points and checks it against the full contours.
    func sectionTransform(relativeTo other: Path) -> ((Vector) -> Vector)? {
        if self == other {
            return { $0 }
        }
        let points = points.map(\.position)
        let otherPoints = other.points.map(\.position)
        guard points.count == otherPoints.count,
              let first = points.first,
              let otherFirst = otherPoints.first
        else {
            return nil
        }

        guard let xIndex = otherPoints.indices.dropFirst().first(where: {
            !otherPoints[$0].isApproximatelyEqual(to: otherFirst)
        }) else {
            return { _ in first }
        }
        let sourceU = otherPoints[xIndex] - otherFirst
        let targetU = points[xIndex] - first
        let sourceNormal = other.faceNormal
        let targetNormal = faceNormal
        guard sourceU != .zero, targetU != .zero, sourceNormal != .zero, targetNormal != .zero,
              let yIndex = otherPoints.indices.dropFirst().first(where: {
                  let sourceV = otherPoints[$0] - otherFirst
                  return sourceU.cross(sourceV).length > epsilon
              })
        else {
            return nil
        }
        let sourceV = otherPoints[yIndex] - otherFirst
        let targetV = points[yIndex] - first
        let sourceUU = sourceU.dot(sourceU)
        let sourceUV = sourceU.dot(sourceV)
        let sourceVV = sourceV.dot(sourceV)
        let denominator = sourceUU * sourceVV - sourceUV * sourceUV
        guard abs(denominator) > epsilon else {
            return nil
        }

        let transform: (Vector) -> Vector = { point in
            let p = point - otherFirst
            let pU = p.dot(sourceU)
            let pV = p.dot(sourceV)
            let u = (pU * sourceVV - pV * sourceUV) / denominator
            let v = (pV * sourceUU - pU * sourceUV) / denominator
            let w = p.dot(sourceNormal)
            return first + targetU * u + targetV * v + targetNormal * w
        }
        for (point, otherPoint) in zip(points, otherPoints) {
            guard point.isApproximatelyEqual(
                to: transform(otherPoint),
                absoluteTolerance: 1e-6
            ) else {
                return nil
            }
        }
        return transform
    }

    /// A resolved outline with collinear vertices can supply matching side edges directly.
    var hasSubdividedFillBoundary: Bool {
        guard isClosed, isPlanar else { return false }

        func isCollinearOutlinePoint(_ point: Vector, _ start: Vector, _ end: Vector) -> Bool {
            // Use coordinates relative to the test point to retain precision far from the origin.
            let a = start - point, b = end - point
            guard let segment = LineSegment(start: a, end: b) else { return false }
            let tolerance = max(4 * coordinatePrecision * (a.length + b.length), a.length * b.length * 1e-10)
            return segment.intersects(
                .zero,
                includingEndpoints: false,
                distanceTolerance: tolerance / segment.length
            )
        }

        let contours = subpaths
        guard contours.contains(where: { contour in
            let points = contour.points
            return (0 ..< max(0, points.count - 1)).contains { i in
                isCollinearOutlinePoint(
                    points[i].position,
                    points[i == 0 ? points.count - 2 : i - 1].position,
                    points[i + 1].position
                )
            }
        }) else { return false }
        return contours.count == 1 ? isSimple : hasResolvedFillBoundary
    }
}

private extension Mesh {
    static func lathe(
        unchecked profile: Path,
        sweep: Angle = .twoPi,
        slices: Int,
        poleDetail: Int,
        addDetailForFlatPoles: Bool,
        faces: Faces,
        wrapMode: WrapMode,
        material: Material?,
        isConvex: Bool,
        isWatertight: Bool?,
        isCancelled: CancellationHandler
    ) -> Mesh {
        guard !sweep.isZero else { return .empty }
        let reverse = sweep < .zero
        let sweep = min(abs(sweep), .twoPi)
        let profile = profile.latheProfile(isCancelled: isCancelled)
        let isPartial = sweep < .twoPi
        // Orient the filled profile toward +Z after normalizing onto the negative X side.
        let contours = isPartial && profile.subpaths.count > 1 ?
            profile.oddEvenOrientedSubpaths.map { $0.inverted() } : profile.subpaths
        let capEnds = isPartial && contours.allSatisfy {
            $0.isClosed || ($0.points.first?.position.x == 0 && $0.points.last?.position.x == 0)
        }
        let singleContour = contours.count == 1
        func sweepContour(_ contour: Path) -> Mesh {
            lathePreparedProfile(
                contour,
                sweep: sweep,
                slices: slices,
                poleDetail: poleDetail,
                addDetailForFlatPoles: addDetailForFlatPoles,
                faces: capEnds ? .front : faces,
                wrapMode: wrapMode,
                material: material,
                isConvex: singleContour && isConvex,
                isWatertight: singleContour ? isWatertight : nil,
                isCancelled: isCancelled
            )
        }
        let sides = if singleContour, let contour = contours.first {
            sweepContour(contour)
        } else {
            Mesh.merge(contours.map(sweepContour))
        }
        var mesh = sides
        if capEnds {
            // Fill the entire profile at once so the end faces preserve holes.
            let cap = profile.fillPolygons(material: material, isCancelled: isCancelled).map {
                $0.plane.normal.z < 0 ? $0.inverted() : $0
            }
            if !cap.isEmpty, !isCancelled() {
                let polygons = sides.polygons + cap.inverted() + cap.rotated(by: .yaw(-sweep))
                // The cap tessellation may split an edge shared with a side face.
                mesh = Mesh(polygons).makeWatertight(isCancelled: isCancelled)
            }
            switch faces {
            case .default, .front: break
            case .back: mesh = mesh.inverted()
            case .frontAndBack: mesh = .merge([mesh, mesh.inverted()])
            }
        }
        if reverse {
            mesh = mesh.scaled(by: [1, 1, -1])
        }
        guard isPartial else { return mesh }
        switch wrapMode {
        case .box: return mesh.cubeMapped()
        case .none: return mesh.withoutTexcoords()
        default: return mesh
        }
    }

    /// Revolves a profile that has already been normalized and split into a single contour.
    static func lathePreparedProfile(
        _ profile: Path,
        sweep: Angle,
        slices: Int,
        poleDetail: Int,
        addDetailForFlatPoles: Bool,
        faces: Faces,
        wrapMode: WrapMode,
        material: Material?,
        isConvex: Bool,
        isWatertight: Bool?,
        isCancelled: CancellationHandler
    ) -> Mesh {
        if profile.points.count < 2 {
            return .empty
        }

        // Keep each slice narrower than a half turn.
        let slices = max(sweep == .twoPi ? 3 : sweep >= .pi ? 2 : 1, slices)

        // get profile vertices
        var vertices = profile.edgeVertices(for: wrapMode)

        // add more detail around poles automatically
        if poleDetail > 0 {
            func subdivide(_ times: Int, _ v0: Vertex, _ v1: Vertex) -> [Vertex] {
                guard times > 0 else {
                    return [v0, v1]
                }
                let v0v1 = v0.lerp(v1, 0.5)
                return subdivide(times - 1, v0, v0v1) + [v0v1, v1]
            }
            func isVertical(_ normal: Vector) -> Bool {
                abs(normal.x) < epsilon && abs(normal.z) < epsilon
            }
            var i = 0
            while i < vertices.count {
                let v0 = vertices[i]
                let v1 = vertices[i + 1]
                if abs(v0.position.x) < epsilon {
                    if v1.position.x != 0, addDetailForFlatPoles || !isVertical(v0.normal) {
                        let s = subdivide(poleDetail, v0, v1)
                        vertices.replaceSubrange(i ... i + 1, with: s)
                        i += s.count - 2
                    }
                } else if abs(v1.position.x) < 0, addDetailForFlatPoles || !isVertical(v1.normal) {
                    let s = subdivide(poleDetail, v1, v0).reversed()
                    vertices.replaceSubrange(i ... i + 1, with: s)
                    i += s.count - 2
                }
                i += 2
            }
        }

        var polygons = [Polygon]()
        var completedSlices = 0
        for i in 0 ..< slices {
            if isCancelled() { break }
            let t0 = Double(i) / Double(slices)
            let t1 = Double(i + 1) / Double(slices)
            let a0 = t0 * sweep
            let a1 = t1 * sweep
            let cos0 = cos(a0)
            let cos1 = cos(a1)
            let sin0 = sin(a0)
            let sin1 = sin(a1)
            let u0 = wrapMode == .none ? 0 : t0
            let u1 = wrapMode == .none ? 0 : t1
            let poleU = (u0 + u1) / 2
            for j in stride(from: 1, to: vertices.count, by: 2) {
                let v0 = vertices[j - 1], v1 = vertices[j]
                if abs(v0.position.x) < epsilon {
                    if abs(v1.position.x) >= epsilon {
                        // top triangle
                        let v0 = Vertex(
                            unchecked: v0.position,
                            [cos0 * v0.normal.x, v0.normal.y, sin0 * -v0.normal.x],
                            [v0.texcoord.x + poleU, v0.texcoord.y, 0],
                            v0.color
                        )
                        let v2 = Vertex(
                            unchecked: [cos0 * v1.position.x, v1.position.y, sin0 * -v1.position.x],
                            [cos0 * v1.normal.x, v1.normal.y, sin0 * -v1.normal.x],
                            [v1.texcoord.x + u0, v1.texcoord.y, 0],
                            v1.color
                        )
                        let v3 = Vertex(
                            unchecked: [cos1 * v1.position.x, v1.position.y, sin1 * -v1.position.x],
                            [cos1 * v1.normal.x, v1.normal.y, sin1 * -v1.normal.x],
                            [v1.texcoord.x + u1, v1.texcoord.y, 0],
                            v1.color
                        )
                        polygons.append(Polygon(
                            unchecked: [v0, v2, v3],
                            plane: nil,
                            isConvex: true,
                            sanitizeNormals: false,
                            material: material
                        ))
                    }
                } else if abs(v1.position.x) < epsilon {
                    // bottom triangle
                    let v1 = Vertex(
                        unchecked: v1.position,
                        [cos0 * v1.normal.x, v1.normal.y, sin0 * -v1.normal.x],
                        [v1.texcoord.x + poleU, v1.texcoord.y, 0],
                        v1.color
                    )
                    let v2 = Vertex(
                        unchecked: [cos1 * v0.position.x, v0.position.y, sin1 * -v0.position.x],
                        [cos1 * v0.normal.x, v0.normal.y, sin1 * -v0.normal.x],
                        [v0.texcoord.x + u1, v0.texcoord.y, 0],
                        v0.color
                    )
                    let v3 = Vertex(
                        unchecked: [cos0 * v0.position.x, v0.position.y, sin0 * -v0.position.x],
                        [cos0 * v0.normal.x, v0.normal.y, sin0 * -v0.normal.x],
                        [v0.texcoord.x + u0, v0.texcoord.y, 0],
                        v0.color
                    )
                    polygons.append(Polygon(
                        unchecked: [v2, v3, v1],
                        plane: nil,
                        isConvex: true,
                        sanitizeNormals: false,
                        material: material
                    ))
                } else {
                    // quad face
                    let v2 = Vertex(
                        unchecked: [cos1 * v0.position.x, v0.position.y, sin1 * -v0.position.x],
                        [cos1 * v0.normal.x, v0.normal.y, sin1 * -v0.normal.x],
                        [v0.texcoord.x + u1, v0.texcoord.y, 0],
                        v0.color
                    )
                    let v3 = Vertex(
                        unchecked: [cos0 * v0.position.x, v0.position.y, sin0 * -v0.position.x],
                        [cos0 * v0.normal.x, v0.normal.y, sin0 * -v0.normal.x],
                        [v0.texcoord.x + u0, v0.texcoord.y, 0],
                        v0.color
                    )
                    let v4 = Vertex(
                        unchecked: [cos0 * v1.position.x, v1.position.y, sin0 * -v1.position.x],
                        [cos0 * v1.normal.x, v1.normal.y, sin0 * -v1.normal.x],
                        [v1.texcoord.x + u0, v1.texcoord.y, 0],
                        v1.color
                    )
                    let v5 = Vertex(
                        unchecked: [cos1 * v1.position.x, v1.position.y, sin1 * -v1.position.x],
                        [cos1 * v1.normal.x, v1.normal.y, sin1 * -v1.normal.x],
                        [v1.texcoord.x + u1, v1.texcoord.y, 0],
                        v1.color
                    )
                    let vertices = [v2, v3, v4, v5]
                    if !verticesAreDegenerate(vertices) {
                        polygons.append(Polygon(
                            unchecked: vertices,
                            plane: nil,
                            isConvex: true,
                            sanitizeNormals: false,
                            material: material
                        ))
                    }
                }
            }
            completedSlices += 1
        }

        let wasCancelled = completedSlices < slices
        let isConvex = isConvex && !wasCancelled
        let isSealed = isConvex && !pointsAreSelfIntersecting(profile.points.map(\.position))
        let isWatertight = wasCancelled ? nil : isSealed ? true : isWatertight
        let profileSize = profile.bounds.size
        let isPlanar = wasCancelled ? nil : profileSize.x > epsilon ? profileSize.y <= epsilon : nil
        let mesh: Mesh
        switch faces {
        case .default where isSealed, .front:
            mesh = Mesh(
                unchecked: polygons,
                bounds: nil, // TODO: can we calculate this efficiently?
                bsp: nil,
                isConvex: isConvex,
                isWatertight: isWatertight,
                isPlanar: isPlanar,
                submeshes: nil // TODO: Can we calculate this efficiently?
            )
        case .back:
            mesh = Mesh(
                unchecked: polygons.inverted(),
                bounds: nil, // TODO: can we calculate this efficiently?
                bsp: nil,
                isConvex: false,
                isWatertight: isWatertight,
                isPlanar: isPlanar,
                submeshes: nil // TODO: Can we calculate this efficiently?
            )
        case .frontAndBack:
            mesh = Mesh(
                unchecked: polygons + polygons.inverted(),
                bounds: nil, // TODO: can we calculate this efficiently?
                bsp: nil,
                isConvex: false,
                isWatertight: isWatertight,
                isPlanar: isPlanar,
                submeshes: nil // TODO: Can we calculate this efficiently?
            )
        case .default:
            // seal loose ends
            // TODO: improve this by not adding backfaces inside closed subsectors
            if let first = vertices.first?.position,
               let last = vertices.last?.position,
               first != last, first.x != 0 || last.x != 0
            {
                polygons += polygons.inverted()
            }
            mesh = Mesh(
                unchecked: polygons,
                bounds: nil, // TODO: can we calculate this efficiently?
                bsp: nil,
                isConvex: false,
                isWatertight: isWatertight,
                isPlanar: isPlanar,
                submeshes: nil // TODO: Can we calculate this efficiently?
            )
        }
        return wrapMode == .box && sweep == .twoPi ? mesh.cubeMapped() : mesh
    }

    static func directionBetweenShapes(_ s0: Path, _ s1: Path) -> Vector {
        (s1.bounds.center - s0.bounds.center).normalized()
    }

    /// Aligns normals at a repeated contour with the local surface on this side of the join.
    static func sharpenLoftNormals(
        _ vertices: inout [Vertex],
        startNormal: Vector?,
        endNormal: Vector?
    ) {
        func alignNormal(at index: Int, toward other: Int, sectionNormal: Vector) {
            let vertex = vertices[index]
            // Recover the contour tangent from the original normal to keep curved profiles smooth.
            let tangent = sectionNormal.cross(vertex.normal)
            let span = vertices[other].position - vertex.position
            guard let normal = tangent.cross(span).direction else { return }
            vertices[index].normal = normal.dot(vertex.normal) < 0 ? -normal : normal
        }
        if let startNormal {
            alignNormal(at: 0, toward: 3, sectionNormal: startNormal)
            alignNormal(at: 1, toward: 2, sectionNormal: startNormal)
        }
        if let endNormal {
            alignNormal(at: 2, toward: 1, sectionNormal: endNormal)
            alignNormal(at: 3, toward: 0, sectionNormal: endNormal)
        }
    }

    /// Builds a straight twist or taper in profile coordinates and places it in the original plane.
    static func extrusionLoft(
        _ shape: Path,
        depth: Double,
        twist: Angle,
        taper: Vector,
        sections: Int?,
        faces: Faces,
        material: Material?,
        preserveProfileVertices: Bool,
        isCancelled: CancellationHandler
    ) -> Mesh {
        guard let extrusion = shape.straightExtrusion(
            depth: depth,
            twist: twist,
            taper: taper,
            sections: sections,
            isCancelled: isCancelled
        ) else { return .empty }
        return loft(
            extrusion.contours,
            faces: faces == .default && !extrusion.contours[0].isClosed ? .frontAndBack : faces,
            material: material,
            isConvex: false,
            isWatertight: nil,
            preserveInnerShellWinding: false,
            sectionTransforms: extrusion.transforms,
            preserveProfileVertices: preserveProfileVertices,
            isCancelled: isCancelled
        ).rotated(by: extrusion.orientation).translated(by: extrusion.origin)
    }

    /// Builds walls and caps from the section boundaries. Known transforms carry the first
    /// boundary through twist and taper, including sections where vertices coincide.
    static func compoundLoft(
        originalShapes: [Path],
        contourOffsets: [Double]? = nil,
        boundarySubshapes: [[Path]],
        useResolvedBoundary: Bool,
        preserveInnerShellWinding: Bool,
        faces: Faces,
        material: Material?,
        sectionTransforms: [(Vertex) -> Vertex]? = nil,
        reference: Path? = nil,
        preserveProfileVertices: Bool = false,
        isCancelled: CancellationHandler
    ) -> Mesh {
        let contourOffsets = contourOffsets.map { values in
            originalShapes.indices.filter { !originalShapes[$0].isEmpty }.map { values[$0] }
        }
        let shapes = sectionTransforms == nil ? originalShapes.filter { !$0.isEmpty } : originalShapes
        let first = reference ?? shapes.first
        let isClosed: Bool = if let first, let start = sectionTransforms?.first, let end = sectionTransforms?.last {
            first.points.allSatisfy { point in
                let vertex = Vertex(point.position)
                return start(vertex).position == end(vertex).position
            }
        } else {
            first == shapes.last
        }
        // A closed guide repeats the start contour after the end of the sweep.
        let terminalSection = shapes.count - (isClosed ? 2 : 1)
        let collapsedSection: Int?
        if let sectionTransforms, let first, terminalSection > 0,
           shapes[terminalSection].points.map(\.position).contourDimension < 2
        {
            // Path cleanup can also simplify a thin profile. Test the mapped vertices
            // before treating it as a line or point.
            let source = first.points.map(\.position)
            let transform = sectionTransforms[terminalSection]
            let end = source.map { transform(Vertex($0)).position }
            collapsedSection = end.contourDimension < source.contourDimension ? terminalSection : nil
        } else {
            collapsedSection = nil
        }
        let transforms: [((Vector) -> Vector)?] = if let sectionTransforms {
            sectionTransforms.map { transform in
                { transform(Vertex($0)).position }
            }
        } else {
            first.map { first in
                shapes.map { $0.windingRule == first.windingRule ? $0.sectionTransform(relativeTo: first) : nil }
            } ?? []
        }
        let canBuildMappedSides = transforms.allSatisfy { $0 != nil }
        let usesOriginalClosedBoundary = sectionTransforms == nil && isClosed && useResolvedBoundary && first.map {
            $0.windingRule != .default && $0.hasResolvedFillBoundary
        } == true
        let preservesMappedBoundaryWinding = sectionTransforms == nil && first.map {
            $0.windingRule == .default && $0.subpathsHavePartiallyOverlappingInteriors && !$0
                .hasRepairableCoincidentContours
        } == true
        // If every section is just a transform of the first one, build side walls
        // by mapping the first section's boundary edges through those transforms.
        // This preserves contour correspondence through bends instead of asking
        // each individual subpath loft to infer matching from its local normal.
        func edgeVertexPairs(from path: Path, invertNormals: Bool = false) -> [(Vertex, Vertex)] {
            let vertices = invertNormals ? path.edgeVertices.mapNormals(-) : path.edgeVertices
            guard vertices.count > 1 else {
                return []
            }
            return stride(from: 0, to: vertices.count - 1, by: 2).map {
                (vertices[$0], vertices[$0 + 1])
            }
        }
        func boundaryEdgeVertexPairs(from polygons: [Polygon]) -> [(Vertex, Vertex)] {
            var edgesByInvertedEdge = [LineSegment: Int]()
            var edges = [(Vertex, Vertex)?]()
            for polygon in polygons {
                var v0 = polygon.vertices.last!
                for v1 in polygon.vertices {
                    let edge = LineSegment(unchecked: v0.position, v1.position)
                    if let index = edgesByInvertedEdge[edge] {
                        edges[index] = nil
                        edgesByInvertedEdge[edge] = nil
                    } else {
                        edgesByInvertedEdge[edge.inverted()] = edges.count
                        edges.append((v0, v1))
                    }
                    v0 = v1
                }
            }
            return edges.compactMap { $0 }
        }
        func sourceVertices(at p0: Vector, _ p1: Vector, on source: (Vertex, Vertex)) -> (Vertex, Vertex) {
            let sourceEdge = LineSegment(unchecked: source.0.position, source.1.position)
            func vertex(at position: Vector) -> Vertex {
                let distance = (position - sourceEdge.start).dot(sourceEdge.direction)
                let t = min(1, max(0, distance / sourceEdge.length))
                return source.0.lerp(source.1, t).withPosition(position)
            }
            return (vertex(at: p0), vertex(at: p1))
        }
        func sourceEdgeIndex(at p0: Vector, _ p1: Vector, in edges: [(Vertex, Vertex)]) -> Int? {
            edges.firstIndex(where: {
                let edge = LineSegment(unchecked: $0.0.position, $0.1.position)
                return edge.intersects(p0) && edge.intersects(p1)
            })
        }
        let firstFacePolygons = first.map {
            $0.fillPolygons(material: material, isCancelled: isCancelled)
        } ?? []
        let sourceShapes = sectionTransforms == nil ? shapes : (first.map { [$0] } ?? [])
        let sourceEdgesByShape = sourceShapes.map { shape in
            shape.subpaths.flatMap { edgeVertexPairs(from: $0) }
        }
        let sourceEdges = sourceEdgesByShape.first ?? []
        var sourceEdgeIndexByLine = [LineSegment: Int]()
        for (index, source) in sourceEdges.enumerated() {
            let edge = LineSegment(unchecked: source.0.position, source.1.position)
            if sourceEdgeIndexByLine[edge] == nil {
                sourceEdgeIndexByLine[edge] = index
            }
            let reverse = edge.inverted()
            if sourceEdgeIndexByLine[reverse] == nil {
                sourceEdgeIndexByLine[reverse] = index
            }
        }
        let firstBoundaryEdgeVertices = canBuildMappedSides ? first
            .flatMap { first -> [(Vertex, Vertex)]? in
                if usesOriginalClosedBoundary || preserveProfileVertices {
                    return first.oddEvenOrientedSubpaths.flatMap { edgeVertexPairs(from: $0) }
                }
                if useResolvedBoundary || (sectionTransforms != nil && !firstFacePolygons.isEmpty) {
                    let firstBoundarySubpaths = boundarySubshapes.compactMap(\.first)
                    if preservesMappedBoundaryWinding,
                       firstBoundarySubpaths.contains(where: \.hasCurvedPoints)
                    {
                        let edgeVertices = firstBoundarySubpaths.flatMap {
                            edgeVertexPairs(from: $0, invertNormals: preservesMappedBoundaryWinding)
                        }
                        if !edgeVertices.isEmpty {
                            return edgeVertices
                        }
                    }
                    let capPolygons: [Polygon]
                    if sectionTransforms == nil, first.windingRule == .default {
                        let polygons = first.withWindingRule(.nonZero)
                            .filledPolygons(material: material, isCancelled: isCancelled)
                        capPolygons = first.applyingFaceAttributes(
                            to: first.edgeAlignedFillPolygons(polygons, isCancelled: isCancelled)
                        )
                    } else {
                        capPolygons = firstFacePolygons
                    }
                    return boundaryEdgeVertexPairs(from: capPolygons).map { v0, v1 in
                        let edge = LineSegment(unchecked: v0.position, v1.position)
                        let normal = edge.direction.cross(first.faceNormal)
                        guard let index = sourceEdgeIndexByLine[edge] ?? sourceEdgeIndex(
                            at: v0.position, v1.position, in: sourceEdges
                        ) else {
                            return (v0.withNormal(normal), v1.withNormal(normal))
                        }
                        let source = sourceVertices(
                            at: v0.position, v1.position, on: sourceEdges[index]
                        )
                        return (
                            source.0.normal.dot(normal) < 0 ?
                                source.0.withNormal(-source.0.normal) : source.0,
                            source.1.normal.dot(normal) < 0 ?
                                source.1.withNormal(-source.1.normal) : source.1
                        )
                    }
                }
                let edgeVertices = boundarySubshapes.flatMap { subshapes -> [(Vertex, Vertex)] in
                    guard let subshape = subshapes.first else {
                        return []
                    }
                    return edgeVertexPairs(from: subshape)
                }
                return edgeVertices.isEmpty ? nil : edgeVertices
            } : nil
        let firstCapPolygons: [Polygon] = shapes.first.flatMap { start in
            shapes.dropFirst().first(where: { $0 != start }).map { next in
                let direction = directionBetweenShapes(start, next)
                return firstFacePolygons.map { polygon in
                    let normal = sectionTransforms?.first.map {
                        $0(Vertex(polygon.vertices[0].position, polygon.plane.normal)).normal
                    } ?? polygon.plane.normal
                    return direction.dot(normal) >= 0 ? polygon.inverted() : polygon
                }
            }
        } ?? []
        let firstCapEdgeDirections = firstCapPolygons.lazy.flatMap(\.orderedEdges).reduce(
            into: [LineSegment: Bool]()
        ) { directions, edge in
            if directions[edge] == nil {
                directions[edge] = true
                directions[edge.inverted()] = false
            }
        }
        var polygons: [Polygon]
        var matchedRadialContours = false
        if canBuildMappedSides, let boundaryEdgeVertices = firstBoundaryEdgeVertices {
            polygons = []
            let boundarySourceEdgeIndices = boundaryEdgeVertices.map { v0, v1 -> Int? in
                guard sectionTransforms == nil else { return nil }
                let edge = LineSegment(unchecked: v0.position, v1.position)
                if let index = sourceEdgeIndexByLine[edge] {
                    return index
                }
                guard useResolvedBoundary else {
                    return nil
                }
                return sourceEdgesByShape.first.flatMap {
                    sourceEdgeIndex(at: v0.position, v1.position, in: $0)
                }
            }
            func transformedVertex(_ vertex: Vertex, by transform: (Vector) -> Vector) -> Vertex {
                let position = transform(vertex.position)
                let normal = vertex.normal == .zero ? .zero :
                    (transform(vertex.position + vertex.normal) - position).normalized()
                return Vertex(unchecked: position, normal, vertex.texcoord, vertex.color)
            }
            func sidePolygons(_ vertices: [Vertex], inverted: Bool, collapsing: Bool) -> [Polygon] {
                // Choose the side-wall diagonal in the direction of the loft before
                // restoring contour winding. Reversing a section must not change its volume.
                if inverted {
                    return sidePolygons(Array(vertices.reversed()), inverted: false, collapsing: collapsing)
                        .inverted()
                }
                if sectionTransforms != nil {
                    if !collapsing, let polygon = Polygon(vertices, material: material) {
                        return [polygon]
                    }
                    let a = vertices[0], b = vertices[1], c = vertices[2], d = vertices[3]
                    let splitAC = (a.position - c.position).lengthSquared <
                        (b.position - d.position).lengthSquared
                    let triangles = splitAC != collapsing ? [[a, b, c], [a, c, d]] :
                        [[a, b, d], [b, c, d]]
                    return triangles.compactMap { Polygon($0, material: material) }
                }
                func triangulatedSidePolygons(_ vertices: [Vertex]) -> [Polygon] {
                    triangulateVertices(
                        vertices,
                        plane: nil,
                        isConvex: nil,
                        sanitizeNormals: false,
                        material: material,
                        id: 0,
                        isCancelled: isCancelled
                    ).withVertexNormalsFacingPlane()
                }
                if vertices.count == 4 {
                    let c = vertices[0], d = vertices[1], b = vertices[2], a = vertices[3]
                    guard let bcd = Polygon([b, c, d], material: material) else {
                        return triangulatedSidePolygons([c, d, b, a])
                    }
                    switch a.position.compare(with: bcd.plane) {
                    case .coplanar, .spanning:
                        return Polygon([c, d, b, a], material: material)
                            .map { [$0.withVertexNormalsFacingPlane()] } ??
                            triangulatedSidePolygons([c, d, b, a])
                    case .back:
                        let polygons = [Polygon([c, b, a], material: material), bcd].compactMap { $0 }
                        return polygons.count == 2 ? polygons : triangulatedSidePolygons([c, d, b, a])
                    case .front:
                        let polygons = [
                            Polygon([c, d, a], material: material),
                            Polygon([b, a, d], material: material),
                        ].compactMap { $0 }
                        return polygons.count == 2 ? polygons : triangulatedSidePolygons([c, d, b, a])
                    }
                } else if let polygon = Polygon(vertices, material: material) {
                    return [polygon]
                }
                guard !verticesAreDegenerate(vertices) else {
                    return triangulatedSidePolygons(vertices)
                }
                return []
            }
            func sidePolygonsFaceFilledArea(_ sidePolygons: [Polygon], at edge: LineSegment) -> Bool? {
                let midpoint = (edge.start + edge.end) / 2
                for sidePolygon in sidePolygons {
                    let normal = sidePolygon.plane.normal.normalized()
                    let normalSideIsFilled = firstFacePolygons.contains {
                        $0.intersects(midpoint + normal * 1e-4)
                    }
                    let backSideIsFilled = firstFacePolygons.contains {
                        $0.intersects(midpoint - normal * 1e-4)
                    }
                    if normalSideIsFilled != backSideIsFilled {
                        return normalSideIsFilled
                    }
                }
                return nil
            }
            var accumulatedSidePolygons = [Polygon]()
            var count = 1
            var previous = shapes.first
            for shape in shapes.dropFirst() where shape != previous {
                count += 1
                previous = shape
            }
            var uvstart = contourOffsets?.first ?? 0
            let uvstep = 1 / Double(max(1, count - 1))
            var curvestart = true
            var smoothing = LoftNormalSmoothing()
            for i in shapes.indices.dropFirst() {
                guard !isCancelled() else { return .empty }
                let shape0 = shapes[i - 1], shape1 = shapes[i]
                let uvend = contourOffsets?[i] ?? (uvstart + uvstep)
                if shape0 == shape1 {
                    curvestart = false
                    continue
                }
                let curveend = i == shapes.index(before: shapes.endIndex) || shape1 != shapes[i + 1]
                let transform0 = transforms[i - 1]!, transform1 = transforms[i]!
                let direction = directionBetweenShapes(shape0, shape1)
                let isFlatJoin = shape0.sharesLoftPlane(with: shape1)
                let startNormal = curvestart ? nil : shape0.faceNormal
                let endNormal = curveend ? nil : shape1.faceNormal
                let polygonStart = accumulatedSidePolygons.count
                for (edgeIndex, (v0, v1)) in boundaryEdgeVertices.enumerated() {
                    func transformedSectionVertex(
                        _ vertex: Vertex,
                        by transform: (Vector) -> Vector,
                        sectionIndex: Int,
                        uv: Double,
                        attributes: Vertex?
                    ) -> Vertex {
                        if let sectionTransforms {
                            var vertex = sectionTransforms[sectionIndex](vertex)
                            vertex.texcoord = [vertex.texcoord.y, uv]
                            return vertex
                        }
                        var vertex = transformedVertex(vertex, by: transform)
                        if let attributes {
                            vertex.texcoord = attributes.texcoord
                            vertex.color = attributes.color
                        }
                        vertex.texcoord = [vertex.texcoord.y, uv]
                        return vertex
                    }
                    let sourceIndex = boundarySourceEdgeIndices[edgeIndex]
                    let attributes0 = sourceIndex.flatMap { index in
                        sourceEdgesByShape[i - 1].indices.contains(index) ? sourceVertices(
                            at: transform0(v0.position), transform0(v1.position), on: sourceEdgesByShape[i - 1][index]
                        ) : nil
                    }
                    let attributes1 = sourceIndex.flatMap { index in
                        sourceEdgesByShape[i].indices.contains(index) ? sourceVertices(
                            at: transform1(v0.position), transform1(v1.position), on: sourceEdgesByShape[i][index]
                        ) : nil
                    }
                    var vertices = [
                        transformedSectionVertex(
                            v0, by: transform0, sectionIndex: i - 1, uv: uvstart, attributes: attributes0?.0
                        ),
                        transformedSectionVertex(
                            v1, by: transform0, sectionIndex: i - 1, uv: uvstart, attributes: attributes0?.1
                        ),
                        transformedSectionVertex(
                            v1, by: transform1, sectionIndex: i, uv: uvend, attributes: attributes1?.1
                        ),
                        transformedSectionVertex(
                            v0, by: transform1, sectionIndex: i, uv: uvend, attributes: attributes1?.0
                        ),
                    ]
                    sharpenLoftNormals(&vertices, startNormal: startNormal, endNormal: endNormal)
                    var polygons = sidePolygons(
                        vertices,
                        inverted: direction.dot(shape0.faceNormal) < 0,
                        collapsing: i == collapsedSection || i - 1 == collapsedSection
                    )
                    if isFlatJoin {
                        polygons = polygons.flatteningNormals()
                    }
                    let edge = LineSegment(unchecked: v0.position, v1.position)
                    switch firstCapEdgeDirections[edge] {
                    case true?:
                        accumulatedSidePolygons += polygons.map { $0.inverted() }
                    case false?:
                        accumulatedSidePolygons += polygons
                    case nil:
                        let transformedEdge = LineSegment(
                            unchecked: transform0(v0.position),
                            transform0(v1.position)
                        )
                        if sidePolygonsFaceFilledArea(polygons, at: transformedEdge) == true {
                            accumulatedSidePolygons += polygons.inverted()
                        } else {
                            accumulatedSidePolygons += polygons
                        }
                    }
                }
                smoothing.append(
                    polygonStart ..< accumulatedSidePolygons.count,
                    start: curvestart && !isFlatJoin ? uvstart : nil,
                    end: curveend && !isFlatJoin ? uvend : nil,
                    at: shape0, in: &accumulatedSidePolygons
                )
                curvestart = true
                uvstart = uvend
            }
            if isClosed, let start = shapes.first {
                smoothing.close(at: start, in: &accumulatedSidePolygons)
            }
            if sectionTransforms == nil, useResolvedBoundary, !usesOriginalClosedBoundary,
               first?.hasCurvedPoints == true
            {
                let capPoints = firstCapPolygons.flatMap { $0.vertices.map(\.position) }
                accumulatedSidePolygons = accumulatedSidePolygons.insertingEdgePoints(
                    capPoints,
                    isCancelled: isCancelled
                )
            }
            polygons += accumulatedSidePolygons
            polygons = polygons.withVertexNormalsFacingPlane()
        } else {
            polygons = []
            let matched = RadialLoftContour.match(boundarySubshapes, in: shapes, isCancelled: isCancelled)
            matchedRadialContours = matched != nil
            for subshapes in matched ?? boundarySubshapes {
                var sidePolygons = [Polygon]()
                var uvx0 = contourOffsets?.first ?? 0
                let uvstep = Double(1) / Double(max(1, subshapes.count - 1))
                var smoothing = LoftNormalSmoothing()
                for i in subshapes.indices.dropFirst() where !isCancelled() {
                    let previous = subshapes[i - 1], shape = subshapes[i]
                    let uvx1 = contourOffsets?[i] ?? (uvx0 + uvstep)
                    if previous != shape {
                        let curvestart = i < 2 || previous != subshapes[i - 2]
                        let curveend = i == subshapes.count - 1 || shape != subshapes[i + 1]
                        let isFlatJoin = previous.sharesLoftPlane(with: shape)
                        let polygonStart = sidePolygons.count
                        loft(
                            unchecked: previous, shape,
                            curvestart: curvestart, curveend: curveend, isFlatJoin: isFlatJoin,
                            matchByIndex: matchedRadialContours,
                            uvstart: uvx0, uvend: uvx1,
                            material: material,
                            into: &sidePolygons,
                            isCancelled: isCancelled
                        )
                        smoothing.append(
                            polygonStart ..< sidePolygons.count,
                            start: curvestart && !isFlatJoin ? uvx0 : nil,
                            end: curveend && !isFlatJoin ? uvx1 : nil,
                            at: previous, in: &sidePolygons
                        )
                    }
                    uvx0 = uvx1
                }
                if isClosed, let start = subshapes.first {
                    smoothing.close(at: start, in: &sidePolygons)
                }
                polygons += sidePolygons.map { $0.inverted() }
            }
        }
        var lockedCapPolygons = Set<Polygon>()
        let shouldLockCapPolygons = canBuildMappedSides && firstBoundaryEdgeVertices != nil &&
            first?.hasRepairableCoincidentContours != false
        if !isClosed, let last = shapes.last {
            let startCap = sectionTransforms?.first.map {
                firstCapPolygons.mapVertices($0)
            } ?? firstCapPolygons
            polygons += startCap
            if shouldLockCapPolygons {
                lockedCapPolygons.formUnion(startCap)
            }
            let lastCapPolygons: [Polygon]
            if let sectionTransforms {
                if collapsedSection != nil {
                    lastCapPolygons = []
                } else {
                    let transform = sectionTransforms.last!
                    lastCapPolygons = firstCapPolygons.inverted().compactMap {
                        Polygon($0.vertices.map(transform), material: material)
                    }
                }
            } else if let prev = shapes.last(where: { $0 != last }) {
                let p0p1 = directionBetweenShapes(prev, last)
                lastCapPolygons = last.fillPolygons(material: material, isCancelled: isCancelled).map {
                    p0p1.dot($0.plane.normal) < 0 ? $0.inverted() : $0
                }
            } else {
                lastCapPolygons = []
            }
            polygons += lastCapPolygons
            if shouldLockCapPolygons {
                lockedCapPolygons.formUnion(lastCapPolygons)
            }
        }
        if collapsedSection != nil || preserveProfileVertices || matchedRadialContours, first?.isClosed == true {
            polygons = polygons.insertingEdgeVertices(
                with: polygons.holeEdges(isCancelled: isCancelled),
                isCancelled: isCancelled
            )
            if matchedRadialContours {
                // A point projected onto a cap edge can round differently from
                // the same point on the side wall.
                let openEdges = polygons.holeEdges(isCancelled: isCancelled)
                if !openEdges.isEmpty, !isCancelled() {
                    polygons = polygons.mergingVertices(
                        Set(openEdges.flatMap { [$0.start, $0.end] }),
                        withPrecision: epsilon,
                        isCancelled: isCancelled
                    )
                }
            }
        }
        polygons = polygons.withConsistentWinding(
            isLocked: { lockedCapPolygons.contains($0) },
            isCancelled: isCancelled
        )
        if !isClosed, canBuildMappedSides, let first, first.isClosed, first.windingRule != .default {
            // Caps join the walls around holes to their outer walls. Repair open edges before
            // using each separate solid's signed volume to orient it.
            polygons = Mesh(polygons).makeWatertight(isCancelled: isCancelled)
                .withConsistentWinding(isCancelled: isCancelled).polygons
        } else if isClosed, !preserveInnerShellWinding,
                  case let submeshIndices = polygons.groupedSubmeshIndices,
                  submeshIndices.count > 1
        {
            for indices in submeshIndices {
                let submesh = indices.map { polygons[$0] }
                if submesh.areWatertight, !submesh.arePlanar, submesh.signedVolume < 0 {
                    for index in indices {
                        polygons[index] = polygons[index].inverted()
                    }
                }
            }
        } else if polygons.signedVolume < 0 {
            polygons = polygons.inverted()
        }
        polygons = polygons.withVertexNormalsFacingPlane()
        switch faces {
        case .front, .default:
            return Mesh(
                unchecked: polygons,
                bounds: nil,
                bsp: nil,
                isConvex: false,
                isWatertight: nil,
                isPlanar: nil,
                submeshes: nil
            )
        case .back:
            return Mesh(
                unchecked: polygons.inverted(),
                bounds: nil,
                bsp: nil,
                isConvex: false,
                isWatertight: nil,
                isPlanar: nil,
                submeshes: nil
            )
        case .frontAndBack:
            return Mesh(
                unchecked: polygons + polygons.inverted(),
                bounds: nil,
                bsp: nil,
                isConvex: false,
                isWatertight: true,
                isPlanar: nil,
                submeshes: nil
            )
        }
    }

    /// Connects contours using the supplied section correspondence when available.
    /// Section transforms map vertices from the reference profile or the first contour.
    /// Contour offsets provide normalized distances for the side-wall texture coordinates.
    static func loft(
        _ shapes: [Path],
        contourOffsets: [Double]? = nil,
        faces: Faces,
        material: Material?,
        isConvex: Bool,
        isWatertight: Bool?,
        preserveInnerShellWinding: Bool,
        sectionTransforms: [(Vertex) -> Vertex]? = nil,
        reference: Path? = nil,
        preserveProfileVertices: Bool = false,
        isCancelled: CancellationHandler
    ) -> Mesh {
        if let sectionTransforms, let first = reference ?? shapes.first, !first.isEmpty {
            let (normalizedShapes, resolved, reoriented) = preserveProfileVertices ? ([first], false, false) :
                [first].normalizingCompoundPathsForLoft(isCancelled: isCancelled)
            let normalized = normalizedShapes.first ?? first
            return compoundLoft(
                originalShapes: shapes,
                contourOffsets: contourOffsets,
                boundarySubshapes: normalized.subpaths.map { [$0] },
                useResolvedBoundary: resolved,
                preserveInnerShellWinding: preserveInnerShellWinding,
                faces: faces,
                material: material,
                sectionTransforms: sectionTransforms,
                reference: reoriented && first.windingRule == .default ? normalized : first,
                preserveProfileVertices: preserveProfileVertices,
                isCancelled: isCancelled
            )
        }
        let hasExplicitWinding = shapes.contains { $0.windingRule != .default && $0.requiresFillResolution }
        if hasExplicitWinding, let first = shapes.first, shapes.allSatisfy({ $0 == first }) {
            return fill(first, faces: faces, material: material, isCancelled: isCancelled)
        }
        let (
            normalizedShapes,
            usesResolvedBoundary,
            reorientedNestedContours
        ) = shapes.normalizingCompoundPathsForLoft(isCancelled: isCancelled)
        var subpathCount = 0
        let arrayOfSubpaths: [[Path]] = normalizedShapes.map {
            let subpaths = $0.subpaths
            subpathCount = max(subpathCount, subpaths.count)
            return subpaths
        }
        var subshapes = Array(repeating: [Path](), count: subpathCount)
        for subpaths in arrayOfSubpaths {
            for (i, subpath) in subpaths.enumerated() {
                subshapes[i].append(subpath)
            }
        }
        if usesResolvedBoundary,
           hasExplicitWinding || !(preserveInnerShellWinding && reorientedNestedContours)
        {
            return compoundLoft(
                originalShapes: reorientedNestedContours && !hasExplicitWinding ? normalizedShapes : shapes,
                contourOffsets: contourOffsets,
                boundarySubshapes: subshapes,
                useResolvedBoundary: true,
                preserveInnerShellWinding: hasExplicitWinding,
                faces: faces,
                material: material,
                isCancelled: isCancelled
            )
        }
        if subpathCount > 1 {
            let shouldMapCompoundSides = normalizedShapes.first.map { first in
                normalizedShapes.allSatisfy { $0.sectionTransform(relativeTo: first) != nil }
            } ?? false
            guard shouldMapCompoundSides else {
                return Mesh.symmetricDifference(subshapes.map {
                    loft(
                        $0, contourOffsets: contourOffsets, faces: faces, material: material,
                        isConvex: false, isWatertight: nil, preserveInnerShellWinding: false,
                        isCancelled: isCancelled
                    )
                }, isCancelled: isCancelled)
            }
            return compoundLoft(
                originalShapes: normalizedShapes,
                contourOffsets: contourOffsets,
                boundarySubshapes: subshapes,
                useResolvedBoundary: false,
                preserveInnerShellWinding: preserveInnerShellWinding && reorientedNestedContours,
                faces: faces,
                material: material,
                isCancelled: isCancelled
            )
        }
        // TODO: could we split the extrusion at empty shapes instead?
        let contourOffsets = contourOffsets.map { values in
            normalizedShapes.indices.filter { !normalizedShapes[$0].isEmpty }.map { values[$0] }
        }
        let shapes = normalizedShapes.filter { !$0.isEmpty }
        guard let first = shapes.first, let last = shapes.last else {
            return .empty
        }
        var count = 1
        var prev = first
        for shape in shapes.dropFirst() where shape != prev {
            count += 1
            prev = shape
        }
        let allShapesAreClosed = shapes.allSatisfy(\.isClosed)
        // Shape is considered closed if path positions match, regardless of color, texcoords, etc
        let isClosed = allShapesAreClosed && first.points.map(\.position) == last.points.map(\.position)
        if count < 3, isClosed {
            return fill(first, faces: faces, material: material, isCancelled: isCancelled)
        }
        var polygons = [Polygon]()
        polygons.reserveCapacity(shapes.reduce(0) { $0 + $1.points.count })
        var isCapped = true
        if !isClosed {
            let facePolygons = first.facePolygons(material: material, isCancelled: isCancelled)
            if facePolygons.isEmpty {
                isCapped = isCapped && first.isClosed && first.hasZeroArea
            } else if let next = shapes.first(where: { $0 != first }) {
                let p0p1 = directionBetweenShapes(first, next)
                polygons += facePolygons.map {
                    p0p1.dot($0.plane.normal) >= 0 ? $0.inverted() : $0
                }
            }
        }
        var uvx0 = contourOffsets?.first ?? 0
        let uvstep = Double(1) / Double(count - 1)
        prev = first
        var curvestart = true
        var smoothing = LoftNormalSmoothing()
        for (i, shape) in shapes.enumerated().dropFirst() where !isCancelled() {
            let uvx1 = contourOffsets?[i] ?? (uvx0 + uvstep)
            if shape == prev {
                curvestart = false
                continue
            }
            var curveend = true
            if i < shapes.count - 1, shape == shapes[i + 1] {
                curveend = false
            }
            let isFlatJoin = prev.sharesLoftPlane(with: shape)
            let polygonStart = polygons.count
            loft(
                unchecked: prev, shape,
                curvestart: curvestart, curveend: curveend, isFlatJoin: isFlatJoin,
                uvstart: uvx0, uvend: uvx1,
                material: material,
                into: &polygons,
                isCancelled: isCancelled
            )
            smoothing.append(
                polygonStart ..< polygons.count,
                start: curvestart && !isFlatJoin ? uvx0 : nil,
                end: curveend && !isFlatJoin ? uvx1 : nil,
                at: prev, in: &polygons
            )
            prev = shape
            curvestart = true
            uvx0 = uvx1
        }
        if isClosed, !isCancelled() {
            smoothing.close(at: first, in: &polygons)
        }
        if !isClosed {
            let facePolygons = last.facePolygons(material: material, isCancelled: isCancelled)
            if facePolygons.isEmpty {
                isCapped = isCapped && last.isClosed && last.hasZeroArea
            } else if let prev = shapes.last(where: { $0 != last }) {
                let p0p1 = directionBetweenShapes(prev, last)
                polygons += facePolygons.map {
                    p0p1.dot($0.plane.normal) < 0 ? $0.inverted() : $0
                }
            }
        }
        let isSealed = isCapped && allShapesAreClosed
        switch faces {
        case .default where isSealed, .front:
            return Mesh(
                unchecked: polygons,
                bounds: nil, // TODO: can we calculate this efficiently?
                bsp: nil,
                isConvex: isConvex,
                isWatertight: isWatertight,
                isPlanar: nil,
                submeshes: nil // TODO: Can we calculate this efficiently?
            )
        case .back:
            return Mesh(
                unchecked: polygons.inverted(),
                bounds: nil, // TODO: can we calculate this efficiently?
                bsp: nil,
                isConvex: false,
                isWatertight: isWatertight,
                isPlanar: nil,
                submeshes: nil // TODO: Can we calculate this efficiently?
            )
        case .frontAndBack, .default:
            return Mesh(
                unchecked: polygons + polygons.inverted(),
                bounds: nil, // TODO: can we calculate this efficiently?
                bsp: nil,
                isConvex: false,
                isWatertight: true, // double sided shapes are always watertight
                isPlanar: nil,
                submeshes: nil // TODO: Can we calculate this efficiently?
            )
        }
    }

    /// Appends side polygons between two single-contour sections using geometric matching.
    static func loft(
        unchecked p0: Path, _ p1: Path,
        curvestart: Bool, curveend: Bool,
        isFlatJoin: Bool,
        matchByIndex: Bool = false,
        uvstart: Double, uvend: Double,
        material: Material?,
        into polygons: inout [Polygon],
        isCancelled: CancellationHandler
    ) {
        assert(p0.subpaths.count == 1)
        assert(p1.subpaths.count == 1)
        var p0 = p0, p1 = p1
        let direction = directionBetweenShapes(p0, p1)
        var n0 = p0.points.count < 2 ? direction : p0.faceNormal
        if direction.dot(n0) < 0 {
            p0 = p0.inverted()
            n0 = -n0
        }
        var n1 = p1.points.count < 2 ? direction : p1.faceNormal
        if direction.dot(n1) < 0 {
            p1 = p1.inverted()
            n1 = -n1
        }
        let normalizedDirection = direction.direction
        n0 = n0.direction ?? normalizedDirection ?? .unitZ
        n1 = n1.direction ?? normalizedDirection ?? n0
        var invert = false
        func orientNormals(_ polygon: Polygon) -> Polygon {
            isFlatJoin ? polygon.flatteningNormals() : polygon.withVertexNormalsFacingPlane()
        }
        func makePolygon(_ vertices: [Vertex]) -> Polygon? {
            Polygon(invert ? vertices.reversed() : vertices, material: material).map(orientNormals)
        }
        func addTriangulatedFace(_ vertices: [Vertex]) {
            polygons += triangulateVertices(
                vertices,
                plane: nil,
                isConvex: nil,
                sanitizeNormals: false,
                material: material,
                id: 0,
                isCancelled: isCancelled
            ).map(orientNormals)
        }
        var uvstart = uvstart, uvend = uvend
        var startNormal = curvestart ? nil : n0
        var endNormal = curveend ? nil : n1
        func addFace(_ a: Vertex, _ b: Vertex, _ c: Vertex, _ d: Vertex) {
            var vertices = [a, b, c, d]
            sharpenLoftNormals(&vertices, startNormal: startNormal, endNormal: endNormal)
            vertices[0].texcoord = [vertices[0].texcoord.y, uvstart]
            vertices[1].texcoord = [vertices[1].texcoord.y, uvstart]
            vertices[2].texcoord = [vertices[2].texcoord.y, uvend]
            vertices[3].texcoord = [vertices[3].texcoord.y, uvend]
            if vertices[0].position == vertices[1].position {
                vertices.remove(at: 0)
            } else if vertices[2].position == vertices[3].position {
                vertices.remove(at: 3)
            } else {
                if vertices[0].position == vertices[3].position {
                    vertices[0].normal = vertices[0].normal + vertices[3].normal // auto-normalized
                    vertices.remove(at: 3)
                }
                if vertices[1].position == vertices[2].position {
                    vertices[1].normal = vertices[1].normal + vertices[2].normal // auto-normalized
                    vertices.remove(at: 2)
                }
            }
            guard !verticesAreDegenerate(vertices) else {
                // This is a hack to make the best of a bad edge case
                // TODO: find a better solution
                addTriangulatedFace(vertices)
                return
            }
            if vertices.count == 4 {
                let c = vertices[0], d = vertices[1], b = vertices[2], a = vertices[3]
                guard let bcd = makePolygon([b, c, d]) else {
                    addTriangulatedFace([c, d, b, a])
                    return
                }
                switch a.position.compare(with: bcd.plane) {
                case .coplanar, .spanning:
                    makePolygon([c, d, b, a]).map { polygons.append($0) } ??
                        addTriangulatedFace([c, d, b, a])
                case .back:
                    let split = [makePolygon([c, b, a]), bcd].compactMap { $0 }
                    split.count == 2 ? polygons += split : addTriangulatedFace([c, d, b, a])
                case .front:
                    let split = [makePolygon([c, d, a]), makePolygon([b, a, d])].compactMap { $0 }
                    split.count == 2 ? polygons += split : addTriangulatedFace([c, d, b, a])
                }
            } else if let polygon = makePolygon(vertices) {
                polygons.append(polygon)
            }
        }
        var e0 = p0.edgeVertices, e1 = p1.edgeVertices
        guard e0.count > 1 || e1.count > 1 else {
            return
        }
        var t0 = -p0.bounds.center, t1 = -p1.bounds.center
        var r = rotationBetweenNormalizedVectors(n1, n0)
        var closed0 = p0.isClosed, closed1 = p1.isClosed
        // e1 count must be > than e0, so swap everything if not
        if e0.count > e1.count {
            invert = !invert
            (t0, t1, r) = (t1, t0, -r)
            (e0, e1, uvstart, uvend) = (e1, e0, uvend, uvstart)
            (closed0, closed1) = (closed1, closed0)
            (startNormal, endNormal) = (endNormal, startNormal)
        }
        if e0.count == 1 {
            for j in stride(from: 0, to: e1.count, by: 2) {
                addFace(e0[0], e0[0], e1[j + 1], e1[j])
            }
            return
        }
        let shouldAlignClosedRings = !matchByIndex && closed0 && closed1 && abs(n0.dot(n1)) > 1 - epsilon
        if e0.count == e1.count, !shouldAlignClosedRings {
            for j in stride(from: 0, to: e0.count, by: 2) {
                addFace(e0[j], e0[j + 1], e1[j + 1], e1[j])
            }
            return
        }
        let fp0 = p0.flatteningPlane, fp1 = p1.flatteningPlane
        // Ensure edges have the same orientation
        if flattenedPointsAreClockwise(e0.map {
            fp0.flattenPoint($0.position)
        }) != flattenedPointsAreClockwise(e1.map {
            fp1.flattenPoint($0.position)
        }) {
            e0.reverse()
            // TODO: fix mirrored texture coords
        }
        if e0.count == e1.count {
            if shouldAlignClosedRings {
                let count = e0.count / 2
                var bestOffset = 0
                var bestDistance = Double.infinity
                let positions0 = stride(from: 0, to: e0.count, by: 2).map {
                    e0[$0].position.translated(by: t0)
                }
                let positions1 = stride(from: 0, to: e1.count, by: 2).map {
                    e1[$0].position.translated(by: t1).rotated(by: r)
                }
                for offset in 0 ..< count {
                    var distance = 0.0
                    for i in 0 ..< count {
                        distance += (positions0[i] - positions1[(i + offset) % count]).lengthSquared
                    }
                    if distance < bestDistance {
                        bestOffset = offset
                        bestDistance = distance
                    }
                }
                if bestOffset > 0 {
                    let index = bestOffset * 2
                    e1 = Array(e1[index ..< e1.count]) + Array(e1[0 ..< index])
                }
            }
            for j in stride(from: 0, to: e0.count, by: 2) {
                addFace(e0[j], e0[j + 1], e1[j + 1], e1[j])
            }
            return
        }
        let sparseCount = e0.count / 2
        let denseCount = e1.count / 2
        let sparsePositions = stride(from: 0, to: e0.count, by: 2).map {
            e0[$0].position.translated(by: t0)
        }
        var densePositions = stride(from: 0, to: e1.count, by: 2).map {
            e1[$0].position.translated(by: t1).rotated(by: r)
        }
        densePositions.append(e1.last!.position.translated(by: t1).rotated(by: r))

        func nearestSparseIndex(to point: Vector) -> Int {
            var closestIndex = 0
            var best = Double.infinity
            for i in 0 ..< sparseCount {
                let distanceSquared = (point - sparsePositions[i]).lengthSquared
                if distanceSquared < best {
                    closestIndex = i
                    best = distanceSquared
                }
            }
            return closestIndex
        }

        // Map dense vertices to nearest sparse vertices, then unwrap and
        // clamp the indices so correspondence never moves backwards
        var mapping = densePositions.map {
            nearestSparseIndex(to: $0)
        }
        if closed0, closed1 {
            let start = mapping[0]
            for j in 1 ..< denseCount {
                let expected = start + j * sparseCount / denseCount
                let wrapped = mapping[j] + sparseCount
                if abs(wrapped - expected) < abs(mapping[j] - expected) {
                    mapping[j] = wrapped
                }
                let lowerBound = start + sparseCount - (denseCount - j)
                mapping[j] = min(
                    mapping[j - 1] + 1,
                    max(lowerBound, mapping[j - 1], mapping[j])
                )
            }
            mapping[denseCount] = start + sparseCount
        } else {
            mapping[0] = 0
            for j in 1 ..< denseCount {
                let lowerBound = sparseCount - (denseCount - j)
                mapping[j] = min(
                    mapping[j - 1] + 1,
                    max(lowerBound, mapping[j - 1], mapping[j])
                )
            }
            mapping[denseCount] = sparseCount
        }

        for j in 0 ..< denseCount {
            let a = e1[j * 2], b = e1[j * 2 + 1]
            let start = mapping[j], end = mapping[j + 1]
            if start == end {
                let c = closed0 ? e0[(start % sparseCount) * 2] :
                    (start == sparseCount ? e0.last! : e0[start * 2])
                addFace(c, c, b, a)
                continue
            }
            assert(end == start + 1)
            let c = e0[(start % sparseCount) * 2]
            let d = e0[(start % sparseCount) * 2 + 1]
            addFace(c, d, b, a)
        }
    }

    static func build(
        _ shapes: some Collection<Path>,
        normalizePositions: Bool = true,
        using fn: @Sendable (Path) -> Mesh,
        isCancelled: CancellationHandler
    ) -> [Mesh] {
        var uniquePaths = [Path]()
        let indexesAndOffsets = shapes.map { path -> (Int, Vector) in
            let (p, offset) = normalizePositions ? path.withNormalizedPosition() : (path, .zero)
            if let index = uniquePaths.firstIndex(where: { p.isApproximatelyEqual(to: $0) }) {
                return (index, offset)
            }
            uniquePaths.append(p)
            return (uniquePaths.count - 1, offset)
        }
        let meshes = batch(uniquePaths, stride: 1) { paths -> [Mesh] in
            paths.map { isCancelled() ? .empty : fn($0) }
        }
        return isCancelled() ? [] : indexesAndOffsets.map { index, offset in
            meshes[index].translated(by: offset)
        }
    }
}

/// A closed contour that intersects each ray from its section center exactly once.
private struct RadialLoftContour {
    private struct Sample {
        let point: PathPoint
        let offset: Vector
        let angle: Double
    }

    private let path: Path
    private let samples: [Sample]
    private let isClockwise: Bool

    // Boolean tessellation can subdivide a straight edge differently on either side of the profile.
    private var cornerAngles: [Double] {
        samples.indices.compactMap { index in
            let previous = samples[(index + samples.count - 1) % samples.count].point
            let current = samples[index]
            let next = samples[(index + 1) % samples.count].point
            guard let edge = LineSegment(start: previous.position, end: next.position),
                  edge.intersects(current.point.position, includingEndpoints: false, distanceTolerance: 4 * epsilon)
            else { return current.angle }
            let t = (current.point.position - edge.start).dot(edge.direction) / edge.length
            let interpolated = previous.lerp(next, t)
            return current.point.color.isApproximatelyEqual(to: interpolated.color) &&
                current.point.texcoord.isApproximatelyEqual(to: interpolated.texcoord) ? nil : current.angle
        }
    }

    private init?(_ path: Path, center: Vector, normal: Vector, xAxis: Vector, yAxis: Vector) {
        guard path.isClosed, path.points.count > 3 else { return nil }
        self.path = path
        let isClockwise = path.faceNormal.dot(normal) < 0
        self.isClockwise = isClockwise
        let points = path.points.dropLast()
        let samples = (isClockwise ? Array(points.reversed()) : Array(points)).map { point in
            let offset = point.position - center
            let angle = atan2(offset.dot(yAxis), offset.dot(xAxis))
            let wrapped = abs(angle) < epsilon ? 0 : angle < 0 ? angle + 2 * .pi : angle
            return Sample(point: point, offset: offset, angle: wrapped)
        }
        let successors = samples.dropFirst() + samples.prefix(1)
        // Positive turns and one wrap ensure there is only one boundary point per ray.
        guard zip(samples, successors).allSatisfy({ $0.offset.cross($1.offset).dot(normal) > 0 }),
              zip(samples, successors).filter({ $0.angle > $1.angle }).count == 1,
              let start = samples.indices.min(by: { samples[$0].angle < samples[$1].angle })
        else { return nil }
        let ordered = Array(samples[start...] + samples[..<start])
        guard zip(ordered, ordered.dropFirst()).allSatisfy({ $1.angle - $0.angle > 2 * epsilon }),
              ordered[0].angle + 2 * .pi - ordered[ordered.count - 1].angle > 2 * epsilon
        else { return nil }
        self.samples = ordered
    }

    private func sampled(at angles: [Double], normal: Vector, xAxis: Vector, yAxis: Vector) -> Path? {
        var index = 0
        var points = angles.map { angle in
            while index < samples.count, samples[index].angle < angle - epsilon {
                index += 1
            }
            let next = samples[index % samples.count]
            if abs(next.angle - angle) <= epsilon {
                return next.point
            }
            let previous = index == 0 ? samples[samples.count - 1] : samples[index - 1]
            let ray = xAxis * cos(angle) + yAxis * sin(angle)
            let a = previous.offset.cross(ray).dot(normal)
            let b = next.offset.cross(ray).dot(normal)
            return previous.point.lerp(next.point, max(0, min(1, a / (a - b))))
        }
        guard let first = points.first else { return nil }
        points.append(first)
        if isClockwise { points.reverse() }
        let result = Path(points, windingRule: path.windingRule)
        return result.isClosed && result.subpaths.count == 1 && result.points.count == points.count ? result : nil
    }

    /// Share the angular breakpoints of both sections. Splitting the existing contour edges
    /// keeps the profiles intact and avoids pairing edges based on Boolean tessellation density.
    static func match(_ subshapes: [[Path]], in sections: [Path], isCancelled: CancellationHandler) -> [[Path]]? {
        guard sections.count == 2, subshapes.count > 1,
              subshapes.allSatisfy({ $0.count == sections.count }),
              subshapes.contains(where: { $0[0].points.count != $0[1].points.count }),
              let normal = sections[0].plane?.normal,
              let endPlane = sections[1].plane, normal.cross(endPlane.normal).isZero,
              let startPoint = sections[0].points.first, !endPlane.intersects(startPoint.position)
        else { return nil }
        let xAxis = normal.cross(abs(normal.x) < 0.9 ? .unitX : .unitY).normalized()
        let yAxis = normal.cross(xAxis)
        // Weight the boundary center by edge length so extra vertices and rotation
        // do not change the center shared by the outer wall and its holes.
        let centers = sections.map { section in
            var weightedCenter = Vector.zero
            var perimeter = 0.0
            for edge in section.orderedEdges {
                let length = edge.length
                weightedCenter += edge.start.lerp(edge.end, 0.5) * length
                perimeter += length
            }
            return weightedCenter / perimeter
        }
        var contours = [[Self]]()
        for subshape in subshapes {
            guard !isCancelled() else { return nil }
            let pair = zip(subshape, centers).compactMap {
                Self($0, center: $1, normal: normal, xAxis: xAxis, yAxis: yAxis)
            }
            guard pair.count == sections.count else { return nil }
            contours.append(pair)
        }
        let angles = contours.flatMap { $0.flatMap(\.cornerAngles) }.sorted()
        var uniqueAngles = [Double]()
        for angle in angles where uniqueAngles.last.map({ angle - $0 > epsilon }) ?? true {
            uniqueAngles.append(angle)
        }
        var result = [[Path]]()
        for pair in contours {
            guard !isCancelled() else { return nil }
            let paths = pair.compactMap { $0.sampled(at: uniqueAngles, normal: normal, xAxis: xAxis, yAxis: yAxis) }
            guard paths.count == sections.count else { return nil }
            result.append(paths)
        }
        return result
    }
}

private struct SendableMaterial: @unchecked Sendable {
    let value: Mesh.Material?

    init(_ value: Mesh.Material?) {
        self.value = value
    }
}

/// Blends side-wall normals at shared contours while preserving hard corners within each contour.
private struct LoftNormalSmoothing {
    private struct Wall {
        let polygons: Range<Int>
        // The wall's longitudinal texture coordinates identify its two contours.
        // A nil offset marks an end that does not participate in smoothing.
        let start: Double?
        let end: Double?
    }

    private struct Corner: Hashable {
        let position: Vector
        let normal: Vector

        init(_ vertex: Vertex) {
            self.position = vertex.position
            self.normal = vertex.normal
        }
    }

    private var first: Wall?
    private var last: Wall?

    mutating func append(
        _ range: Range<Int>, start: Double?, end: Double?,
        at contour: Path, in polygons: inout [Polygon]
    ) {
        let wall = Wall(polygons: range, start: start, end: end)
        if let last {
            blend(last, wall, at: contour, in: &polygons)
        } else {
            first = wall
        }
        last = wall
    }

    func close(at contour: Path, in polygons: inout [Polygon]) {
        if let first, let last, first.polygons != last.polygons {
            blend(last, first, at: contour, in: &polygons)
        }
    }

    private func blend(_ before: Wall, _ after: Wall, at contour: Path, in polygons: inout [Polygon]) {
        guard let end = before.end, let start = after.start, contour.points.count > 1 else { return }
        let sectionNormal = contour.faceNormal

        func wallNormals(in range: Range<Int>, at offset: Double) -> [Corner: Vector] {
            var normals = [Corner: Vector]()
            for polygon in polygons[range] {
                for vertex in polygon.vertices where vertex.texcoord.y == offset {
                    // Project into the plane perpendicular to the contour tangent. This
                    // follows the wall's slope without faceting a curved contour.
                    guard let tangent = sectionNormal.cross(vertex.normal).direction else { continue }
                    let face = polygon.plane.normal
                    guard let normal = (face - tangent * face.dot(tangent)).direction else { continue }
                    normals[Corner(vertex), default: .zero] += normal
                }
            }
            return normals
        }

        let incoming = wallNormals(in: before.polygons, at: end)
        let outgoing = wallNormals(in: after.polygons, at: start)
        var blended = [Corner: Vector]()
        for (corner, normal) in incoming {
            if let a = normal.direction, let b = outgoing[corner]?.direction {
                blended[corner] = (a + b).direction
            }
        }
        guard !blended.isEmpty else { return }
        for (range, offset) in [(before.polygons, end), (after.polygons, start)] {
            for i in range {
                let polygon = polygons[i]
                let vertices = polygon.vertices.map { vertex in
                    guard vertex.texcoord.y == offset, let normal = blended[Corner(vertex)] else {
                        return vertex
                    }
                    return vertex.withNormal(normal)
                }
                polygons[i] = Polygon(
                    unchecked: vertices, plane: polygon.plane, isConvex: polygon.isConvex,
                    sanitizeNormals: false, material: polygon.material, id: polygon.id
                )
            }
        }
    }
}

private extension Collection<Polygon> {
    /// Inserts matching vertices into polygon edges until the operation is cancelled.
    func insertingEdgePoints(
        _ points: [Vector],
        isCancelled: Euclid.CancellationHandler
    ) -> [Polygon] {
        let sortedPoints = Set(points).sorted()
        var result = [Polygon]()
        result.reserveCapacity(count)
        for (index, polygon) in enumerated() {
            guard !index.isMultiple(of: cancellationCheckInterval) || !isCancelled() else {
                return []
            }
            var polygon = polygon
            let bounds = polygon.bounds.inset(by: -epsilon)
            polygon.insertEdgePoints(
                sortedPoints.filter { bounds.intersects($0) },
                isCancelled: isCancelled
            )
            result.append(polygon)
        }
        return result
    }

    /// Flips back-facing vertex normals relative to each polygon's own face normal.
    func withVertexNormalsFacingPlane() -> [Polygon] {
        map { $0.withVertexNormalsFacingPlane() }
    }
}
