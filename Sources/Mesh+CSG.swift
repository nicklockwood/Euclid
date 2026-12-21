//
//  Mesh+CSG.swift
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

// Inspired by: https://github.com/evanw/csg.js

public extension Mesh {
    /// Callback used to cancel a long-running operation.
    /// - Returns: `true` if operation should be cancelled, or `false` otherwise.
    typealias CancellationHandler = Euclid.CancellationHandler

    /// Returns a new mesh representing the combined volume of the
    /// mesh parameter and the receiver, with inner faces removed.
    ///
    ///     +-------+            +-------+
    ///     |       |            |       |
    ///     |   A   |            |       |
    ///     |    +--+----+   =   |       +----+
    ///     +----+--+    |       +----+       |
    ///          |   B   |            |       |
    ///          |       |            |       |
    ///          +-------+            +-------+
    ///
    /// - Parameters:
    ///   - mesh: The mesh to form a union with.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the union of the input meshes.
    func union(_ mesh: Mesh, isCancelled: CancellationHandler = { false }) -> Mesh {
        let intersection = bounds.intersection(mesh.bounds)
        if intersection.isEmpty {
            return Mesh(
                unchecked: polygons + mesh.polygons,
                bounds: bounds.union(mesh.bounds),
                bsp: nil, // TODO: Is there a cheap way to calculate this?
                isConvex: false,
                isWatertight: watertightIfSet.flatMap { isWatertight in
                    mesh.watertightIfSet.map { $0 && isWatertight }
                },
                isPlanar: nil,
                submeshes: submeshesIfEmpty.flatMap { _ in
                    mesh.submeshesIfEmpty.map { _ in [self, mesh] }
                }
            )
        }
        let (absp, bbsp) = bsps(with: mesh, isCancelled)
        nonisolated(unsafe) var lhs: [Polygon] = [], rhs: [Polygon] = []
        inParallel({
            var aout: [Polygon] = []
            let ap = bbsp.clip(
                boundsTest(intersection, absp.boundary, &aout, isCancelled),
                .greaterThan,
                isCancelled
            )
            lhs = aout + ap
        }, {
            var bout: [Polygon] = []
            let bp = absp.clip(
                boundsTest(intersection, bbsp.boundary, &bout, isCancelled),
                .greaterThanEqual,
                isCancelled
            )
            rhs = bout + bp
        })
        let result = Mesh(
            unchecked: lhs + rhs,
            bounds: bounds.union(mesh.bounds),
            bsp: nil, // TODO: Is there a cheap way to calculate this?
            isConvex: false,
            isWatertight: nil,
            isPlanar: nil,
            submeshes: nil // TODO: can this be preserved?
        )
        guard absp.isComposite || bbsp.isComposite else { return result }
        return result.closingCuts(in: [self, mesh], isCancelled)
    }

    /// Efficiently forms a union from multiple meshes.
    /// - Parameters:
    ///   - meshes: A collection of meshes to be unioned.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the union of the input meshes.
    static func union(
        _ meshes: some Collection<Mesh>,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let meshes = meshes.filter { !$0.isEmpty }
        guard !meshes.isEmpty, !isCancelled() else {
            return .empty
        }

        // Divide the inputs into groups whose bounds overlap, so disjoint meshes
        // can be preserved without building BSPs or clipping their polygons.
        var remaining = Array(meshes.indices)
        var groups = [[Mesh]]()
        while !remaining.isEmpty {
            var group = [remaining.removeFirst()]
            var i = 0
            while i < remaining.count {
                if isCancelled() {
                    return .empty
                }
                if group.contains(where: {
                    meshes[$0].bounds.intersects(meshes[remaining[i]].bounds)
                }) {
                    group.append(remaining.remove(at: i))
                    // The new mesh may overlap one that was previously skipped.
                    i = 0
                } else {
                    i += 1
                }
            }
            groups.append(group.sorted().map { meshes[$0] })
        }

        let unions = groups.map { meshes -> Mesh in
            switch meshes.count {
            case 1:
                return meshes[0]
            case 2:
                return meshes[0].union(meshes[1], isCancelled: isCancelled)
            default:
                break
            }

            // Clip every original operand against every other original operand.
            // Using a partially unioned, potentially non-watertight intermediate
            // mesh as a BSP here can leave internal fragments behind.
            let bsps = meshes.map { BSP($0, isCancelled) }
            guard !isCancelled() else {
                return .empty
            }
            var polygons = [Polygon]()
            for i in meshes.indices {
                var outside = bsps[i].boundary
                for j in meshes.indices where i != j {
                    if isCancelled() {
                        return .empty
                    }
                    let intersection = meshes[i].bounds.intersection(meshes[j].bounds)
                    guard !intersection.isEmpty else {
                        continue
                    }
                    var nonintersecting = [Polygon]()
                    let intersecting = boundsTest(
                        intersection,
                        outside,
                        &nonintersecting,
                        isCancelled
                    )
                    outside = nonintersecting + bsps[j].clip(
                        intersecting,
                        i < j ? .greaterThan : .greaterThanEqual,
                        isCancelled
                    )
                    if outside.isEmpty {
                        break
                    }
                }
                polygons += outside
            }
            guard !isCancelled() else {
                return .empty
            }
            let result = Mesh(
                unchecked: polygons,
                bounds: meshes.dropFirst().reduce(into: meshes[0].bounds) {
                    $0.formUnion($1.bounds)
                },
                bsp: nil,
                isConvex: false,
                isWatertight: nil,
                isPlanar: nil,
                submeshes: nil
            )
            guard bsps.contains(where: \.isComposite) else { return result }
            return result.closingCuts(in: meshes, isCancelled)
        }
        return isCancelled() ? .empty : .merge(unions)
    }

    /// Returns a new mesh created by subtracting the volume of the
    /// mesh parameter from the receiver.
    ///
    ///     +-------+            +-------+
    ///     |       |            |       |
    ///     |   A   |            |       |
    ///     |    +--+----+   =   |    +--+
    ///     +----+--+    |       +----+
    ///          |   B   |
    ///          |       |
    ///          +-------+
    ///
    /// - Parameters:
    ///   - mesh: The mesh to subtract from this one.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the result of the subtraction.
    func subtracting(_ mesh: Mesh, isCancelled: CancellationHandler = { false }) -> Mesh {
        let intersection = bounds.intersection(mesh.bounds)
        guard !intersection.isEmpty else {
            return self
        }
        return clippingSolids(with: mesh, isCancelled: isCancelled) { a, b in
            a.subtractingSolid(b, isCancelled: isCancelled)
        }
    }

    /// Efficiently gets the difference between multiple meshes.
    /// - Parameters:
    ///   - meshes: An ordered collection of meshes. All but the first will be subtracted from the first.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the difference between the meshes.
    static func difference(
        _ meshes: some Collection<Mesh>,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        reduce(meshes, using: { $0.subtracting($1, isCancelled: $2) }, isCancelled)
    }

    /// Returns a new mesh reprenting only the volume exclusively occupied by
    /// one shape or the other, but not both.
    ///
    ///     +-------+            +-------+
    ///     |       |            |       |
    ///     |   A   |            |       |
    ///     |    +--+----+   =   |    ++++----+
    ///     +----+--+    |       +----++++    |
    ///          |   B   |            |       |
    ///          |       |            |       |
    ///          +-------+            +-------+
    ///
    /// - Parameters:
    ///   - mesh: The mesh to be XORed with this one.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the XOR of the meshes.
    func symmetricDifference(_ mesh: Mesh, isCancelled: CancellationHandler = { false }) -> Mesh {
        let intersection = bounds.intersection(mesh.bounds)
        guard !intersection.isEmpty else {
            return merge(mesh)
        }
        let (absp, bbsp) = bsps(with: mesh, isCancelled)
        nonisolated(unsafe) var lhs: [Polygon] = [], rhs: [Polygon] = []
        inParallel({
            var aout: [Polygon] = []
            let ap = boundsTest(intersection, absp.boundary, &aout, isCancelled)
            let (ap1, ap2) = bbsp.split(ap, .greaterThan, .lessThan, isCancelled)
            lhs = aout + ap1 + ap2.inverted()
        }, {
            var bout: [Polygon] = []
            let bp = boundsTest(intersection, bbsp.boundary, &bout, isCancelled)
            let (bp2, bp1) = absp.split(bp, .greaterThan, .lessThan, isCancelled)
            rhs = bout + bp2 + bp1.inverted()
        })

        let result = Mesh(
            unchecked: lhs + rhs,
            bounds: nil, // TODO: is there a way to efficiently preserve this?
            bsp: nil, // TODO: Is there a cheap way to calculate this?
            isConvex: false,
            isWatertight: nil,
            isPlanar: nil,
            submeshes: nil // TODO: can this be preserved?
        )
        guard absp.isComposite || bbsp.isComposite else { return result }
        return result.closingCuts(in: [self, mesh], isCancelled)
    }

