//
//  Mesh.swift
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

/// A 3D surface made of polygons.
///
/// A mesh surface can be convex or concave, and can have zero volume (for example, a flat shape such as a square)
/// but shouldn't contain holes or exposed back-faces.
///
/// The result of CSG operations on meshes that have holes or exposed back-faces is undefined.
public struct Mesh: Hashable, Sendable {
    private let storage: Storage
}

extension Mesh: CustomDebugStringConvertible {
    public var debugDescription: String {
        if polygons.isEmpty {
            return "Mesh.empty"
        }
        let p = polygons.map {
            "\n\t\("\($0)".replacingOccurrences(of: "\n", with: "\n\t")),"
        }.joined()
        return "Mesh([\(p)\n])"
    }

    public var customMirror: Mirror {
        Mirror(self, children: [
            "bounds": "\(bounds)",
            "isWatertight": storage.watertightIfSet.map { "\($0)" } ?? "unset",
            "isPlanar": storage.planarIfSet.map { "\($0)" } ?? "unset",
            "isKnownConvex": storage.isKnownConvex,
            "bsp": storage.bspIfSet == nil ? "unset" : "set",
        ], displayStyle: .struct)
    }
}

extension Mesh: Codable {
    private enum CodingKeys: String, CodingKey {
        case polygons, materials
    }

    /// Creates a new mesh by decoding from the given decoder.
    /// - Parameter decoder: The decoder to read data from.
    public init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: CodingKeys.self) {
            let polygons: [Polygon]
            if let materials = try container.decodeIfPresent([CodableMaterial].self, forKey: .materials) {
                let polygonsByMaterial = try container.decode([[Polygon]].self, forKey: .polygons)
                polygons = zip(materials, polygonsByMaterial).flatMap { material, polygons in
                    polygons.mapMaterials { _ in material.value }
                }
            } else {
                polygons = try container.decode([Polygon].self, forKey: .polygons)
            }
            self.init(polygons)
        } else {
            let container = try decoder.singleValueContainer()
            let polygons = try container.decode([Polygon].self)
            self.init(polygons)
        }
    }

    /// Encodes this mesh into the given encoder.
    /// - Parameter encoder: The encoder to write data to.
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if materials == [nil] {
            try container.encode(polygons, forKey: .polygons)
        } else {
            try container.encode(materials.map { CodableMaterial($0) }, forKey: .materials)
            let polygonsByMaterial = polygonsByMaterial
            try container.encode(materials.map { material -> [Polygon] in
                polygonsByMaterial[material]!.mapMaterials { _ in nil }
            }, forKey: .polygons)
        }
    }
}

public extension Mesh {
    /// Material used by the mesh polygons.
    /// See ``Polygon/Material-swift.typealias`` for details.
    typealias Material = Polygon.Material

    /// An empty mesh.
    static let empty: Mesh = .init([])

    /// A Boolean value that indicates whether the mesh is empty (has no polygons).
    /// - Note: This is not the same as checking if the mesh is watertight or has zero volume.
    var isEmpty: Bool {
        polygons.isEmpty
    }

    /// All materials used by the mesh.
    /// The array may contain `nil` if some or all of the mesh uses the default material.
    var materials: [Material?] { storage.materials }

    /// The polygons that make up the mesh.
    var polygons: [Polygon] { storage.polygons }

    /// The distinct (disconnected) submeshes that make up the mesh.
    var submeshes: [Mesh] {
        let parts = storage.components(isCancelled: { false })
        return parts.isEmpty ? [self] : parts
    }

    /// The polygons in the mesh, grouped by material.
    var polygonsByMaterial: [Material?: [Polygon]] {
        Dictionary(uniqueKeysWithValues: polygons.groupedByMaterial())
    }

    /// A Boolean value that indicates whether the mesh includes texture coordinates.
    var hasTexcoords: Bool {
        polygons.hasTexcoords
    }

    /// A Boolean value that indicates whether the mesh includes vertex normals that differ from the face normal.
    var hasVertexNormals: Bool {
        polygons.hasVertexNormals
    }

    /// A Boolean value that indicates whether the mesh includes vertex colors.
    var hasVertexColors: Bool {
        polygons.hasVertexColors
    }

    /// The unique polygon edges in the mesh.
    /// The direction of each edge is normalized relative to the origin to simplify edge-equality comparisons.
    var uniqueEdges: Set<LineSegment> {
        polygons.uniqueEdges
    }

    /// A Boolean value that indicates whether the mesh is watertight, meaning that every edge is
    /// attached to two polygons (or a multiple of two).
    /// - Note: A value of `true` doesn't guarantee that mesh is not self-intersecting or inside-out.
    var isWatertight: Bool {
        storage.isWatertight
    }

