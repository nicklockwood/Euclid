//
//  Mesh+Inset.swift
//  Euclid
//
//  Created by Nick Lockwood on 26/07/2026.
//  Copyright © 2026 Nick Lockwood. All rights reserved.
//

public extension Mesh {
    /// Applies a uniform inset to the faces of the mesh.
    /// - Parameters:
    ///   - distance: The distance by which to inset the polygon faces.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A copy of the mesh, inset by the specified distance.
    /// - Note: Passing a negative `distance` will expand the mesh instead of shrinking it.
    /// - Note: If faces fold during an inward inset, a closed triangulated mesh
    ///   without vertex colors or UVs may be rebuilt by sampling the distance to its surface.
    func inset(by distance: Double, isCancelled: CancellationHandler = { false }) -> Mesh {
        guard !isCancelled() else { return .empty }
        if distance > 0, isPlanar, let plane = polygons.first?.plane, materials.count <= 1 {
            // If mesh is planar, inset edges only rather than making it vanish
            let facingPolygons = polygons.filter {
                $0.plane.normal.dot(plane.normal) > 0
            }
            let outlinePaths = facingPolygons.outlinePaths
            guard !outlinePaths.isEmpty else {
                return .empty
            }
            let hasOpposingFaces = polygons.contains {
                $0.plane.normal.dot(plane.normal) < 0
            }
            let path = Path(unchecked: .subpaths(outlinePaths), plane: plane)
                .inset(by: distance, isCancelled: isCancelled)
            let faces: Faces = hasOpposingFaces ? .frontAndBack : .front
            return Mesh.fill(
                path,
                faces: faces,
                material: materials.first ?? nil,
                isCancelled: isCancelled
            )
        }
        var hasFoldedFaces = false
        var mesh = Mesh(polygons.insetFaces(
            by: distance,
            hasFoldedFaces: &hasFoldedFaces,
            isCancelled: isCancelled
        ))
        let signedVolume = signedVolume
        guard !isCancelled(), distance > 0, signedVolume > epsilon else {
            return mesh
        }
        if hasFoldedFaces, let rebuilt = rebuildingFoldedInset(by: distance, isCancelled: isCancelled) {
            return rebuilt
        }
        // A positive inset of a solid should shrink toward zero volume, not flip it.
        guard signedVolume * mesh.signedVolume > 0 else {
            return .empty
        }
        var holeEdges = mesh.polygons.holeEdges(isCancelled: isCancelled)
        if !isCancelled(), !holeEdges.isEmpty {
            mesh = mesh.makeWatertight(isCancelled: isCancelled)
            holeEdges = mesh.polygons.holeEdges(isCancelled: isCancelled)
            var precision = epsilon * 10
            while !isCancelled(),
                  !holeEdges.isEmpty,
                  precision <= distance * 0.25
            {
                let holePoints = holeEdges.endPoints
                let polygons = mesh.polygons.mergingVertices(
                    holePoints,
                    withPrecision: precision,
                    isCancelled: isCancelled
                )
                let merged = Mesh(polygons).makeWatertight(isCancelled: isCancelled)
                let mergedHoleEdges = merged.polygons.holeEdges(isCancelled: isCancelled)
                guard mergedHoleEdges.count < holeEdges.count else {
                    precision *= 10
                    continue
                }
                mesh = Mesh(merged.polygons.mergingSmoothVertexNormals())
                holeEdges = mergedHoleEdges
                precision *= 10
            }
        }
        return signedVolume * mesh.signedVolume > 0 ? mesh : .empty
    }
}