    /// Efficiently XORs multiple meshes.
    /// - Parameters:
    ///   - meshes: A collection of meshes to be XORed.
    ///   - isCancelled: Callback used to cancel the operation
    /// - Returns: A new mesh representing the XOR of the meshes.
    static func symmetricDifference(
        _ meshes: some Collection<Mesh>,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        merge(meshes, using: { $0.symmetricDifference($1, isCancelled: $2) }, isCancelled)
    }

    /// Returns a new mesh representing the volume shared by both the mesh
    /// parameter and the receiver. If these do not intersect, an empty mesh will be returned.
    ///
    ///     +-------+
    ///     |       |
    ///     |   A   |
    ///     |    +--+----+   =   +--+
    ///     +----+--+    |       +--+
    ///          |   B   |
    ///          |       |
    ///          +-------+
    ///
    /// - Parameters:
    ///   - mesh: The mesh to be intersected with this one.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the intersection of the meshes.
    func intersection(_ mesh: Mesh, isCancelled: CancellationHandler = { false }) -> Mesh {
        let intersection = bounds.intersection(mesh.bounds)
        guard !intersection.isEmpty else {
            return .empty
        }
        return clippingSolids(with: mesh, pairwise: true, isCancelled: isCancelled) { a, b in
            a.intersectingSolid(b, isCancelled: isCancelled)
        }
    }

    /// Efficiently computes the intersection of multiple meshes.
    /// - Parameters:
    ///   - meshes: A collection of meshes to be intersected.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the intersection of the meshes.
    static func intersection(
        _ meshes: some Collection<Mesh>,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let head = meshes.first ?? .empty, tail = meshes.dropFirst()
        let bounds = tail.reduce(into: head.bounds) { $0.formUnion($1.bounds) }
        if bounds.isEmpty {
            return .empty
        }
        return tail.reduce(into: head) {
            guard !isCancelled() else { return }
            $0 = $0.intersection($1, isCancelled: isCancelled)
        }
    }

    /// Returns a new mesh that retains the shape of the receiver, but with
    /// the intersecting area colored using material from the parameter.
    ///
    ///     +-------+            +-------+
    ///     |       |            |       |
    ///     |   A   |            |       |
    ///     |    +--+----+   =   |    +--+
    ///     +----+--+    |       +----+--+
    ///          |   B   |
    ///          |       |
    ///          +-------+
    ///
    /// - Parameters:
    ///   - mesh: The mesh to be stencilled onto this one.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the result of stencilling.
    func stencil(_ mesh: Mesh, isCancelled: CancellationHandler = { false }) -> Mesh {
        let intersection = bounds.intersection(mesh.bounds)
        guard !intersection.isEmpty else {
            return self
        }
        var aout: [Polygon] = []
        let ap = boundsTest(bounds.intersection(mesh.bounds), polygons, &aout, isCancelled)
        let bsp = BSP(mesh, isCancelled)
        let (outside, inside) = bsp.split(ap, .greaterThan, .lessThanEqual, isCancelled)
        let material = mesh.polygons.first?.material
        return Mesh(
            unchecked: aout + outside + inside.mapMaterials { _ in material },
            bounds: bounds,
            bsp: nil, // TODO: Would it be safe to keep this?
            isConvex: isKnownConvex,
            isWatertight: nil, // TODO: figure out why stencil creates holes
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    /// Efficiently performs a stencil with multiple meshes.
    /// - Parameters:
    ///   - meshes: An ordered collection of meshes. All but the first will be stencilled onto the first.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the result of stencilling.
    static func stencil(
        _ meshes: some Collection<Mesh>,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        reduce(meshes, using: { $0.stencil($1, isCancelled: $2) }, isCancelled)
    }

    /// Returns a new mesh representing a convex hull around the
    /// mesh parameter and the receiver, with inner faces removed.
    ///
    ///     +-------+           +-------+
    ///     |       |           |        \
    ///     |   A   |           |         \
    ///     |   +---+---+   =   |          +
    ///     +---+---+   |       +          |
    ///         |   B   |        \         |
    ///         |       |         \        |
    ///         +-------+          +-------+
    ///
    /// - Parameters:
    ///   - mesh: The mesh to form a hull with.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the convex hull around the inputs.
    func convexHull(with mesh: Mesh, isCancelled: CancellationHandler = { false }) -> Mesh {
        .convexHull(of: [self, mesh], isCancelled: isCancelled)
    }

    /// Efficiently computes the convex hull of one or more meshes.
    /// - Parameters:
    ///   - meshes: A collection of meshes to compute a hull around.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the convex hull around the inputs.
    static func convexHull(
        of meshes: some Collection<Mesh>,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let meshes = meshes.filter { !$0.isEmpty }
        if meshes.count == 1, let mesh = meshes.first,
           mesh.isKnownConvex, mesh.isWatertight
        {
            return mesh
        }
        var verticesByPosition = [Vector: [HullVertexMatch]]()
        for mesh in meshes {
            for (index, polygon) in mesh.polygons.enumerated() {
                if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                    return .empty
                }
                for vertex in polygon.vertices {
                    // Face normals distinguish UV seams even when vertex normals are smooth.
                    verticesByPosition[vertex.position, default: []].append(HullVertexMatch(
                        faceNormal: polygon.plane.normal,
                        material: polygon.material,
                        vertex: vertex,
                        weight: 1
                    ))
                }
            }
        }
        return convexHull(of: verticesByPosition, material: nil, isCancelled)
    }

    /// Computes the convex hull of a set of polygons.
    /// - Parameters:
    ///   - polygons: A collection of polygons to compute a hull around.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the convex hull around the inputs.
    static func convexHull(
        of polygons: some Collection<Polygon>,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let polygons = Array(polygons)
        let verticesByPosition = polygons.needsHullNormalReconstruction ?
            polygons.hullVertexMatchesByPosition() :
            polygons.hullVertexMatchesByPositionWithoutReconstruction()
        return convexHull(of: verticesByPosition, material: nil, isCancelled)
    }

    /// Computes the convex hull of a set of paths.
    /// - Parameters:
    ///   - paths: A set of paths to compute the hull around.
    ///   - material: An optional material to apply to the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func convexHull(
        of paths: some Collection<Path>,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        convexHull(of: paths.map { (path: $0, material: material) }, isCancelled: isCancelled)
    }

    /// Computes the convex hull of paths with individual materials.
    /// - Parameters:
    ///   - paths: A collection of paths paired with their optional materials.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the convex hull around the inputs.
    static func convexHull(
        of paths: some Collection<(path: Path, material: Material?)>,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let vertices = paths.lazy.flatMap { operand in
            operand.path.edgeVertices.lazy.map { (vertex: $0, material: operand.material) }
        }
        let hull = convexHull(of: vertices, isCancelled)
        guard !hull.isEmpty, paths.count > 1,
              let profile = paths.first(where: {
                  $0.path.isClosed && $0.path.points.count > 3 && $0.path.subpaths.count == 1
              }),
              let plane = profile.path.plane
        else {
            return hull
        }
        let points = paths.filter { $0.path.points.count == 1 }
        guard points.count == paths.count - 1 else {
            return hull
        }
        let pointsBySide = Dictionary(grouping: points) { $0.path.points[0].compare(with: plane) }
        guard pointsBySide[.coplanar] == nil else {
            return hull
        }
        let sideMaterials: [PlaneComparison: Material?] = pointsBySide.compactMapValues { points in
            let material = points[0].material
            return points.dropFirst().allSatisfy { $0.material == material } ? .some(material) : nil
        }
        return hull.withProfileHullShading(
            profile: profile.path, plane: plane,
            capMaterial: profile.material, sideMaterials: sideMaterials, isCancelled: isCancelled
        )
    }