    /// Check if polygons all lie on the same plane (facing either direction).
    var isPlanar: Bool {
        storage.isPlanar
    }

    /// The bounds of the mesh.
    var bounds: Bounds { storage.bounds }

    /// The surface area of the mesh. Does not include polygon back-faces.
    var surfaceArea: Double {
        polygons.surfaceArea
    }

    /// The signed volume of the mesh. A negative value indicates that the mesh is inside-out.
    /// - Note: If the mesh is not watertight (has holes) then this value will not be accurate.
    var signedVolume: Double {
        polygons.signedVolume
    }

    /// Creates a new mesh from an array of polygons.
    /// - Parameter polygons: The polygons making up the mesh.
    init(_ polygons: [Polygon]) {
        self.init(
            unchecked: polygons,
            bounds: nil,
            bsp: nil,
            isConvex: false,
            isWatertight: nil,
            isPlanar: nil,
            submeshes: nil
        )
    }

    /// Creates a composite mesh from an array of submeshes.
    /// - Parameter submeshes: An array of meshes.
    init(submeshes: [Mesh]) {
        self = .merge(submeshes)
    }

    /// Returns a copy of the mesh with the specified old material replaced by a new one.
    /// - Parameters:
    ///     - old: The ``Material`` to be replaced.
    ///     - new: The ``Material`` to use instead.
    /// - Returns: a new ``Mesh`` with the material replaced.
    func replacing(_ old: Material?, with new: Material?) -> Mesh {
        Mesh(
            unchecked: polygons.mapMaterials { $0 == old ? new : $0 },
            bounds: bounds,
            bsp: nil, // TODO: Can we update this directly?
            isConvex: isKnownConvex,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    /// Returns a copy of the mesh with the new material applied to all polygons.
    func withMaterial(_ material: Material?) -> Mesh {
        Mesh(
            unchecked: polygons.mapMaterials { _ in material },
            bounds: bounds,
            bsp: nil, // TODO: Can we update this directly?
            isConvex: isKnownConvex,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    /// Returns a copy of the mesh with vertex colors removed.
    func withoutVertexColors() -> Mesh {
        Mesh(
            unchecked: polygons.withoutVertexColors(),
            bounds: bounds,
            bsp: nil, // TODO: Can we update this directly?
            isConvex: isKnownConvex,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    /// Returns a copy of the mesh with transformed vertex colors.
    func mapVertexColors(_ transform: (Color) -> Color?) -> Mesh {
        Mesh(
            unchecked: polygons.mapVertexColors(transform),
            bounds: bounds,
            bsp: nil, // TODO: Can we update this directly?
            isConvex: isKnownConvex,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    /// Returns a copy of the mesh with transformed polygons.
    /// This is potentiall cheaper than creating a new mesh from the updated polygons.
    func mapPolygons(_ transform: (Polygon) -> Polygon) -> Mesh {
        let polygons = polygons.map(transform)
        // Check if changes affect shape
        for (old, new) in zip(self.polygons, polygons) {
            guard old.vertices.count == new.vertices.count else {
                return .init(polygons)
            }
            for (old, new) in zip(old.vertices, new.vertices) where old.position != new.position {
                return .init(polygons)
            }
        }
        return Mesh(
            unchecked: polygons,
            bounds: bounds,
            bsp: nil, // TODO: Can we update this directly?
            isConvex: isKnownConvex,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    /// Merges the polygons from two meshes.
    /// - Parameter mesh: The mesh to merge with this one.
    /// - Returns: A new mesh that includes all polygons from both meshes.
    /// - Note: No attempt is made to deduplicate or join meshes. Polygons are neither split nor removed.
    func merge(_ mesh: Mesh) -> Mesh {
        Mesh(
            unchecked: polygons + mesh.polygons,
            bounds: bounds.union(mesh.bounds),
            bsp: nil, // TODO: Can we merge these directly?
            isConvex: false,
            isWatertight: nil,
            isPlanar: nil,
            submeshes: nil // TODO: can we preserve this?
        )
    }

    /// Creates a new mesh that is the combination of the polygons from all the specified meshes.
    /// - Parameter meshes: The meshes to merge.
    /// - Returns: A new mesh that includes all polygons from all meshes.
    /// - Note: No attempt is made to deduplicate or join meshes. Polygons are neither split nor removed.
    static func merge(_ meshes: some Collection<Mesh>) -> Mesh {
        if meshes.count <= 1 {
            return meshes.first ?? .empty
        }
        var bounds = Bounds.empty
        var polygons = [Polygon]()
        polygons.reserveCapacity(meshes.reduce(0) { $0 + $1.polygons.count })
        for mesh in meshes {
            bounds.formUnion(mesh.bounds)
            polygons += mesh.polygons
        }
        return Mesh(
            unchecked: polygons,
            bounds: bounds,
            bsp: nil, // TODO: Can we merge these directly?
            isConvex: false,
            isWatertight: nil,
            isPlanar: nil,
            submeshes: nil // TODO: can we preserve this?
        )
    }

    /// Flips the face direction and vertex normals of all polygons within the mesh.
    /// - Returns: The inverted mesh.
    func inverted() -> Mesh {
        Mesh(
            unchecked: polygons.inverted(),
            bounds: bounds,
            bsp: nil, // TODO: Can we invert this directly?
            isConvex: false,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    /// Splits all polygons in the mesh that are concave or have more than the specified number of
    /// sides into two or more convex polygons.
    /// - Parameters:
    ///   - maxSides: The maximum number of sides each polygon may have.
    ///   - isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh containing the convex polygons.
    func tessellate(
        maxSides: Int = .max,
        isCancelled: CancellationHandler = { false }
    ) -> Mesh {
        let polygons = polygons.tessellate(maxSides: maxSides, isCancelled: isCancelled)
        let wasCancelled = isCancelled()
        return Mesh(
            unchecked: polygons,
            bounds: wasCancelled ? nil : bounds,
            bsp: nil, // TODO: would it be safe to preserve this?
            isConvex: wasCancelled ? false : isKnownConvex,
            isWatertight: wasCancelled ? nil : watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: wasCancelled ? nil : submeshesIfEmpty
        )
    }

    /// Splits all polygons in the mesh into triangles.
    /// - Parameter isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh containing the triangles.
    func triangulate(isCancelled: CancellationHandler = { false }) -> Mesh {
        let polygons = polygons.triangulate(isCancelled: isCancelled)
        let wasCancelled = isCancelled()
        return Mesh(
            unchecked: polygons,
            bounds: wasCancelled ? nil : bounds,
            bsp: nil, // TODO: would it be safe to preserve this?
            isConvex: wasCancelled ? false : isKnownConvex,
            isWatertight: wasCancelled ? nil : watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: wasCancelled ? nil : submeshesIfEmpty
        )
    }

    /// Merges any coplanar polygons that share one or more edges. Resultant polygons may be non-convex.
    /// - Parameter isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh containing the merged (possibly non-convex) polygons.
    /// - Note: This method can be very time-consuming. For convex polygons use `detriangulate()` instead.
    func detessellate(isCancelled: CancellationHandler = { false }) -> Mesh {
        let isLargeMesh = polygons.count > 2048
        let polygons = polygons.detessellate(
            ensureConvex: false,
            useQualityMerge: watertightIfSet == true && !isLargeMesh,
            allowDisjointSharedVertices: isPlanar,
            preserveWatertightness: !isPlanar,
            removeWatertightSafeRedundantVertices: watertightIfSet == true && !isLargeMesh,
            isCancelled: isCancelled
        )
        return Mesh(
            unchecked: polygons,
            bounds: bounds,
            bsp: nil, // TODO: would it be safe to preserve this?
            isConvex: isKnownConvex,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    /// Merges coplanar polygons that share one or more edges, provided the result will be convex.
    /// - Parameter isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh containing the merged polygons.
    func detriangulate(isCancelled: CancellationHandler = { false }) -> Mesh {
        let polygons = polygons.detessellate(
            ensureConvex: true,
            allowDisjointSharedVertices: isPlanar,
            preserveWatertightness: !isPlanar,
            removeWatertightSafeRedundantVertices: watertightIfSet == true,
            isCancelled: isCancelled
        )
        return Mesh(
            unchecked: polygons,
            bounds: bounds,
            bsp: nil, // TODO: would it be safe to preserve this?
            isConvex: isKnownConvex,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    /// Removes holes by inserting additional vertices and capping closed boundary loops.
    /// - Parameter isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh with new vertices and polygons inserted if needed.
    /// - Note: This method is not always successful. Check ``Mesh/isWatertight`` after to verify.
    func makeWatertight(isCancelled: CancellationHandler = { false }) -> Mesh {
        guard !isCancelled() else { return .empty }
        if watertightIfSet == true {
            guard !polygons.areConsistentlyWound else {
                return self
            }
            let polygons = polygons.withConsistentWinding(isCancelled: isCancelled)
            guard !isCancelled() else { return self }
            return Mesh(
                unchecked: polygons,
                bounds: bounds,
                bsp: nil,
                isConvex: isKnownConvex,
                isWatertight: true,
                isPlanar: planarIfSet,
                submeshes: submeshesIfEmpty
            )
        }
        var holeEdges = polygons.holeEdges(isCancelled: isCancelled), polygons = polygons
        // A cancelled scan returns partial edges, not a valid watertightness result.
        guard !isCancelled() else { return self }
        let hadHoles = !holeEdges.isEmpty
        var precision = epsilon
        while !holeEdges.isEmpty, !isCancelled() {
            let merged = polygons
                .insertingEdgeVertices(with: holeEdges, isCancelled: isCancelled)
                .mergingVertices(withPrecision: precision, isCancelled: isCancelled)
                .removingOverlappingSlivers(isCancelled: isCancelled)
            let newEdges = merged.holeEdges(isCancelled: isCancelled)
            guard !isCancelled() else { return self }
            if newEdges.count < holeEdges.count {
                polygons = merged
                holeEdges = newEdges
                precision *= 10
                continue
            }
            // No improvement
            break
        }
        if !holeEdges.isEmpty {
            func capPolygons(for path: Path, material: Material?) -> [Polygon] {
                if path.isClosed {
                    let vertices = path.points.dropLast().map(Vertex.init)
                    if vertices.count == 3, let polygon = Polygon(vertices, material: material) {
                        return [polygon]
                    }
                }
                // Complex non-planar boundaries can make polygon triangulation pathologically
                // expensive. For large loops, skip directly to the linear-time triangle fan
                // fallback below.
                let maximumPolygonizedCapVertexCount = 256
                if path.points.count <= maximumPolygonizedCapVertexCount {
                    let polygons = path.closed().facePolygons(
                        material: material,
                        isCancelled: isCancelled
                    )
                    if !polygons.isEmpty {
                        return polygons
                    }
                }
                guard path.isClosed else {
                    return []
                }
                let vertices = path.points.dropLast().map(Vertex.init)
                guard vertices.count > 2 else {
                    return []
                }
                let center = Vertex(vertices.centroid)
                return vertices.indices.compactMap { i in
                    if i.isMultiple(of: cancellationCheckInterval), isCancelled() {
                        return nil
                    }
                    let j = (i + 1) % vertices.count
                    guard vertices[i].position != vertices[j].position else {
                        return nil
                    }
                    return Polygon(
                        unchecked: [center, vertices[i], vertices[j]],
                        plane: nil,
                        isConvex: true,
                        sanitizeNormals: true,
                        material: material
                    )
                }
            }
            while !holeEdges.isEmpty, !isCancelled() {
                let loops = holeEdges.closedLoops
                var materialsByEdge = [LineSegment: [Material?]]()
                // Preserve polygon order so equal-weight materials have a stable winner.
                var materialOrder = [Material?]()
                var verticesByPosition = [Vector: [Vertex]]()
                for (index, polygon) in polygons.enumerated() {
                    if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                        break
                    }
                    for vertex in polygon.vertices {
                        verticesByPosition[vertex.position, default: []].append(vertex)
                    }
                    for edge in polygon.undirectedEdges where holeEdges.contains(edge) {
                        materialsByEdge[edge, default: []].append(polygon.material)
                        if !materialOrder.contains(polygon.material) {
                            materialOrder.append(polygon.material)
                        }
                    }
                }
                guard !isCancelled() else {
                    break
                }
                let caps = loops.enumerated().flatMap { index, points -> [Polygon] in
                    if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                        return []
                    }
                    var materialWeights = Array(repeating: 0.0, count: materialOrder.count)
                    for edge in points.undirectedEdges {
                        for material in materialsByEdge[edge] ?? [] {
                            if let index = materialOrder.firstIndex(of: material) {
                                materialWeights[index] += edge.length
                            }
                        }
                    }
                    let material = materialWeights.indices.max(by: {
                        materialWeights[$0] < materialWeights[$1]
                    }).map { materialOrder[$0] } ?? nil
                    let closedVertices = points.map { position in
                        let vertices = verticesByPosition[position] ?? []
                        if let vertex = vertices.first(where: { $0.color != .white }) {
                            return vertex
                        }
                        return vertices.first ?? Vertex(position)
                    }
                    let vertices = Array(closedVertices.dropLast())
                    if vertices.count == 3, let polygon = Polygon(vertices, material: material) {
                        return [polygon.flatteningNormals()]
                    }
                    guard vertices.count > 3, vertices.vectorArea.length > epsilon else {
                        return []
                    }
                    let path = Path(closedVertices.map {
                        .point($0.position, color: $0.color == .white ? nil : $0.color)
                    })
                    return capPolygons(for: path, material: material).flatteningNormals()
                }
                guard !caps.isEmpty else {
                    break
                }
                let capped = (polygons + caps)
                    .insertingEdgeVertices(with: holeEdges, isCancelled: isCancelled)
                    .mergingVertices(withPrecision: epsilon, isCancelled: isCancelled)
                    .removingOverlappingSlivers(isCancelled: isCancelled)
                let newEdges = capped.holeEdges(isCancelled: isCancelled)
                guard !isCancelled() else { return self }
                guard newEdges.count < holeEdges.count else {
                    break
                }
                polygons = capped
                holeEdges = newEdges
            }
        }
        guard !isCancelled() else { return self }
        let isWatertight = holeEdges.isEmpty
        if isWatertight {
            polygons = polygons.withConsistentWinding(isCancelled: isCancelled)
            guard !isCancelled() else { return self }
        }
        return Mesh(
            unchecked: polygons,
            bounds: hadHoles ? nil : bounds,
            bsp: nil,
            isConvex: false, // TODO: can makeWatertight make this false?
            isWatertight: isWatertight,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    /// Returns a copy of the mesh with winding made consistent across shared edges.
    ///
    /// For closed, non-planar submeshes, the result is also oriented so that the signed volume is positive.
    /// Open or planar surfaces will have locally consistent winding, but their absolute orientation is ambiguous.
    /// Components with contradictory winding constraints are left unchanged.
    /// - Parameter isCancelled: Callback used to cancel the operation.
    /// - Returns: A new mesh with consistently wound polygons.
    func withConsistentWinding(isCancelled: CancellationHandler = { false }) -> Mesh {
        guard !isCancelled() else { return .empty }
        let groups = polygons.groupedSubmeshIndices
        var result = polygons
        for (index, indices) in groups.enumerated() {
            if index.isMultiple(of: cancellationCheckInterval), isCancelled() {
                return self
            }
            let group = indices.map { polygons[$0] }
            var repaired = group.withConsistentWinding(isCancelled: isCancelled)
            if repaired.areWatertight, repaired.areConsistentlyWound,
               !repaired.arePlanar, repaired.signedVolume < 0
            {
                repaired = repaired.inverted()
            }
            for (index, polygon) in zip(indices, repaired) {
                result[index] = polygon
            }
        }
        return Mesh(
            unchecked: result,
            bounds: bounds,
            bsp: nil,
            isConvex: isKnownConvex && groups.count <= 1,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: nil
        )
    }

    /// Flatten vertex normals (set them to match the face normals of each polygon).
    func flatteningNormals() -> Mesh {
        Mesh(
            unchecked: polygons.flatteningNormals(),
            bounds: bounds,
            bsp: nil, // TODO: would it be safe to preserve this?
            isConvex: isKnownConvex,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    /// Smooth vertex normals for corners with angles greater (more obtuse) than the specified threshold.
    /// - Parameter threshold: The minimum corner angle that should appear smooth.
    ///   Values should be in the range zero (no smoothing) to pi (smooth all edges).
    func smoothingNormals(forAnglesGreaterThan threshold: Angle) -> Mesh {
        Mesh(
            unchecked: polygons.smoothingNormals(forAnglesGreaterThan: threshold),
            bounds: bounds,
            bsp: nil, // TODO: would it be safe to preserve this?
            isConvex: isKnownConvex,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }

    /// Subdivides triangles and quads, leaving other polygons unchanged.
    func subdivide() -> Mesh {
        Mesh(
            unchecked: polygons.subdivide(),
            bounds: bounds,
            bsp: nil, // TODO: would it be safe to preserve this?
            isConvex: isKnownConvex,
            isWatertight: watertightIfSet,
            isPlanar: planarIfSet,
            submeshes: submeshesIfEmpty
        )
    }
}

extension Mesh {
    init(
        unchecked polygons: [Polygon],
        bounds: Bounds?,
        bsp: BSP?,
        isConvex: Bool,
        isWatertight: Bool?,
        isPlanar: Bool?,
        submeshes: [Mesh]?
    ) {
        self.storage = polygons.isEmpty ? .empty : Storage(
            polygons: polygons,
            bounds: bounds,
            bsp: bsp,
            isKnownConvex: isConvex,
            isWatertight: isWatertight,
            isPlanar: isPlanar,
            submeshes: submeshes
        )
    }

    func bsp(isCancelled: CancellationHandler) -> BSP {
        storage.bsp(isCancelled: isCancelled)
    }

    func isConvex(isCancelled: CancellationHandler) -> Bool {
        storage.isConvex(isCancelled: isCancelled)
    }

    /// Checks whether all polygon windings are consistent across shared edges.
    var isConsistentlyWound: Bool {
        assert(polygons.areWatertight) // always returns false otherwise
        return polygons.areConsistentlyWound
    }

    var vertexNormalsFaceOutward: Bool {
        polygons.allSatisfy { polygon in
            polygon.vertices.allSatisfy {
                $0.normal.dot(polygon.plane.normal) > 0
            }
        }
    }

    var bspIfSet: BSP? { storage.bspIfSet }
    var watertightIfSet: Bool? { storage.watertightIfSet }
    var planarIfSet: Bool? { storage.planarIfSet }
    /// - Note: A mesh can be convex without being watertight.
    var isKnownConvex: Bool { storage.isKnownConvex }
    /// - Note: We don't expose submeshesIfSet because it's unsafe to reuse.
    var submeshesIfEmpty: [Mesh]? {
        storage.submeshesIfSet.flatMap { $0.isEmpty ? [] : nil }
    }
}

private extension Bounds {
    var hasPositiveVolume: Bool {
        max.x > min.x && max.y > min.y && max.z > min.z
    }
}

extension Mesh {
    /// Outward shells can be clipped independently. Keep each inward shell with its
    /// enclosing solid so that a cut through a cavity leaves an opening in the cap.
    /// An empty array means the original mesh can be used directly.
    func overlappingSolids(isCancelled: CancellationHandler) -> [Mesh] {
        guard bounds.hasPositiveVolume, bspIfSet?.isComposite != false else { return [] }
        let parts = storage.components(isCancelled: isCancelled)
        guard parts.count > 1 else { return [] }
        var solids = [Mesh](), cavities = [Mesh]()
        for part in parts {
            guard !isCancelled(), part.bounds.hasPositiveVolume else { return [] }
            let volume = part.signedVolume
            if volume > 0 {
                solids.append(part)
            } else if volume < 0 {
                cavities.append(part)
            } else {
                return []
            }
        }
        guard !solids.isEmpty, parts.allSatisfy({ !isCancelled() && $0.isWatertight }) else { return [] }
        if solids.count == 1 { return [self] }

        // Interleaved but disjoint shells (e.g. concentric rings) already form a valid BSP.
        // Test the largest bounds first so an enclosing shell is found before its bubbles.
        let ordered = solids.sorted { $0.bounds.size.lengthSquared > $1.bounds.size.lengthSquared }
        func overlaps() -> Bool {
            for (i, a) in ordered.enumerated() {
                for b in ordered.dropFirst(i + 1) {
                    guard !isCancelled() else { return false }
                    let bounds = a.bounds.intersection(b.bounds)
                    guard bounds.hasPositiveVolume else { continue }
                    // The smaller shell cannot enclose the larger one. If they overlap,
                    // some of its surface must be inside the larger shell.
                    let tree = a.bsp(isCancelled: isCancelled)
                    if let point = b.polygons.first?.vertices.first?.position,
                       tree.intersects(point, isCancelled: isCancelled) { return true }
                    let faces = b.polygons.filter { $0.bounds.intersects(bounds) }
                    if !tree.clip(faces, .lessThan, isCancelled).isEmpty { return true }
                }
            }
            return false
        }
        guard overlaps() else { return [] }
        guard !cavities.isEmpty else { return solids }
        var groups = solids.map { [$0] }
        for cavity in cavities {
            guard !isCancelled(), let point = cavity.polygons.first?.vertices.first?.position,
                  let owner = solids.indices.filter({
                      solids[$0].bounds.contains(cavity.bounds) &&
                          solids[$0].intersects(point, isCancelled: isCancelled)
                  }).min(by: { solids[$0].signedVolume < solids[$1].signedVolume })
            else { return [] }
            groups[owner].append(cavity)
        }
        return groups.map { .merge($0) }
    }
}

#if compiler(<6) && !canImport(Darwin)

// swift-corelibs-foundation added NSLocking.withLock in Swift 6.
private extension NSLocking {
    func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try body()
    }
}

#endif

private extension Mesh {
    final class Storage: Hashable, Bounded, @unchecked Sendable {
        let polygons: [Polygon]
        let bounds: Bounds
        private let initiallyConvex: Bool

        private struct Cache {
            var materials: [Material?]?
            var bsp: BSP?
            var watertight: Bool?
            var planar: Bool?
            var submeshes: [Mesh]?
        }

        private var cache: Cache
        private let cacheLock = NSLock()
        private let bspLock = NSRecursiveLock()

        static let empty = Storage(
            polygons: [],
            bounds: .empty,
            bsp: nil,
            isKnownConvex: true,
            isWatertight: true,
            isPlanar: true,
            submeshes: []
        )

        /// Compute outside the lock, then reuse the first result if another reader got there first.
        private func cached<T>(_ key: WritableKeyPath<Cache, T?>, _ compute: () -> T) -> T {
            if let value = cacheLock.withLock({ cache[keyPath: key] }) {
                return value
            }
            let value = compute()
            return cacheLock.withLock {
                if let existing = cache[keyPath: key] { return existing }
                cache[keyPath: key] = value
                return value
            }
        }

        var materials: [Material?] {
            cached(\.materials) {
                var materials = [Material?]()
                for polygon in polygons {
                    let material = polygon.material
                    if !materials.contains(material) {
                        materials.append(material)
                    }
                }
                return materials
            }
        }

        var isKnownConvex: Bool {
            initiallyConvex || cacheLock.withLock { cache.bsp?.isConvex == true }
        }

        func isConvex(isCancelled: CancellationHandler) -> Bool {
            if !initiallyConvex, bspIfSet == nil {
                _ = bsp(isCancelled: isCancelled)
            }
            return isKnownConvex
        }

        var bspIfSet: BSP? { cacheLock.withLock { cache.bsp } }

        func bsp(isCancelled: CancellationHandler) -> BSP {
            if let bsp = bspIfSet { return bsp }
            let cancellation = CancellationState()
            @Sendable func cancelled() -> Bool { cancellation.check(isCancelled) }
            let parts = Mesh(storage: self).overlappingSolids(isCancelled: cancelled)
            // Union can build component trees in parallel. Do this outside the parent lock.
            let boundary = parts.count <= 1 ? polygons : Mesh.union(parts, isCancelled: cancelled).polygons
            return bspLock.withLock {
                if let bsp = bspIfSet { return bsp }
                let bsp = BSP(
                    unchecked: boundary, isKnownConvex: initiallyConvex,
                    isComposite: !parts.isEmpty, cancelled
                )
                if cancelled() { return bsp }
                return cached(\.bsp) { bsp }
            }
        }

        var watertightIfSet: Bool? { cacheLock.withLock { cache.watertight } }
        var isWatertight: Bool {
            cached(\.watertight) { polygons.areWatertight }
        }

        var planarIfSet: Bool? { cacheLock.withLock { cache.planar } }
        var isPlanar: Bool {
            cached(\.planar) { polygons.arePlanar }
        }

        var submeshesIfSet: [Mesh]? { cacheLock.withLock { cache.submeshes } }
        func components(isCancelled: CancellationHandler) -> [Mesh] {
            if let parts = submeshesIfSet { return parts }
            if isKnownConvex { return [] }
            let groups = polygons.groupedSubmeshIndices(isCancelled: isCancelled)
            guard !groups.isEmpty, !isCancelled() else { return [] }
            var parts = [Mesh]()
            if groups.count > 1 {
                for group in groups {
                    guard !isCancelled() else { return [] }
                    parts.append(Mesh(
                        unchecked: group.map { polygons[$0] }, bounds: nil, bsp: nil,
                        isConvex: false, isWatertight: nil, isPlanar: nil, submeshes: []
                    ))
                }
            }
            return cached(\.submeshes) { parts }
        }

        static func == (lhs: Storage, rhs: Storage) -> Bool {
            lhs === rhs || lhs.polygons == rhs.polygons
        }

        func hash(into hasher: inout Hasher) {
            hasher.combine(polygons)
        }

        init(
            polygons: [Polygon],
            bounds: Bounds?,
            bsp: BSP?,
            isKnownConvex: Bool,
            isWatertight: Bool?,
            isPlanar: Bool?,
            submeshes: [Mesh]?
        ) {
            assert(isWatertight == nil || isWatertight == polygons.areWatertight)
            assert(!isKnownConvex || polygons.groupedSubmeshIndices.count <= 1)
            let submeshes: [Mesh]? = submeshes.map { submeshes -> [Mesh] in
                guard submeshes.count > 1 else {
                    return []
                }
                return submeshes.flatMap { mesh -> [Mesh] in
                    switch mesh.submeshes.count {
                    case 0, 1: [mesh]
                    default: mesh.submeshes
                    }
                }
            }
            assert(!isKnownConvex || submeshes?.count ?? 0 <= 1)
            assert(bsp?.isConvex ?? isKnownConvex == isKnownConvex)
            self.polygons = polygons
            self.bounds = bounds ?? Bounds(polygons)
            self.initiallyConvex = isKnownConvex
            self.cache = Cache(
                bsp: bsp,
                watertight: isWatertight,
                planar: isPlanar,
                submeshes: submeshes ?? (isKnownConvex ? [] : nil)
            )
        }
    }
}

extension [Polygon] {
    /// Repair can join the boundaries of a sub-tolerance sliver to adjacent faces.
    /// Remove the redundant face instead of capping its odd-use edges a second time.
    func removingOverlappingSlivers(isCancelled: CancellationHandler) -> [Polygon] {
        var uses = [LineSegment: Int]()
        for polygon in self {
            guard !isCancelled() else { return self }
            for edge in polygon.orderedEdges {
                uses[LineSegment(undirected: edge), default: 0] += 1
            }
        }
        return filter { polygon in
            guard !isCancelled() else { return true }
            let edges = polygon.orderedEdges.map(LineSegment.init(undirected:))
            guard edges.contains(where: { uses[$0, default: 0] > 2 }),
                  // Do not remove a face that supports an otherwise manifold edge.
                  edges.allSatisfy({ uses[$0, default: 0] != 2 }),
                  let longest = edges.max(by: { $0.length < $1.length }),
                  polygon.vertices.allSatisfy({ longest.intersects($0.position) })
            else { return true }
            for edge in edges {
                uses[edge, default: 0] -= 1
            }
            return false
        }
    }

    /// Group by touching vertices, preserving the order of both components and polygons.
    var groupedSubmeshIndices: [[Int]] {
        groupedSubmeshIndices(isCancelled: { false })
    }

    func groupedSubmeshIndices(isCancelled: CancellationHandler) -> [[Int]] {
        var parents = [Int](indices)
        func root(of index: Int) -> Int {
            var i = index
            while parents[i] != i {
                parents[i] = parents[parents[i]]
                i = parents[i]
            }
            return i
        }
        var owners = [Vector: Int]()
        for (i, polygon) in enumerated() {
            if i.isMultiple(of: cancellationCheckInterval), isCancelled() { return [] }
            var group = i
            for vertex in polygon.vertices {
                if let other = owners[vertex.position] {
                    let j = root(of: other)
                    parents[Swift.max(group, j)] = Swift.min(group, j)
                    group = Swift.min(group, j)
                } else {
                    owners[vertex.position] = i
                }
            }
        }
        var groups = [[Int]]()
        var offsets = [Int: Int]()
        for i in indices {
            if i.isMultiple(of: cancellationCheckInterval), isCancelled() { return [] }
            let group = root(of: i)
            if group == i {
                offsets[i] = groups.count
                groups.append([])
            }
            groups[offsets[group]!].append(i)
        }
        return groups
    }
}

private extension Set<LineSegment> {
    var closedLoops: [[Vector]] {
        var remainingEdges = self
        let sortedEdges = sorted()
        var edgesByVertex = [Vector: [LineSegment]]()
        for edge in sortedEdges {
            edgesByVertex[edge.start, default: []].append(edge)
            edgesByVertex[edge.end, default: []].append(edge)
        }
        var loops = [[Vector]]()
        var firstIndex = 0
        while !remainingEdges.isEmpty {
            while firstIndex < sortedEdges.count, !remainingEdges.contains(sortedEdges[firstIndex]) {
                firstIndex += 1
            }
            guard firstIndex < sortedEdges.count else {
                break
            }
            let first = sortedEdges[firstIndex]
            remainingEdges.remove(first)

            var stack = [first.end]
            var visited = Set<Vector>(stack)
            var parentByVertex = [Vector: (Vector, LineSegment)]()
            while let vertex = stack.popLast(), parentByVertex[first.start] == nil {
                for edge in edgesByVertex[vertex] ?? [] where remainingEdges.contains(edge) {
                    let next = edge.start == vertex ? edge.end : edge.start
                    guard visited.insert(next).inserted else {
                        continue
                    }
                    parentByVertex[next] = (vertex, edge)
                    stack.append(next)
                }
            }
            guard parentByVertex[first.start] != nil else {
                continue
            }

            var path = [first.start]
            var vertex = first.start
            while vertex != first.end, let (parent, edge) = parentByVertex[vertex] {
                remainingEdges.remove(edge)
                path.append(parent)
                vertex = parent
            }
            loops.append([first.start] + path.reversed())
        }
        return loops
    }
}

private extension Collection<Vector> {
    var undirectedEdges: [LineSegment] {
        let points = Array(self)
        guard points.count > 1 else {
            return []
        }
        let endIndex = points.last == points.first ? points.index(before: points.endIndex) : points.endIndex
        return points[..<endIndex].indices.compactMap { i in
            let j = i == points.index(before: points.endIndex) ? points.startIndex : points.index(after: i)
            guard points[i] != points[j] else {
                return nil
            }
            return LineSegment(uncheckedUndirected: points[i], points[j])
        }
    }
}