private extension Mesh {
    /// Extract the inward distance surface when moving the original faces folds a solid.
    func rebuildingFoldedInset(by distance: Double, isCancelled: CancellationHandler) -> Mesh? {
        guard !isCancelled(), polygons.allSatisfy({ $0.vertices.count == 3 }),
              materials.count <= 1, !hasTexcoords, !hasVertexColors
        else { return nil }
        let size = bounds.size
        let longest = max(size.x, size.y, size.z)
        guard longest.isFinite else { return nil }
        if min(size.x, size.y, size.z) <= 2 * distance {
            return polygons.hasClosedManifoldEdges ? .empty : nil
        }

        // Bound the grid size, and retain the face-based inset when the grid would
        // be too coarse to capture the requested offset.
        let spacing = max(distance / 8, longest / 96)
        guard spacing <= distance / 4, spacing > epsilon, polygons.hasClosedManifoldEdges else { return nil }
        let grid = InsetGrid(bounds: bounds, spacing: spacing)
        let triangles = polygons.map(InsetTriangle.init)
        guard let field = grid.distanceField(
            from: triangles,
            offset: distance,
            isCancelled: isCancelled
        ), let polygons = grid.extractSurface(
            from: field,
            material: materials.first ?? nil,
            isCancelled: isCancelled
        ), !isCancelled(), polygons.hasClosedManifoldEdges
        else { return nil }
        return Mesh(polygons)
    }
}

/// Samples the signed distance on a Cartesian lattice and contours it using
/// tetrahedra with matching diagonals across adjacent cells.
private struct InsetGrid {
    private let origin: Vector
    private let spacing: Double
    private let width: Int
    private let height: Int
    private let depth: Int

    init(bounds: Bounds, spacing: Double) {
        self.spacing = spacing
        // Stagger the samples so grid rays rarely coincide with input vertices.
        self.origin = bounds.min - Vector(1.25, 1.375, 1.125) * spacing
        let size = bounds.size / spacing
        self.width = Int(size.x.rounded(.up)) + 4
        self.height = Int(size.y.rounded(.up)) + 4
        self.depth = Int(size.z.rounded(.up)) + 4
    }

    private var layer: Int { width * height }
    private var count: Int { layer * depth }

    func distanceField(
        from triangles: [InsetTriangle],
        offset: Double,
        isCancelled: CancellationHandler
    ) -> [Double]? {
        var windingChanges = [Int](repeating: 0, count: count)
        for (index, triangle) in triangles.enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() { return nil }
            guard triangle.normal.z != 0 else { continue }
            let min = (triangle.bounds.min - origin) / spacing
            let max = (triangle.bounds.max - origin) / spacing
            let x0 = Int(min.x.rounded(.up)), x1 = Int(max.x.rounded(.down))
            let y0 = Int(min.y.rounded(.up)), y1 = Int(max.y.rounded(.down))
            guard x0 <= x1, y0 <= y1 else { continue }
            for y in y0 ... y1 {
                for x in x0 ... x1 {
                    let point = origin + Vector(Double(x), Double(y), 0) * spacing
                    guard let z = triangle.rayIntersection(at: point) else { continue }
                    let slice = Int(((z - origin.z) / spacing).rounded(.up))
                    if (0 ..< depth).contains(slice) {
                        windingChanges[slice * layer + y * width + x] += triangle.normal.z > 0 ? -1 : 1
                    }
                }
            }
        }