    /// Computes the convex hull of a set of path points.
    /// - Parameters:
    ///   - points: A set of path points to compute the hull around.
    ///   - material: An optional material to apply to the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Note: The curvature of the point is currently ignored when calculating hull surface normals.
    static func convexHull(
        of points: some Collection<PathPoint>,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        convexHull(of: points.map(Vertex.init), material: material, isCancelled: isCancelled)
    }

    /// Computes the convex hull of a set of vertices.
    /// - Parameters:
    ///   - vertices: A set of vertices to compute the hull around.
    ///   - material: An optional material to apply to the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func convexHull(
        of vertices: some Collection<Vertex>,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        convexHull(of: vertices.lazy.map { (vertex: $0, material: material) }, fallbackMaterial: material, isCancelled)
    }

    /// Computes the convex hull of a set of points.
    /// - Parameters:
    ///   - points: An set of points to compute the hull around.
    ///   - material: An optional material to apply to the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func convexHull(
        of points: some Collection<Vector>,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        convexHull(
            of: Dictionary(points.map { ($0, []) }, uniquingKeysWith: { $1 }),
            material: material,
            isCancelled
        )
    }

    /// Computes the convex hull of a set of line segments.
    /// - Parameters:
    ///   - edges: A set of line segments to compute the hull around.
    ///   - material: An optional material to apply to the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    static func convexHull(
        of edges: some Collection<LineSegment>,
        material: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        convexHull(of: edges.flatMap { [$0.start, $0.end] }, material: material, isCancelled: isCancelled)
    }

    /// Returns a new mesh representing the Minkowski sum of the
    /// mesh parameter and the receiver.
    ///
    ///     __                     ________
    ///    /A \                   /        \
    ///    \__/  +-------+   =   +          +
    ///          |       |       |          |
    ///          |   B   |       |          |
    ///          |       |       |          |
    ///          +-------+       +          +
    ///                           \________/
    ///
    /// - Parameters:
    ///   - mesh: The mesh to form a sum with.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the Minkowski sum of the input meshes.
    func minkowskiSum(with mesh: Mesh, isCancelled: CancellationHandler = { false }) -> Mesh {
        if isEmpty {
            return mesh
        } else if mesh.isEmpty {
            return self
        }
        if mesh.isConvex(isCancelled: isCancelled) {
            guard isConvex(isCancelled: isCancelled) else {
                // Preserve concavity
                return mesh.minkowskiSum(with: self, isCancelled: isCancelled)
            }
            if polygons.count < mesh.polygons.count {
                return mesh.minkowskiSum(with: self, isCancelled: isCancelled)
            }
            let vertices = Set(mesh.polygons.flatMap {
                $0.vertices.map { Vertex($0.position, color: $0.color) }
            }).sorted(by: { $0.position < $1.position })
            let meshes = vertices.compactMap { vertex -> Mesh? in
                guard !isCancelled() else { return nil }
                return translated(by: vertex.position).mapVertexColors { $0 * vertex.color }
            }
            return .convexHull(of: meshes, isCancelled: isCancelled)
        }
        return .union([mesh.translated(by: bounds.center)] + mesh.polygons.map {
            isCancelled() ? .empty : minkowskiSum(with: $0, isCancelled: isCancelled)
        }, isCancelled: isCancelled)
    }

    /// Efficiently computes the Minkowski sum of two or more meshes.
    /// - Parameters:
    ///   - meshes: A collection of meshes to compute the sum of.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the Minkowski sum of all the inputs.
    static func minkowskiSum(
        of meshes: some Collection<Mesh>,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let meshes = meshes.sorted {
            if $0.polygons.count != $1.polygons.count {
                return $0.polygons.count > $1.polygons.count
            }
            return $0.bounds.size < $1.bounds.size
        }
        guard let first = meshes.first else {
            return .empty
        }
        return first.minkowskiSum(
            with: .minkowskiSum(of: meshes.dropFirst(), isCancelled: isCancelled),
            isCancelled: isCancelled
        )
    }

    /// Computes the minkowskiSum sum of the receiver with the specified path.
    /// - Parameters:
    ///   - path: A ``Path`` with which to sum the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the Minkowski sum of all the inputs.
    func minkowskiSum(with path: Path, isCancelled: CancellationHandler = { false }) -> Mesh {
        guard let point = path.points.first else {
            return .empty
        }
        let subpaths = path.subpaths
        if subpaths.count > 1 {
            return .union(subpaths.map {
                minkowskiSum(with: $0, isCancelled: isCancelled)
            }, isCancelled: isCancelled)
        }
        let color = point.color ?? .white
        var a = translated(by: point.position).mapVertexColors { $0 * color }
        guard path.points.count > 1 else {
            return a
        }
        return .union(path.points.dropFirst().map { point in
            if isCancelled() { return .empty }
            let color = point.color ?? .white
            let b = translated(by: point.position).mapVertexColors { $0 * color }
            defer { a = b }
            return .convexHull(of: [a, b], isCancelled: isCancelled)
        }, isCancelled: isCancelled)
    }

    /// Computes the Minkowski sum of the receiver and a polygon.
    /// - Parameters:
    ///   - polygon: The polygon with which to sum the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the Minkowski sum of the inputs.
    func minkowskiSum(
        with polygon: Polygon,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        guard !isCancelled() else {
            return .empty
        }
        guard polygon.isConvex else {
            return .union(polygon.tessellate(isCancelled: isCancelled).map {
                minkowskiSum(with: $0, isCancelled: isCancelled)
            }, isCancelled: isCancelled)
        }
        return .convexHull(of: polygon.vertices.map { vertex in
            translated(by: vertex.position).mapVertexColors { $0 * vertex.color }
        }, isCancelled: isCancelled)
    }

    /// Computes the minkowskiSum sum of the receiver with the specified edge.
    /// - Parameters:
    ///   - edge: A ``LineSegment`` with which to sum the mesh.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the Minkowski sum of the inputs.
    func minkowskiSum(
        with edge: LineSegment,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        .convexHull(of: [
            translated(by: edge.start),
            translated(by: edge.end),
        ], isCancelled: isCancelled)
    }

    /// Returns a new mesh representing the Minkowski difference of the
    /// mesh parameter and the receiver.
    ///
    ///     __
    ///    /A \
    ///    \__/  +-------+        ____
    ///          |       |       |    |
    ///          |   B   |   =   |    |
    ///          |       |       |____|
    ///          +-------+
    ///
    /// - Parameters:
    ///   - mesh: The mesh to subtract the receiver from.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh representing the Minkowski difference of the input meshes.
    func minkowskiDifference(from mesh: Mesh, isCancelled: CancellationHandler = { false }) -> Mesh {
        if isEmpty {
            return mesh
        } else if mesh.isEmpty {
            return .empty
        }
        return .difference([mesh.translated(by: -bounds.center)] + mesh.polygons.map {
            isCancelled() ? .empty : minkowskiSum(with: $0, isCancelled: isCancelled)
        }, isCancelled: isCancelled)
    }

    /// Split the mesh along a plane.
    /// - Parameters:
    ///   - plane: The ``Plane`` to split the mesh along.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A pair of meshes representing the parts in front of and behind the plane respectively.
    /// - Note: If the plane and mesh do not intersect, one of the returned meshes will be `nil`.
    func split(
        along plane: Plane,
        isCancelled: CancellationHandler = { false }
    ) -> (front: Mesh?, back: Mesh?) {
        switch bounds.compare(with: plane) {
        case .front:
            return (self, nil)
        case .back:
            return (nil, self)
        case .spanning, .coplanar:
            var id = 0
            var coplanar = [Polygon](), front = [Polygon](), back = [Polygon]()
            for polygon in polygons {
                polygon.split(along: plane, &coplanar, &front, &back, &id, isCancelled)
            }
            for polygon in coplanar {
                plane.normal.dot(polygon.plane.normal) > 0 ?
                    front.append(polygon) : back.append(polygon)
            }
            if front.isEmpty {
                return (nil, self)
            } else if back.isEmpty {
                return (self, nil)
            }
            return (
                Mesh(
                    unchecked: front,
                    bounds: nil,
                    bsp: nil, // TODO: can we compute this cheaply?
                    isConvex: isKnownConvex,
                    isWatertight: nil,
                    isPlanar: planarIfSet == true ? true : nil,
                    submeshes: nil
                ),
                Mesh(
                    unchecked: back,
                    bounds: nil,
                    bsp: nil, // TODO: can we compute this cheaply?
                    isConvex: isKnownConvex,
                    isWatertight: nil,
                    isPlanar: planarIfSet == true ? true : nil,
                    submeshes: nil
                )
            )
        }
    }

    /// Clip mesh to the specified plane and optionally fill sheared faces with specified material.
    /// - Parameters:
    ///   - plane: The plane to clip the mesh to
    ///   - fill: The material to fill the sheared face(s) with.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Note: Specifying nil for the fill material will leave the sheared face unfilled.
    func clipped(
        to plane: Plane,
        fill: Material? = nil,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        guard !polygons.isEmpty else {
            return self
        }
        switch bounds.compare(with: plane) {
        case .front:
            return self
        case .back:
            return .empty
        case .spanning, .coplanar:
            guard !isCancelled() else { return .empty }
            if fill != nil {
                let solids = overlappingSolids(isCancelled: isCancelled)
                if solids.count > 1 {
                    return .merge(solids.map { $0.clipped(to: plane, fill: fill, isCancelled: isCancelled) })
                }
            }
            // TODO: can we use BSP to improve perf here at all?
            var id = 0
            var coplanar = [Polygon](), front = [Polygon](), back = [Polygon]()
            for (index, polygon) in polygons.enumerated() {
                if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                    return .empty
                }
                polygon.split(along: plane, &coplanar, &front, &back, &id, isCancelled)
            }
            for polygon in coplanar where plane.normal.dot(polygon.plane.normal) > 0 {
                front.append(polygon)
            }
            let wasCancelled = isCancelled()
            let mesh = Mesh(
                unchecked: front,
                bounds: nil,
                bsp: nil, // TODO: can we compute this cheaply?
                isConvex: wasCancelled ? false : isKnownConvex,
                isWatertight: nil,
                isPlanar: planarIfSet == true ? true : nil,
                submeshes: !wasCancelled && isKnownConvex ? submeshesIfEmpty : nil
            )
            guard let material = fill, !mesh.isEmpty, !wasCancelled else {
                return mesh
            }
            // Project each corner of mesh bounds onto plane to find radius
            var radius = 0.0
            for corner in mesh.bounds.corners {
                let p = plane.nearestPoint(to: corner)
                radius = max(radius, p.lengthSquared)
            }
            radius = radius.squareRoot()
            // Create back face
            let rect = Polygon(
                unchecked: [
                    Vertex(unchecked: [-radius, radius], .unitZ, .zero, nil),
                    Vertex(unchecked: [-radius, -radius], .unitZ, [0, 1], nil),
                    Vertex(unchecked: [radius, -radius], .unitZ, [1, 1], nil),
                    Vertex(unchecked: [radius, radius], .unitZ, [1, 0], nil),
                ],
                normal: .unitZ,
                isConvex: true,
                sanitizeNormals: false,
                material: material
            )
            .rotated(by: rotationBetweenNormalizedVectors(.unitZ, -plane.normal))
            .translated(by: plane.normal * plane.w)
            let cap = BSP(self, isCancelled).clip([rect], .lessThanEqual, isCancelled)
            // A cap edge can span several cut edges, or vice versa.
            var polygons = mesh.polygons + cap
            let holes = polygons.holeEdges(isCancelled: isCancelled)
            if !holes.isEmpty {
                polygons = polygons.insertingEdgeVertices(with: holes, isCancelled: isCancelled)
                    .mergingVertices(withPrecision: epsilon, isCancelled: isCancelled)
            }
            guard !isCancelled() else { return mesh }
            return Mesh(
                unchecked: polygons,
                bounds: nil,
                bsp: nil,
                isConvex: isKnownConvex,
                isWatertight: holes.isEmpty ? true : nil,
                isPlanar: planarIfSet == true ? true : nil,
                submeshes: isKnownConvex ? submeshesIfEmpty : nil
            )
        }
    }

    /// Projects the mesh onto a plane and returns the outline of the covered area.
    /// - Parameters:
    ///   - plane: The plane on which the returned path lies in world coordinates.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: Closed outlines of the covered area, or line segments if the projection
    ///   collapses edge-on. Returns an empty path on cancellation.
    func projected(onto plane: Plane, isCancelled: CancellationHandler = { false }) -> Path {
        polygons.projected(onto: plane, isCancelled: isCancelled)
    }

    /// Returns the intersection of a solid mesh with a plane.
    /// - Parameters:
    ///   - plane: The plane on which the returned path lies in world coordinates.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: Closed outlines when the section has area. An intersection with no area
    ///   returns its segments and isolated points. A miss or cancellation returns an empty path.
    func intersection(with plane: Plane, isCancelled: CancellationHandler = { false }) -> Path {
        guard !isEmpty, !isCancelled(), bounds.distance(from: plane) <= planeEpsilon else { return .empty }
        // Clip a plane-aligned polygon large enough to cover the mesh.
        let radius = bounds.size.length
        guard let square = Polygon([
            Vector(-radius, -radius), Vector(radius, -radius),
            Vector(radius, radius), Vector(-radius, radius),
        ]) else { return .empty }
        let rectangle = square
            .rotated(by: rotationBetweenNormalizedVectors(.unitZ, plane.normal))
            .translated(by: bounds.center.projected(onto: plane))
        let section = BSP(self, isCancelled).clip([rectangle], .lessThanEqual, isCancelled)
            .projected(onto: plane, isCancelled: isCancelled)
        guard !isCancelled() else { return .empty }
        let preserveAttributes = hasVertexColors || hasVertexNormals
        guard section.isEmpty || preserveAttributes else { return section }

        let project = plane.makePointProjection()
        var segments = Set<LineSegment>()
        var points = Set<Vector>()
        var edges = [Path.BoundaryEdge]()
        for polygon in polygons {
            guard !isCancelled() else { return .empty }
            let hasColor = preserveAttributes && polygon.hasVertexColors
            for vertices in polygon.intersectionVertices(with: plane, isCancelled: isCancelled) {
                guard let first = vertices.first, let last = vertices.last else { continue }
                let start = project(first.position)._quantized()
                if section.isEmpty {
                    if vertices.count == 1 {
                        points.insert(start)
                    } else if let segment = LineSegment(undirected: start, project(last.position)._quantized()) {
                        segments.insert(segment)
                    }
                }
                if preserveAttributes {
                    var previous = first, position = start
                    for vertex in vertices.count == 1 ? vertices[...] : vertices.dropFirst() {
                        guard !isCancelled() else { return .empty }
                        let end = project(vertex.position)._quantized()
                        edges.append(.init(
                            start: position, end: end, sourceStart: previous, sourceEnd: vertex,
                            faceNormal: polygon.plane.normal, hasColor: hasColor
                        ))
                        previous = vertex
                        position = end
                    }
                }
            }
        }
        let outline = section.isEmpty ?
            Path(segments: segments, isolatedPoints: points, plane: plane, isCancelled: isCancelled) : section
        return outline.applyingBoundaryAttributes(from: edges, normal: plane.normal, isCancelled: isCancelled)
    }

    /// Computes a set of edges where the mesh intersects a plane.
    /// - Parameter plane: A ``Plane`` to test against the mesh.
    /// - Returns: A `Set` of ``LineSegment`` representing the polygon edges intersections.
    func edges(intersecting plane: Plane) -> Set<LineSegment> {
        var edges = Set<LineSegment>()
        for polygon in polygons {
            polygon.intersect(with: plane, segments: &edges)
        }
        return edges
    }

    /// Clip receiver to the specified mesh.
    /// - Parameters:
    ///   - mesh: The mesh to clip the receiver to.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Note: Unlike `subtracting()`, this method does not require the receiver to be watertight,
    ///   but also does not fill the hole(s) left behind by the clipping operation, and may expose backfaces.
    func clipped(to mesh: Mesh, isCancelled: CancellationHandler = { false }) -> Mesh {
        let intersection = bounds.intersection(mesh.bounds)
        guard !intersection.isEmpty else {
            return self
        }
        var aout: [Polygon] = []
        let ap = BSP(mesh, isCancelled).clip(
            boundsTest(intersection, polygons, &aout, isCancelled),
            .greaterThan,
            isCancelled
        )
        return Mesh(
            unchecked: aout + ap,
            bounds: nil,
            bsp: nil, // TODO: Is there a cheaper way to calculate this?
            isConvex: false,
            isWatertight: nil,
            isPlanar: planarIfSet == true ? true : nil,
            submeshes: nil
        )
    }

    /// Computes a set of edges where the mesh intersects another mesh.
    /// - Parameters:
    ///   - mesh: A ``Mesh`` to find the edge intersections with.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A `Set` of ``LineSegment`` representing the polygon edge intersections.
    func edges(
        intersecting mesh: Mesh,
        isCancelled: CancellationHandler = { false }
    ) -> Set<LineSegment> {
        let intersection = bounds.intersection(mesh.bounds)
        guard !intersection.isEmpty else {
            return []
        }
        var a = self, b = mesh
        if a.polygons.count > b.polygons.count {
            (a, b) = (b, a)
        }
        let bsp = BSP(a, isCancelled)
        let polygons = boundsTest(intersection, b.polygons, isCancelled)
        let boundary = bsp.clip(polygons, .lessThan, isCancelled).holeEdges(isCancelled: isCancelled)
        return boundary.reconcilingIntersectionEdges(isCancelled: isCancelled)
    }

    /// Reflects each polygon of the mesh along a plane.
    /// - Parameter plane: The ``Plane`` against which the vertices are to be reflected.
    /// - Returns: A ``Mesh`` representing the reflected mesh.
    func reflected(along plane: Plane) -> Mesh {
        mapPolygons { $0.reflected(along: plane) }
    }
}

private extension Set<LineSegment> {
    /// Cancels internal edges left by cracks and T-junctions between clipped polygons.
    func reconcilingIntersectionEdges(isCancelled: CancellationHandler) -> Self {
        func toggleEdge(from start: Vector, to end: Vector, in edges: inout Set<LineSegment>) {
            guard let edge = LineSegment(undirected: start, end) else { return }
            if !edges.insert(edge).inserted { edges.remove(edge) }
        }

        guard !isCancelled() else { return [] }
        guard count > 1 else { return self }
        var positions = Set<Vector>()
        for (index, edge) in enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() { return [] }
            positions.insert(edge.start)
            positions.insert(edge.end)
        }
        var vertices = VertexSet(precision: epsilon)
        var snapped = [Vector: Vector]()
        // Choose a stable representative when several endpoints lie within the tolerance.
        for (index, point) in positions.sorted().enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() { return [] }
            snapped[point] = vertices.insert(Vertex(point)).position
        }
        var edges = Set<LineSegment>()
        var endpoints = Set<Vector>()
        for (index, edge) in enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() { return [] }
            let start = snapped[edge.start]!, end = snapped[edge.end]!
            toggleEdge(from: start, to: end, in: &edges)
        }
        for edge in edges {
            endpoints.insert(edge.start)
            endpoints.insert(edge.end)
        }
        let byX = endpoints.sorted { $0.x < $1.x }
        let byY = endpoints.sorted { $0.y < $1.y }
        let byZ = endpoints.sorted { $0.z < $1.z }
        var result = Set<LineSegment>()
        for edge in edges {
            guard !isCancelled() else { return [] }
            let size = edge.bounds.size
            let bounds = edge.bounds.inset(by: -epsilon)
            let (ordered, axis): ([Vector], KeyPath<Vector, Double>) = if size.x >= size.y, size.x >= size.z {
                (byX, \.x)
            } else if size.y >= size.z {
                (byY, \.y)
            } else {
                (byZ, \.z)
            }
            let minimum = bounds.min[keyPath: axis], maximum = bounds.max[keyPath: axis]
            var lower = 0, upper = ordered.count
            while lower < upper {
                let middle = lower + (upper - lower) / 2
                if ordered[middle][keyPath: axis] < minimum {
                    lower = middle + 1
                } else {
                    upper = middle
                }
            }
            var cuts = [Vector]()
            for (index, point) in ordered[lower...].enumerated() {
                if index.isMultiple(of: cancellationCheckInterval), isCancelled() { return [] }
                if point[keyPath: axis] > maximum { break }
                if bounds.intersects(point), edge.intersects(point, includingEndpoints: false) {
                    cuts.append(point)
                }
            }
            let direction = edge.direction
            cuts.sort { ($0 - edge.start).dot(direction) < ($1 - edge.start).dot(direction) }
            var start = edge.start
            for cut in cuts {
                toggleEdge(from: start, to: cut, in: &result)
                start = cut
            }
            toggleEdge(from: start, to: edge.end, in: &result)
        }
        return isCancelled() ? [] : result
    }
}