        guard let tree = InsetDistanceTree(triangles, isCancelled: isCancelled) else { return nil }
        // Exact distances are only needed close to the requested contour.
        let limit = offset + 2 * spacing
        let limitSquared = limit * limit
        var winding = [Int](repeating: 0, count: layer)
        var values = [Double](repeating: -offset, count: count)
        for z in 0 ..< depth {
            guard !isCancelled() else { return nil }
            for y in 0 ..< height {
                for x in 0 ..< width {
                    let column = y * width + x
                    let i = z * layer + column
                    winding[column] += windingChanges[i]
                    guard winding[column] > 0 else { continue }
                    let point = origin + Vector(Double(x), Double(y), Double(z)) * spacing
                    values[i] = tree.squaredDistance(to: point, limitedTo: limitSquared).squareRoot() - offset
                }
            }
        }
        return values
    }

    func extractSurface(
        from values: [Double],
        material: Mesh.Material?,
        isCancelled: CancellationHandler
    ) -> [Polygon]? {
        let corners = [0, 1, width, width + 1, layer, layer + 1, layer + width, layer + width + 1]
        let tetrahedra = [[0, 1, 3, 7], [0, 1, 5, 7], [0, 2, 3, 7], [0, 2, 6, 7], [0, 4, 5, 7], [0, 4, 6, 7]]
        var faces = [Polygon]()

        func position(_ i: Int) -> Vector {
            origin + Vector(Double(i % width), Double(i / width % height), Double(i / layer)) * spacing
        }

        func outwardNormal(at i: Int) -> Vector {
            Vector(
                values[i - 1] - values[i + 1],
                values[i - width] - values[i + width],
                values[i - layer] - values[i + layer]
            )
        }

        func cut(_ a: Int, _ b: Int) -> Vertex {
            // Use the same endpoint order in every tetrahedron sharing this edge.
            let (a, b) = a < b ? (a, b) : (b, a)
            let t = (values[a] / (values[a] - values[b])).clamped(to: 0.001 ... 0.999)
            let p = position(a).lerp(position(b), t)
            let normal = outwardNormal(at: a).lerp(outwardNormal(at: b), t)
            return Vertex(p, normal)
        }

        func addFace(_ vertices: [Vertex], outward: Vector) -> Bool {
            guard var face = Polygon(vertices, material: material) else { return false }
            if face.plane.normal.dot(outward) < 0 {
                face = Polygon(Array(vertices.reversed()), material: material) ?? face.inverted()
            }
            faces.append(face.withVertexNormalsFacingPlane())
            return true
        }

        // The erosion contour is several cells inside the original bounds, so
        // every edge endpoint used below has neighbors for the normal calculation.
        for z in 1 ..< depth - 2 {
            guard !isCancelled() else { return nil }
            for y in 1 ..< height - 2 {
                for x in 1 ..< width - 2 {
                    let index = z * layer + y * width + x
                    let isInside = values[index] > 0
                    guard corners.contains(where: { (values[index + $0] > 0) != isInside }) else { continue }
                    for tetrahedron in tetrahedra {
                        let nodes = tetrahedron.map { index + corners[$0] }
                        let inside = nodes.filter { values[$0] > 0 }
                        let outside = nodes.filter { values[$0] <= 0 }
                        guard let a = inside.first, let b = outside.first else { continue }
                        let outward = position(b) - position(a)
                        switch inside.count {
                        case 1:
                            if !addFace(outside.map { cut(a, $0) }, outward: outward) { return nil }
                        case 3:
                            if !addFace(inside.map { cut($0, b) }, outward: outward) { return nil }
                        default:
                            let c = inside[1], d = outside[1]
                            let ab = cut(a, b), ad = cut(a, d), cb = cut(c, b), cd = cut(c, d)
                            guard addFace([ab, ad, cd], outward: outward),
                                  addFace([ab, cd, cb], outward: outward)
                            else { return nil }
                        }
                    }
                }
            }
        }
        return faces
    }
}

private struct InsetTriangle {
    let a: Vector
    let b: Vector
    let c: Vector
    let normal: Vector
    let bounds: Bounds

    init(_ polygon: Polygon) {
        self.a = polygon.vertices[0].position
        self.b = polygon.vertices[1].position
        self.c = polygon.vertices[2].position
        self.normal = polygon.plane.normal
        self.bounds = Bounds([a, b, c])
    }

    /// Positive-Z ray hit using a half-open rule at shared projected edges.
    func rayIntersection(at point: Vector) -> Double? {
        let (b, c) = normal.z > 0 ? (b, c) : (c, b)
        func edge(_ a: Vector, _ b: Vector) -> Double? {
            let value = (a.x - point.x) * (b.y - point.y) - (a.y - point.y) * (b.x - point.x)
            let inclusive = a.y < b.y || a.y == b.y && a.x > b.x
            return value > 0 || value == 0 && inclusive ? value : nil
        }
        guard let u = edge(b, c), let v = edge(c, a), let w = edge(a, b) else { return nil }
        return (u * a.z + v * b.z + w * c.z) / (u + v + w)
    }