private func boundsTest(
    _ bounds: Bounds,
    _ polygons: [Polygon],
    _ isCancelled: CancellationHandler
) -> [Polygon] {
    var result = [Polygon]()
    for (index, polygon) in polygons.enumerated() {
        if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
            return []
        }
        if polygon.bounds.intersects(bounds) {
            result.append(polygon)
        }
    }
    return result
}

private func boundsTest(
    _ bounds: Bounds,
    _ polygons: [Polygon],
    _ out: inout [Polygon],
    _ isCancelled: CancellationHandler
) -> [Polygon] {
    var result = [Polygon]()
    for (index, polygon) in polygons.enumerated() {
        if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
            return []
        }
        if polygon.bounds.intersects(bounds) {
            result.append(polygon)
        } else {
            out.append(polygon)
        }
    }
    return result
}

private extension Mesh {
    /// A cut needs a separate cap on each independent shell. A cutter, however,
    /// removes its occupied volume only once, even where two of its shells overlap.
    func clippingSolids(
        with mesh: Mesh,
        pairwise: Bool = false,
        isCancelled: CancellationHandler,
        _ operation: (Mesh, Mesh) -> Mesh
    ) -> Mesh {
        let lhs = overlappingSolids(isCancelled: isCancelled)
        let rhs = mesh.overlappingSolids(isCancelled: isCancelled)
        guard !isCancelled() else { return .empty }
        if lhs.isEmpty, rhs.isEmpty { return operation(self, mesh) }
        if pairwise, self == mesh { return self }
        var results = [Mesh]()
        var seen = Set<Mesh>()
        for a in lhs.isEmpty ? [self] : lhs {
            for b in pairwise && !rhs.isEmpty ? rhs : [mesh] {
                guard !isCancelled() else { return .empty }
                let result = operation(a, b)
                guard !result.isEmpty else { continue }
                // An operand fully inside two shells can produce the same intersection twice.
                if pairwise, !seen.insert(result).inserted { continue }
                results.append(result.closingCuts(in: [a, b], isCancelled))
            }
        }
        return isCancelled() ? .empty : .merge(results)
    }

    func subtractingSolid(_ mesh: Mesh, isCancelled: CancellationHandler) -> Mesh {
        let intersection = bounds.intersection(mesh.bounds)
        guard !intersection.isEmpty else { return self }
        let (absp, bbsp) = bsps(with: mesh, isCancelled)
        nonisolated(unsafe) var lhs: [Polygon] = [], rhs: [Polygon] = []
        inParallel({
            var aout: [Polygon] = []
            let ap = bbsp.clip(
                boundsTest(intersection, polygons, &aout, isCancelled),
                .greaterThan,
                isCancelled
            )
            lhs = aout + ap
        }, {
            let bp = absp.clip(
                boundsTest(intersection, bbsp.boundary, isCancelled),
                .lessThan,
                isCancelled
            )
            rhs = bp.inverted()
        })
        return Mesh(
            unchecked: lhs + rhs,
            bounds: nil, // TODO: is there a way to preserve this efficiently?
            bsp: nil, // TODO: Is there a cheap way to calculate this?
            isConvex: false,
            isWatertight: nil,
            isPlanar: planarIfSet == true ? true : nil,
            submeshes: nil // TODO: can this be preserved?
        )
    }

    func intersectingSolid(_ mesh: Mesh, isCancelled: CancellationHandler) -> Mesh {
        let intersection = bounds.intersection(mesh.bounds)
        guard !intersection.isEmpty else { return .empty }
        nonisolated(unsafe) var lhs: [Polygon] = [], rhs: [Polygon] = []
        inParallel({
            lhs = BSP(mesh, isCancelled).clip(
                boundsTest(intersection, self.polygons, isCancelled),
                .lessThan,
                isCancelled
            )
        }, {
            rhs = BSP(self, isCancelled).clip(
                boundsTest(intersection, mesh.polygons, isCancelled),
                .lessThanEqual,
                isCancelled
            )
        })
        let isConvex = isKnownConvex && mesh.isKnownConvex
        // Separate clipping passes can leave shared corners at slightly different positions
        let polygons = isConvex ? (lhs + rhs).mergingVertices(
            withPrecision: epsilon,
            isCancelled: isCancelled
        ) : lhs + rhs
        return isCancelled() ? .empty : Mesh(
            unchecked: polygons,
            bounds: nil, // TODO: is there a way to efficiently preserve this?
            bsp: nil, // TODO: Is there a cheap way to calculate this?
            isConvex: isConvex,
            isWatertight: nil,
            isPlanar: planarIfSet.flatMap { lhs in
                mesh.planarIfSet.map { rhs in lhs || rhs }
            },
            submeshes: nil // TODO: can this be preserved?
        )
    }

    /// Reconcile the two sides of each cut before combining the solids. Repairing
    /// the merged mesh could weld independent caps together or fill an open input.
    func closingCuts(in operands: [Mesh], _ isCancelled: CancellationHandler) -> Mesh {
        guard !isCancelled(), !isWatertight, operands.allSatisfy(\.isWatertight) else { return self }
        return makeWatertight(isCancelled: isCancelled)
    }

    func bsps(with mesh: Mesh, _ isCancelled: CancellationHandler) -> (BSP, BSP) {
        nonisolated(unsafe) var absp, bbsp: BSP!
        inParallel({
            absp = BSP(self, isCancelled)
        }, {
            bbsp = BSP(mesh, isCancelled)
        })
        return (absp, bbsp)
    }

    /// Merge all the meshes into a single mesh using fn
    static func merge(
        _ meshes: some Collection<Mesh>,
        using fn: (Mesh, Mesh, CancellationHandler) -> Mesh,
        _ isCancelled: CancellationHandler
    ) -> Mesh {
        var meshes = Array(meshes)
        var i = 0
        while i < meshes.count, !isCancelled() {
            _ = reduce(&meshes, at: i, using: fn, isCancelled)
            i += 1
        }
        return .merge(meshes)
    }

    /// Merge each intersecting mesh after i into the mesh at index i using fn
    static func reduce(
        _ meshes: some Collection<Mesh>,
        using fn: (Mesh, Mesh, CancellationHandler) -> Mesh,
        _ isCancelled: CancellationHandler
    ) -> Mesh {
        var meshes = Array(meshes)
        return meshes.isEmpty ? .empty : reduce(&meshes, at: 0, using: fn, isCancelled)
    }

    static func reduce(
        _ meshes: inout [Mesh],
        at i: Int,
        using fn: (Mesh, Mesh, CancellationHandler) -> Mesh,
        _ isCancelled: CancellationHandler
    ) -> Mesh {
        var m = meshes[i]
        var j = i + 1
        while j < meshes.count, !isCancelled() {
            let n = meshes[j]
            if m.bounds.intersects(n.bounds) {
                withoutActuallyEscaping(isCancelled) { isCancelled in
                    m = fn(m, n, isCancelled)
                }
                meshes[i] = m
                meshes.remove(at: j)
                j = i
            }
            j += 1
        }
        return m
    }

    static func convexHull(
        of verticesByPosition: [Vector: [HullVertexMatch]],
        material: Material?,
        _ isCancelled: CancellationHandler
    ) -> Mesh {
        if verticesByPosition.isEmpty { return .empty }
        let result = quickHull(
            of: verticesByPosition,
            material: material,
            isCancelled
        )
        if result.wasCancelled { return .empty }
        let mesh = result.mesh
        let isValidHull = !mesh.isEmpty &&
            Mesh(mesh.polygons).isConvex(isCancelled: isCancelled)
        if isValidHull || isCancelled() {
            return mesh
        }
        var points = verticesByPosition.keys.sorted()
        var polygons = [Polygon]()

        // Find min/max points
        var minXPoint = 0, maxXPoint = 0
        var minYPoint = 0, maxYPoint = 0
        var minZPoint = 0, maxZPoint = 0
        for (i, point) in points.enumerated() {
            if point.x < points[minXPoint].x {
                minXPoint = i
            } else if point.x > points[maxXPoint].x {
                maxXPoint = i
            }
            if point.y < points[minYPoint].y {
                minYPoint = i
            } else if point.y > points[maxYPoint].y {
                maxYPoint = i
            }
            if point.z < points[minZPoint].z {
                minZPoint = i
            } else if point.z > points[maxZPoint].z {
                maxZPoint = i
            }
        }

        // Find most distant pair to form base line
        let a, b: Vector
        let xDistance = points[maxXPoint].x - points[minXPoint].x
        let yDistance = points[maxYPoint].y - points[minYPoint].y
        let zDistance = points[maxZPoint].z - points[minZPoint].z
        if xDistance > yDistance, xDistance > zDistance {
            a = points.remove(at: max(minXPoint, maxXPoint))
            b = points.remove(at: min(minXPoint, maxXPoint))
        } else if yDistance > zDistance {
            a = points.remove(at: max(minYPoint, maxYPoint))
            b = points.remove(at: min(minYPoint, maxYPoint))
        } else if zDistance > 0 {
            a = points.remove(at: max(minZPoint, maxZPoint))
            b = points.remove(at: min(minZPoint, maxZPoint))
        } else {
            return .empty
        }
        guard let baseline = LineSegment(start: a, end: b) else {
            return .empty
        }

        // Find next most distant point to form starting triangle
        var maxDistance = 0.0
        var cIndex: Int?
        for (i, point) in points.enumerated() {
            let distance = baseline.distance(from: point)
            if distance > maxDistance {
                maxDistance = distance
                cIndex = i
            }
        }
        guard let c = cIndex.map({ points.remove(at: $0) }), let triangle = Polygon(
            points: [a, b, c],
            verticesByPosition: verticesByPosition,
            faceNormal: nil,
            material: material
        ), let inverse = Polygon(
            // Note: not the same as triangle.inverse()
            points: [c, b, a],
            verticesByPosition: verticesByPosition,
            faceNormal: -triangle.plane.normal,
            material: material
        ) else {
            return .empty
        }
        polygons += [triangle, inverse]
        let center = Bounds(points + [a, b, c]).center
        points.sort {
            hullInsertionPrecedes($0, $1, center: center)
        }

        // Add remaining points
        for (i, point) in points.enumerated() {
            if i.isMultiple(of: cancellationCheckInterval), isCancelled() {
                return .empty
            }
            _ = polygons.addPoint(
                point,
                material: material,
                verticesByPosition: verticesByPosition
            )
        }
        return Mesh(
            unchecked: polygons.correctingHullNormals(),
            bounds: nil,
            bsp: nil,
            isConvex: true,
            isWatertight: nil,
            isPlanar: nil, // TODO: can we compute this cheaply?
            submeshes: []
        )
    }