    func squaredDistance(to point: Vector) -> Double {
        let ab = b - a, bc = c - b, ca = a - c
        let height = normal.dot(point - a)
        let projected = point - normal * height
        if normal.dot(ab.cross(projected - a)) >= 0,
           normal.dot(bc.cross(projected - b)) >= 0,
           normal.dot(ca.cross(projected - c)) >= 0
        {
            return height * height
        }

        func squaredDistance(toEdgeFrom start: Vector, along edge: Vector) -> Double {
            let delta = point - start
            let t = (delta.dot(edge) / edge.lengthSquared).clamped(to: 0 ... 1)
            return (delta - edge * t).lengthSquared
        }
        return min(
            squaredDistance(toEdgeFrom: a, along: ab),
            squaredDistance(toEdgeFrom: b, along: bc),
            squaredDistance(toEdgeFrom: c, along: ca)
        )
    }
}

private struct InsetDistanceTree {
    private struct Node {
        let bounds: Bounds
        let start: Int
        let end: Int
        let left: Int
        let right: Int
    }

    private let triangles: [InsetTriangle]
    private let nodes: [Node]

    init?(_ triangles: [InsetTriangle], isCancelled: CancellationHandler) {
        var triangles = triangles
        var nodes = [Node]()
        func build(_ range: Range<Int>) -> Int {
            guard !isCancelled() else { return -1 }
            let bounds = Bounds(triangles[range].lazy.map(\.bounds))
            let index = nodes.count
            nodes.append(Node(bounds: bounds, start: range.lowerBound, end: range.upperBound, left: -1, right: -1))
            if range.count > 8 {
                let size = bounds.size
                func axis(_ point: Vector) -> Double {
                    if size.x >= size.y, size.x >= size.z { return point.x }
                    return size.y >= size.z ? point.y : point.z
                }
                let pivot = axis(bounds.center)
                var split = triangles[range].partition { axis($0.bounds.center) >= pivot }
                let minimum = range.count / 8
                if split - range.lowerBound < minimum || range.upperBound - split < minimum {
                    triangles.replaceSubrange(range, with: triangles[range].sorted {
                        axis($0.bounds.center) < axis($1.bounds.center)
                    })
                    split = range.lowerBound + range.count / 2
                }
                let left = build(range.lowerBound ..< split)
                let right = build(split ..< range.upperBound)
                nodes[index] = Node(
                    bounds: bounds, start: range.lowerBound, end: range.upperBound, left: left, right: right
                )
            }
            return index
        }
        _ = build(triangles.indices)
        guard !isCancelled() else { return nil }
        self.triangles = triangles
        self.nodes = nodes
    }

    func squaredDistance(to point: Vector, limitedTo limit: Double) -> Double {
        func lowerBound(_ bounds: Bounds) -> Double {
            let x = max(bounds.min.x - point.x, 0, point.x - bounds.max.x)
            let y = max(bounds.min.y - point.y, 0, point.y - bounds.max.y)
            let z = max(bounds.min.z - point.z, 0, point.z - bounds.max.z)
            return x * x + y * y + z * z
        }
        var best = limit
        func visit(_ index: Int) {
            let node = nodes[index]
            if node.left < 0 {
                for i in node.start ..< node.end where lowerBound(triangles[i].bounds) < best {
                    best = min(best, triangles[i].squaredDistance(to: point))
                }
                return
            }
            let left = lowerBound(nodes[node.left].bounds)
            let right = lowerBound(nodes[node.right].bounds)
            let first = left < right ? node.left : node.right
            let second = left < right ? node.right : node.left
            if min(left, right) < best { visit(first) }
            if max(left, right) < best { visit(second) }
        }
        visit(0)
        return best
    }
}