    /// Computes a convex hull using per-face outside sets, avoiding a scan of every
    /// existing hull face for every candidate point.
    static func quickHull(
        of verticesByPosition: [Vector: [HullVertexMatch]],
        material: Material?,
        _ isCancelled: CancellationHandler
    ) -> (mesh: Mesh, wasCancelled: Bool) {
        var points = verticesByPosition.keys.sorted()
        guard points.count > 3 else {
            return (.empty, false)
        }

        // Find an initial line spanning the greatest axis-aligned extent.
        let a, b: Vector
        let bounds = Bounds(points)
        if bounds.size.x > bounds.size.y, bounds.size.x > bounds.size.z {
            a = points.min { $0.x < $1.x }!
            b = points.max { $0.x < $1.x }!
        } else if bounds.size.y > bounds.size.z {
            a = points.min { $0.y < $1.y }!
            b = points.max { $0.y < $1.y }!
        } else {
            a = points.min { $0.z < $1.z }!
            b = points.max { $0.z < $1.z }!
        }
        guard let baseline = LineSegment(start: a, end: b), let c = points.max(by: {
            baseline.distance(from: $0) < baseline.distance(from: $1)
        }), baseline.distance(from: c) > epsilon, let basePlane = Plane(points: [a, b, c]) else {
            return (.empty, false)
        }
        guard let d = points.max(by: {
            basePlane.distance(from: $0) < basePlane.distance(from: $1)
        }), basePlane.distance(from: d) > epsilon else {
            return (.empty, false) // Planar input; use the existing hull implementation
        }

        let initialPoints: Set<Vector> = [a, b, c, d]
        points.removeAll { initialPoints.contains($0) }
        let interior = [a, b, c, d].centroid

        func face(_ points: [Vector]) -> Polygon? {
            guard let polygon = Polygon(
                points: points,
                verticesByPosition: verticesByPosition,
                faceNormal: nil,
                material: material
            ) else {
                return nil
            }
            guard interior.compare(with: polygon.plane) == .front else {
                return polygon
            }
            return Polygon(
                points: points.reversed(),
                verticesByPosition: verticesByPosition,
                faceNormal: nil,
                material: material
            )
        }

        guard let abc = face([a, b, c]),
              let adb = face([a, d, b]),
              let bdc = face([b, d, c]),
              let cda = face([c, d, a])
        else {
            return (.empty, false)
        }
        var faces = [
            QuickHullFace(polygon: abc),
            QuickHullFace(polygon: adb),
            QuickHullFace(polygon: bdc),
            QuickHullFace(polygon: cda),
        ]

        func assign(_ point: Vector, to indices: Range<Int>) {
            var best: (index: Int, distance: Double)?
            for index in indices {
                let distance = point.signedDistance(from: faces[index].polygon.plane)
                if distance > planeEpsilon, distance > best?.distance ?? -.infinity {
                    best = (index, distance)
                }
            }
            if let best {
                faces[best.index].outside.append(point)
            }
        }
        for (index, point) in points.enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                return (.empty, true)
            }
            assign(point, to: faces.indices)
        }

        while let sourceIndex = faces.firstIndex(where: { !$0.outside.isEmpty }) {
            if isCancelled() {
                return (.empty, true)
            }
            let sourcePlane = faces[sourceIndex].polygon.plane
            let point = faces[sourceIndex].outside.max {
                let lhs = $0.signedDistance(from: sourcePlane)
                let rhs = $1.signedDistance(from: sourcePlane)
                return lhs == rhs ? $0 < $1 : lhs < rhs
            }!
            let horizonCandidates = faces.indices.filter {
                point.signedDistance(from: faces[$0].polygon.plane) > -planeEpsilon
            }
            // Include numerically coplanar faces so rounding cannot split the visible
            // region, then keep the component containing the source face as the horizon.
            var visibleFacesByEdge = [LineSegment: [Int]]()
            for index in horizonCandidates {
                for edge in faces[index].polygon.undirectedEdges {
                    visibleFacesByEdge[edge, default: []].append(index)
                }
            }
            var visibleSet: Set<Int> = [sourceIndex]
            var pending = [sourceIndex]
            while let index = pending.popLast() {
                for edge in faces[index].polygon.undirectedEdges {
                    for neighbor in visibleFacesByEdge[edge] ?? []
                        where visibleSet.insert(neighbor).inserted
                    {
                        pending.append(neighbor)
                    }
                }
            }
            let visible = visibleSet.sorted()
            let horizon = visible.map { faces[$0].polygon }.boundingEdges
            var candidates = visible.flatMap { faces[$0].outside }
            candidates.removeAll { $0 == point }
            for index in visible.reversed() {
                faces.remove(at: index)
            }
            let firstNewFace = faces.count
            for edge in horizon {
                guard let polygon = Polygon(
                    points: [point, edge.start, edge.end],
                    verticesByPosition: verticesByPosition,
                    faceNormal: nil,
                    material: material
                ) else {
                    return (.empty, false)
                }
                faces.append(QuickHullFace(polygon: polygon))
            }
            guard firstNewFace < faces.count else {
                return (.empty, false)
            }
            for candidate in candidates {
                assign(candidate, to: firstNewFace ..< faces.count)
            }
        }

        return (Mesh(
            unchecked: faces.map(\.polygon).correctingHullNormals(),
            bounds: bounds,
            bsp: nil,
            isConvex: true,
            isWatertight: true,
            isPlanar: false,
            submeshes: []
        ), false)
    }

    /// Orders hull points from the outside in, with a deterministic tie-breaker for regular rings.
    static func hullInsertionPrecedes(_ lhs: Vector, _ rhs: Vector, center: Vector) -> Bool {
        let lDistance = lhs.distance(from: center)
        let rDistance = rhs.distance(from: center)
        if abs(lDistance - rDistance) > planeEpsilon {
            return lDistance > rDistance
        }
        return hullInsertionHash(lhs) < hullInsertionHash(rhs)
    }

    /// Produces a stable coordinate hash used to scatter otherwise adjacent hull points.
    static func hullInsertionHash(_ point: Vector) -> UInt64 {
        var hash: UInt64 = 0
        hash = deterministicHash(hash ^ point.x.bitPattern)
        hash = deterministicHash(hash ^ point.y.bitPattern)
        hash = deterministicHash(hash ^ point.z.bitPattern)
        return hash
    }
}

private extension [Polygon] {
    /// Adds a point to a convex hull, returning false if the current hull cannot
    /// be expanded safely to include it.
    mutating func addPoint(
        _ point: Vector,
        material: Polygon.Material?,
        verticesByPosition: [Vector: [HullVertexMatch]]
    ) -> Bool {
        var facing = [Polygon](), coplanar = [(plane: Plane, polygons: [Polygon])]()
        loop: for (i, polygon) in enumerated().reversed() {
            switch point.compare(with: polygon.plane) {
            case .front:
                facing.append(polygon)
                remove(at: i)
            case .coplanar where facing.isEmpty:
                // TODO: improve intersects implementation so both checks aren't needed
                if polygon.vertices.contains(where: { $0.position == point }) || polygon.intersects(point) {
                    // if point is inside an existing polygon we can skip it
                    return true
                }
                // TODO: improve this part
                if let index = coplanar.firstIndex(where: { $0.plane.isApproximatelyEqual(to: polygon.plane) }) {
                    coplanar[index].polygons.append(polygon)
                } else {
                    coplanar.append((polygon.plane, [polygon]))
                }
            case .back, .spanning, .coplanar:
                continue
            }
        }
        // Create triangles from point to edges
        func addTriangles(with edges: [LineSegment], faceNormal: Vector?) -> Bool {
            for edge in edges {
                guard let triangle = Polygon(
                    points: [point, edge.start, edge.end],
                    verticesByPosition: verticesByPosition,
                    faceNormal: faceNormal,
                    material: material
                ) else {
                    assertionFailure()
                    return false
                }
                append(triangle)
            }
            return true
        }
        // Extend polygons to include point
        guard facing.isEmpty else {
            return addTriangles(with: facing.boundingEdges, faceNormal: nil)
        }
        // This coplanar expansion only works for planar hulls. A coplanar point outside
        // a face of a 3D hull also requires new side faces, so the seeded implementation
        // cannot safely incorporate it here.
        guard !coplanar.isEmpty, coplanar.count % 2 == 0, arePlanar else {
            // A point behind every face is already inside the hull. A coplanar
            // point outside the matching face is not: silently skipping it
            // leaves that face inside the eventual hull. Let the caller retry
            // using the unseeded vertex-set implementation instead.
            return coplanar.isEmpty
        }
        for (plane, polygons) in coplanar {
            guard let polygon = polygons.first else { continue }
            let edges = polygons.boundingEdges.compactMap {
                let edgePlane = polygon.edgePlane(for: $0)
                if point.compare(with: edgePlane) == .front {
                    return $0.inverted()
                }
                return nil
            }
            guard addTriangles(with: edges, faceNormal: plane.normal) else {
                return false
            }
        }
        assert(groupedByPlane { false }.allSatisfy(\.polygons.coplanarPolygonsAreConvex))
        return true
    }
}

private extension Mesh {
    static func convexHull(
        of vertices: some Sequence<(vertex: Vertex, material: Material?)>,
        fallbackMaterial: Material? = nil,
        _ isCancelled: CancellationHandler
    ) -> Mesh {
        var verticesByPosition = [Vector: [HullVertexMatch]]()
        for (vertex, material) in vertices {
            verticesByPosition[vertex.position, default: []].append(HullVertexMatch(
                faceNormal: vertex.normal,
                material: material,
                vertex: vertex,
                weight: 1
            ))
        }
        return convexHull(of: verticesByPosition, material: fallbackMaterial, isCancelled)
    }

    func withProfileHullShading(
        profile: Path,
        plane: Plane,
        capMaterial: Material?,
        sideMaterials: [PlaneComparison: Material?],
        isCancelled: CancellationHandler
    ) -> Mesh {
        let curvedPositions = Set(profile.points.lazy.filter(\.isCurved).map(\.position))
        var normalsBySide = [PlaneComparison: [Vector: [Vector]]]()
        for (index, face) in polygons.enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                return .empty
            }
            let side = face.compare(with: plane)
            // Faces crossing the profile do not have a ridge to shade separately.
            guard side != .spanning else { return self }
            guard side != .coplanar else { continue }
            let normal = face.plane.normal
            for vertex in face.vertices where curvedPositions.contains(vertex.position) {
                // A coplanar surface contributes once regardless of its triangulation.
                let normals = normalsBySide[side]?[vertex.position] ?? []
                if !normals.contains(where: { $0.isApproximatelyEqual(to: normal) }) {
                    normalsBySide[side, default: [:]][vertex.position, default: []].append(normal)
                }
            }
        }
        let sideNormals = normalsBySide.mapValues { $0.mapValues { $0.reduce(.zero, +) } }
        let hull = mapPolygons { face in
            let side = face.compare(with: plane)
            guard side != .coplanar else {
                return face.flatteningNormals().withMaterial(capMaterial)
            }
            let normals = sideNormals[side] ?? [:]
            return Polygon(
                unchecked: face.vertices.map {
                    $0.withNormal(normals[$0.position] ?? face.plane.normal)
                },
                plane: face.plane,
                isConvex: face.isConvex,
                sanitizeNormals: false,
                material: sideMaterials[side] ?? face.material,
                id: face.id
            )
        }
        return isCancelled() ? .empty : hull
    }
}

private extension Polygon {
    /// Create polygon from points with nearest matches in a vertex collection
    init?(
        points: some Collection<Vector>,
        verticesByPosition: [Vector: [HullVertexMatch]],
        faceNormal: Vector?,
        material: Polygon.Material?
    ) {
        let faceNormal = faceNormal ?? faceNormalForPoints(Array(points))
        var bestMaterial: (dot: Double, value: Polygon.Material?)?
        let vertices = points.map { p -> Vertex in
            let matches = verticesByPosition[p] ?? []
            guard !matches.isEmpty else {
                return Vertex(p)
            }
            var bestDot = -Double.infinity
            var best = matches[0].vertex
            for match in matches {
                let dot = match.faceNormal.dot(faceNormal)
                if dot > bestMaterial?.dot ?? -.infinity {
                    bestMaterial = (dot, match.material)
                }
                if dot > bestDot {
                    bestDot = dot
                    best = match.vertex
                }
            }
            var normal = Vector.zero
            for match in matches {
                let dot = match.faceNormal.dot(faceNormal)
                if bestDot > 0 ? dot > 0 : dot == bestDot {
                    normal += match.vertex.normal * match.weight
                }
            }
            return normal == .zero ? best : best.withNormal(normal)
        }
        let faceMaterial = bestMaterial.map(\.value) ?? material
        self.init(vertices, material: faceMaterial)
    }
}

private struct HullVertexMatch {
    let faceNormal: Vector
    let material: Polygon.Material?
    let vertex: Vertex
    let weight: Double
}

private struct QuickHullFace {
    let polygon: Polygon
    var outside = [Vector]()
}

private extension Collection<Polygon> {
    func correctingHullNormals() -> [Polygon] {
        arePlanar ? Array(self) : map { polygon in
            let normal = polygon.plane.normal
            guard polygon.vertices.contains(where: { $0.normal.dot(normal) <= epsilon }) else {
                return polygon
            }
            return Polygon(
                unchecked: polygon.vertices.map {
                    $0.normal.dot(normal) <= epsilon ? $0.withNormal(normal) : $0
                },
                plane: polygon.plane,
                isConvex: polygon.isConvex,
                sanitizeNormals: false,
                material: polygon.material,
                id: polygon.id
            )
        }
    }

    var needsHullNormalReconstruction: Bool {
        contains { polygon in
            polygon.vertices.allSatisfy {
                $0.normal.isApproximatelyEqual(to: polygon.plane.normal)
            }
        }
    }

    func hullVertexMatchesByPositionWithoutReconstruction() -> [Vector: [HullVertexMatch]] {
        var result = [Vector: [HullVertexMatch]]()
        for polygon in self {
            for vertex in polygon.vertices {
                result[vertex.position, default: []].append(HullVertexMatch(
                    faceNormal: polygon.plane.normal,
                    material: polygon.material,
                    vertex: vertex,
                    weight: 1
                ))
            }
        }
        return result
    }

    func hullVertexMatchesByPosition() -> [Vector: [HullVertexMatch]] {
        let polygons = Array(self)
        var edgesToPolygons = [LineSegment: [Int]]()
        for (index, polygon) in polygons.enumerated() {
            for edge in polygon.undirectedEdges.sorted() {
                edgesToPolygons[edge, default: []].append(index)
            }
        }

        var polygonGroups = Array(repeating: -1, count: polygons.count)
        var groupPolygons = [[Int]]()
        for start in polygons.indices where polygonGroups[start] < 0 {
            let group = groupPolygons.count
            var members = [Int]()
            var queue = [start]
            polygonGroups[start] = group
            while let index = queue.popLast() {
                members.append(index)
                for edge in polygons[index].undirectedEdges.sorted() {
                    for neighbor in edgesToPolygons[edge] ?? [] where polygonGroups[neighbor] < 0 {
                        guard polygons[index].material == polygons[neighbor].material,
                              polygons[index].plane.isApproximatelyEqual(to: polygons[neighbor].plane)
                        else {
                            continue
                        }
                        polygonGroups[neighbor] = group
                        queue.append(neighbor)
                    }
                }
            }
            groupPolygons.append(members)
        }

        var result = [Vector: [HullVertexMatch]]()
        for group in groupPolygons {
            let faceNormal = polygons[group[0]].plane.normal
            let weight = Swift.max(group.reduce(0) { $0 + polygons[$1].area }, 1)
            var verticesByPosition = [Vector: [Vertex]]()
            for index in group {
                for vertex in polygons[index].vertices {
                    verticesByPosition[vertex.position, default: []].append(vertex)
                }
            }
            for position in verticesByPosition.keys.sorted() {
                let vertices = verticesByPosition[position]!
                let first = vertices[0]
                let normal = vertices.reduce(Vector.zero) { $0 + $1.normal }
                let vertex = normal == .zero ? first : first.withNormal(normal)
                result[position, default: []].append(HullVertexMatch(
                    faceNormal: faceNormal,
                    material: polygons[group[0]].material,
                    vertex: vertex,
                    weight: weight
                ))
            }
        }
        return result
    }
}

#if canImport(Dispatch) && !arch(wasm32)

import Dispatch

private func inParallel(_ op1: @Sendable () -> Void, _ op2: @Sendable () -> Void) {
    DispatchQueue.concurrentPerform(iterations: 2) { index in
        switch index {
        case 0: op1()
        default: op2()
        }
    }
}

#else

private func inParallel(_ op1: @Sendable () -> Void, _ op2: @Sendable () -> Void) {
    op1()
    op2()
}

#endif
