//
//  MeshTests.swift
//  EuclidTests
//
//  Created by Nick Lockwood on 24/12/2021.
//  Copyright © 2021 Nick Lockwood. All rights reserved.
//

@testable import Euclid
import XCTest

#if canImport(CoreText)
import CoreText
#endif

final class MeshTests: XCTestCase {
    // MARK: Bounds and caches

    func testMeshBoundsIncludeAllVertices() {
        let a = Mesh([Polygon(unchecked: [[2, 3, 1], [4, 3, 1], [2, 5, 1]])])
        let b = a.translated(by: [-8, 2, 6])
        let bounds = Bounds(min: [-6, 3, 1], max: [4, 7, 7])
        XCTAssertEqual(Mesh([]).bounds, .empty)
        XCTAssertEqual(a.bounds, Bounds(min: [2, 3, 1], max: [4, 5, 1]))
        XCTAssertEqual(a.merge(b).bounds, bounds)
        XCTAssertEqual(Mesh.merge([.empty, a, b]).bounds, bounds)
        XCTAssertEqual(Mesh(a.polygons + b.polygons).bounds, bounds)
    }

    func testMapPolygonsAddingVertexUpdatesBounds() {
        let mesh = Mesh([Polygon(unchecked: [[0, 0], [1, 0], [1, 1]])])
        XCTAssertEqual(mesh.bounds.min, .zero)
        let mapped = mesh.mapPolygons { _ in
            Polygon(unchecked: [[0, 0], [1, 0], [1, 1], [-1, 1]])
        }
        XCTAssertEqual(mapped.bounds.min, [-1, 0, 0])
    }

    func testMakeWatertightUpdatesBoundsAfterMergingVertices() {
        let z = epsilon / 2
        let mesh = Mesh([
            Polygon(unchecked: [[0, 0], [1, 0], [0, 1]]),
            Polygon(unchecked: [[0, 1, z], [1, 0, z], [0, 0, z]]),
        ])
        XCTAssertGreaterThan(mesh.bounds.max.z, 0)
        let repaired = mesh.makeWatertight()
        XCTAssertTrue(repaired.isWatertight)
        XCTAssertTrue(repaired.bounds.max.z.isZero)
    }

    func testConcurrentMeshCacheReads() async {
        let source = Mesh.sphere(slices: 16, material: Color.red)
        let mesh = Mesh(source.polygons)
        await withTaskGroup(of: Bool.self) { group in
            for i in 0 ..< 16 {
                group.addTask {
                    let offset = Vector(Double(i), 0, 0)
                    let translated = mesh.translated(by: offset)
                    return mesh.bounds == source.bounds &&
                        mesh.materials == [Color.red] &&
                        mesh.isWatertight && !mesh.isPlanar &&
                        mesh.submeshes == [mesh] &&
                        mesh.isConvex(isCancelled: { false }) &&
                        translated.bounds == mesh.bounds.translated(by: offset) &&
                        translated.isWatertight && !translated.isPlanar
                }
            }
            for await result in group {
                XCTAssertTrue(result)
            }
        }
        XCTAssertTrue(mesh.isKnownConvex)
        XCTAssertNotNil(mesh.bspIfSet)
    }

    func testCancelledBSPIsNotCached() {
        let mesh = Mesh(Mesh.cube().polygons)
        nonisolated(unsafe) var checks = 0
        _ = mesh.bsp {
            checks += 1
            return checks == 1
        }
        XCTAssertNil(mesh.bspIfSet)
        XCTAssertFalse(mesh.isKnownConvex)
        XCTAssertTrue(mesh.isConvex(isCancelled: { false }))
        XCTAssertNotNil(mesh.bspIfSet)
        XCTAssertTrue(mesh.isKnownConvex)
    }

    func testBSPCancellationHandlerCanQueryMesh() {
        let mesh = Mesh(Mesh.cube().polygons)
        _ = mesh.bsp {
            mesh.bspIfSet == nil && !mesh.intersects(Vector.zero)
        }
        XCTAssertNotNil(mesh.bspIfSet)
        XCTAssertTrue(mesh.isKnownConvex)
    }

    // MARK: uniqueEdges

    func testUniqueEdgesForCube() {
        let mesh = Mesh.cube()
        let edges = mesh.uniqueEdges
        XCTAssertEqual(edges.count, 12)
    }

    func testUniqueEdgesForSphere() {
        let mesh = Mesh.sphere(slices: 4)
        let edges = mesh.uniqueEdges
        XCTAssertEqual(edges.count, 12)
    }

    // MARK: PointComparable

    func testTriangulatedFaceContainsPoint() {
        let cube = Mesh.cube(size: 2)
        let point = Vector(1, 0.8, 0)
        XCTAssertTrue(cube.intersects(point))
        XCTAssertTrue(cube.triangulate().intersects(point))
        let rebuilt = Mesh(cube.triangulate().polygons)
        XCTAssertTrue(rebuilt.intersects(point))
        XCTAssertTrue(rebuilt.intersects(point))
    }

    func testDistanceOutsidePlanarFill() {
        let square = Path.square(size: 2)
        for mesh in [Mesh.fill(square), Mesh.fill(square, faces: .front)] {
            XCTAssertEqual(mesh.nearestPoint(to: [4, 0]), [1, 0])
            XCTAssertEqual(mesh.distance(from: Vector(4, 0)), 3, accuracy: 1e-8)
            XCTAssertEqual(mesh.nearestPoint(to: [0, 0, -1]), .zero)
        }
    }

    func testNearestPointOnConvexMesh() {
        let cube = Mesh.cube()
        XCTAssertEqual(cube.nearestPoint(to: .zero), .zero)
        XCTAssertEqual(cube.nearestPoint(to: -.unitX), [-0.5, 0, 0])
        XCTAssertEqual(cube.nearestPoint(to: .unitZ), [0, 0, 0.5])
        XCTAssertEqual(cube.nearestPoint(to: [1, 1, 0]), [0.5, 0.5, 0])
        XCTAssertEqual(cube.nearestPoint(to: .one), [0.5, 0.5, 0.5])
    }

    func testNearestPointOnConcaveMesh() {
        let detail = 16
        let radius = 0.5
        let torus = Mesh.lathe(
            .circle(radius: radius).translated(by: -.unitX * radius * 2),
            slices: detail
        )
        let shortest = cos(.pi / Double(detail)) * radius
        XCTAssertEqual(torus.nearestPoint(to: .zero).length, shortest)
        XCTAssertEqual(torus.nearestPoint(to: .unitX * radius), .unitX * radius)
        XCTAssertEqual(torus.nearestPoint(to: .unitX * radius * 2), .unitX * radius * 2)
        XCTAssertEqual(torus.nearestPoint(to: .unitX * radius * 3), .unitX * radius * 3)
        XCTAssertEqual(torus.nearestPoint(to: .unitX * radius * 4), .unitX * radius * 3)
    }

    func testNearestPointOnConcaveMeshCanBeCancelledWhileBuildingBSP() {
        let torus = Mesh.lathe(.circle().translated(by: -.unitX * 2), slices: 32)
        nonisolated(unsafe) var cancellationChecks = 0
        let point = Vector(0.25, 0, 0)
        let nearest = torus.nearestPoint(to: point) {
            cancellationChecks += 1
            return true
        }

        XCTAssertEqual(nearest, point)
        XCTAssertGreaterThan(cancellationChecks, 0)
    }

    func testPointIntersectionWithConcaveMeshCanBeCancelledWhileTraversingBSP() {
        let torus = Mesh.lathe(.circle().translated(by: -.unitX * 2), slices: 32)
        _ = torus.nearestPoint(to: .zero) // Populate the cached BSP
        nonisolated(unsafe) var cancellationChecks = 0
        let intersects = torus.intersects(.unitX * 2) {
            cancellationChecks += 1
            return true
        }

        XCTAssertFalse(intersects)
        XCTAssertEqual(cancellationChecks, 1)
    }

    // MARK: isWatertight/isConvex

    func testCubeIsWatertightAndConvex() {
        let mesh = Mesh.cube()
        XCTAssertEqual(mesh.watertightIfSet, true)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
    }

    func testInvertedCubeIsWatertightButNotConvex() {
        let mesh = Mesh.cube().inverted()
        XCTAssertEqual(mesh.watertightIfSet, true)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertFalse(mesh.isKnownConvex)
        XCTAssertFalse(mesh.isActuallyConvex)
    }

    func testCubeWithFlippedFaceIsWatertightButNotConvex() {
        let cube = Mesh.cube()
        for i in 0 ..< 6 {
            var polygons = cube.polygons
            polygons[i] = polygons[i].inverted()
            XCTAssert(polygons.areWatertight)
            let mesh = Mesh(polygons)
            XCTAssert(mesh.isWatertight)
            XCTAssertFalse(mesh.isKnownConvex)
            XCTAssertFalse(mesh.isActuallyConvex)
        }
    }

    func testCubeWithMissingFaceIsConvexButNotWatertight() {
        let cube = Mesh.cube()
        for i in 0 ..< 6 {
            var polygons = cube.polygons
            polygons.remove(at: i)
            XCTAssertFalse(polygons.areWatertight)
            let mesh = Mesh(polygons)
            XCTAssertFalse(mesh.isWatertight)
            XCTAssertFalse(mesh.isKnownConvex)
            XCTAssertTrue(mesh.isActuallyConvex)
        }
    }

    func testWithConsistentWindingRepairsFlippedFace() {
        let cube = Mesh.cube()
        var polygons = cube.polygons
        polygons[0] = polygons[0].inverted()

        let mesh = Mesh(polygons).withConsistentWinding()
        XCTAssertEqual(mesh, cube)
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertGreaterThan(mesh.signedVolume, 0)
    }

    func testWithConsistentWindingRepairsInvertedSubmeshesIndependently() {
        let cube = Mesh.cube()
        let mesh = Mesh.merge([
            cube.inverted(),
            cube.translated(by: [2, 0, 0]),
        ])

        let result = mesh.withConsistentWinding()
        XCTAssertEqual(result.submeshes.count, 2)
        XCTAssertTrue(result.submeshes.allSatisfy { $0.signedVolume > 0 })
        XCTAssertEqual(result.signedVolume, cube.signedVolume * 2, accuracy: epsilon)
    }

    func testWindingRepairPreservesNonOrientableComponent() {
        // A triangulated Mobius strip has contradictory shared-edge constraints.
        let count = 8
        let vertices = (0 ..< count).flatMap { i -> [Vector] in
            let angle = Double(i) * .pi * 2 / Double(count)
            return [-0.25, 0.25].map { width in
                let radius = 1 + width * cos(angle / 2)
                return Vector(radius * cos(angle), radius * sin(angle), width * sin(angle / 2))
            }
        }
        let strip = (0 ..< count).flatMap { i -> [Euclid.Polygon] in
            let a = vertices[i * 2], b = vertices[i * 2 + 1]
            let c = vertices[i == count - 1 ? 1 : (i + 1) * 2]
            let d = vertices[i == count - 1 ? 0 : (i + 1) * 2 + 1]
            return [Polygon([a, b, c])!, Polygon([b, d, c])!]
        }
        for offset in strip.indices {
            let polygons = Array(strip[offset...] + strip[..<offset])
            XCTAssertEqual(polygons.withConsistentWinding(isCancelled: { false }), polygons)
        }
        // An unrelated, orientable component can still be repaired.
        let cube = Mesh.cube().translated(by: [3, 0, 0]).polygons
        var polygons = strip + cube
        polygons[strip.count + 1] = polygons[strip.count + 1].inverted()
        XCTAssertEqual(polygons.withConsistentWinding(isCancelled: { false }), strip + cube)
    }

    func testWindingRepairPreservesConflictingLockedFaces() {
        var polygons = Mesh.cube().polygons
        polygons[1] = polygons[1].inverted()
        XCTAssertEqual(polygons.withConsistentWinding(isLocked: { _ in true }, isCancelled: { false }), polygons)
    }

    func testWindingRepairDoesNotReorientUnrepairableClosedComponent() {
        let cube = Mesh.cube().inverted()
        // Duplicate faces create contradictory non-manifold edge winding.
        // A negative total volume is not sufficient reason to invert this mesh.
        let mesh = Mesh(cube.polygons + [cube.polygons[0], cube.polygons[0]])
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertFalse(mesh.polygons.areConsistentlyWound)
        XCTAssertLessThan(mesh.signedVolume, 0)
        XCTAssertEqual(mesh.withConsistentWinding(), mesh)
    }

    func testWindingRepairDoesNotGuessAtNonManifoldEdge() {
        let polygons = [Vector(0, 1, 0), Vector(0, 0, 1), Vector(0, -1, 0)].map {
            Polygon([Vector.zero, .unitX, $0])!
        }
        XCTAssertEqual(polygons.withConsistentWinding(isCancelled: { false }), polygons)
    }

    func testMakeWatertightReconcilesSubdividedNonManifoldEdges() throws {
        let cubes = Mesh.merge([
            Mesh.cube().translated(by: [0, 0.5, 0.5]),
            Mesh.cube().translated(by: [0, -0.5, -0.5]),
        ])
        let edge = try XCTUnwrap(LineSegment(start: [-0.5, 0, 0], end: [0.5, 0, 0]))
        var polygons = cubes.polygons
        for i in polygons.indices where polygons[i].orderedEdges.contains(edge) {
            XCTAssertTrue(polygons[i].insertEdgePoint(.zero))
        }
        // The two long uses match, as do the pairs of shorter uses, so parity
        // alone cannot identify this T-junction at the four-face contact.
        XCTAssertTrue(polygons.areWatertight)
        XCTAssertFalse(polygons.areConsistentlyWound)
        for cacheWatertight in [false, true] {
            let mesh = Mesh(polygons)
            if cacheWatertight { XCTAssertTrue(mesh.isWatertight) }
            let oriented = mesh.withConsistentWinding()
            XCTAssertTrue(oriented.polygons.areConsistentlyWound)
            XCTAssertEqual(oriented.signedVolume, cubes.signedVolume, accuracy: epsilon)
            let result = mesh.makeWatertight()
            XCTAssertTrue(result.isWatertight)
            XCTAssertTrue(result.polygons.areConsistentlyWound)
            XCTAssertEqual(result.polygons.count, polygons.count)
            XCTAssertEqual(result.signedVolume, cubes.signedVolume, accuracy: epsilon)
            for (before, after) in zip(polygons, result.polygons) {
                XCTAssertEqual(before.plane, after.plane)
            }
            XCTAssertEqual(result.makeWatertight(), result)
        }
    }

    func testSphereIsWatertightAndConvex() {
        let mesh = Mesh.sphere()
        XCTAssertEqual(mesh.watertightIfSet, true)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
    }

    func testDetriangulatePreservesKnownWatertightTopology() {
        let cube = Mesh.cube(size: 0.8, material: Color.red)
        let sphere = Mesh.sphere(slices: 48, material: Color.blue)
        let mesh = cube.subtracting(sphere).makeWatertight()
        let triangulated = mesh.triangulate()

        XCTAssertTrue(Mesh(triangulated.polygons).isWatertight)

        let detriangulated = triangulated.detriangulate()

        XCTAssertTrue(detriangulated.isWatertight)
        XCTAssertTrue(Mesh(detriangulated.polygons).isWatertight)
    }

    func testDetessellatePreservesBoundaryVerticesForNonWatertightMesh() throws {
        let midpoint = Vector(1, -1, 0)
        let cube = try Self.segmentedEdgeCube().triangulate()
        let openTriangle = try XCTUnwrap(Polygon([
            Vector(3, 0, 0),
            Vector(3, 1, 0),
            Vector(3, 0, 1),
        ]))
        let mesh = Mesh(cube.polygons + [openTriangle])
        XCTAssertFalse(mesh.isWatertight)

        let detessellated = mesh.detessellate()

        XCTAssertFalse(detessellated.isWatertight)
        XCTAssertEqual(detessellated.polygons.holeEdges, mesh.polygons.holeEdges)
        XCTAssertTrue(detessellated.polygons.flatMap(\.vertices).contains { $0.position == midpoint })
    }

    func testMakeWatertightCapsLargeNonPlanarBoundary() {
        let count = 300
        let boundary = (0 ..< count).map { index -> Vector in
            let angle = Double(index) / Double(count) * .pi * 2
            return [cos(angle), sin(angle), sin(angle * 3) * 0.1]
        }
        let apex = Vector(0, 0, -1)
        let polygons = boundary.indices.map { index in
            Polygon(unchecked: [
                apex,
                boundary[index],
                boundary[(index + 1) % count],
            ])
        }
        let mesh = Mesh(polygons)
        XCTAssertFalse(mesh.isWatertight)
        XCTAssertEqual(mesh.polygons.holeEdges.count, count)

        let repaired = mesh.makeWatertight()

        XCTAssertTrue(repaired.isWatertight)
        XCTAssertTrue(repaired.polygons.areWatertight)
    }

    func testDetessellateRemovesWatertightSafeRedundantVertices() throws {
        let midpoint = Vector(1, -1, 0)
        let mesh = try Self.segmentedEdgeCube()
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertFalse(mesh.isPlanar)
        XCTAssertEqual(mesh.polygons.flatMap(\.vertices).filter { $0.position == midpoint }.count, 2)

        let detessellated = mesh.detessellate()

        XCTAssertTrue(detessellated.isWatertight)
        XCTAssertTrue(Mesh(detessellated.polygons).isWatertight)
        XCTAssertFalse(detessellated.polygons.flatMap(\.vertices).contains { $0.position == midpoint })
    }

    func testDetriangulateRemovesWatertightSafeRedundantVertices() throws {
        let midpoint = Vector(1, -1, 0)
        let mesh = try Self.segmentedEdgeCube()
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertFalse(mesh.isPlanar)

        let detriangulated = mesh.detriangulate()

        XCTAssertTrue(detriangulated.isWatertight)
        XCTAssertTrue(Mesh(detriangulated.polygons).isWatertight)
        XCTAssertFalse(detriangulated.polygons.flatMap(\.vertices).contains { $0.position == midpoint })
    }

    private static func segmentedEdgeCube() throws -> Mesh {
        let p0 = Vector(-1, -1, -1)
        let p1 = Vector(1, -1, -1)
        let p2 = Vector(1, -1, 0)
        let p3 = Vector(1, -1, 1)
        let p4 = Vector(-1, -1, 1)
        let p5 = Vector(1, 1, -1)
        let p6 = Vector(1, 1, 1)
        let p7 = Vector(-1, 1, -1)
        let p8 = Vector(-1, 1, 1)
        let polygons = try [
            [p0, p1, p2, p3, p4],
            [p1, p5, p6, p3, p2],
            [p5, p7, p8, p6],
            [p7, p0, p4, p8],
            [p7, p5, p1, p0],
            [p4, p3, p6, p8],
        ].map { try XCTUnwrap(Polygon($0)) }
        return Mesh(polygons)
    }

    func testFilledPlanarPathHasPlanarStateSet() {
        let mesh = Mesh.fill(.square(), faces: .front)
        XCTAssertEqual(mesh.planarIfSet, true)
        XCTAssertTrue(mesh.isPlanar)
    }

    func testFilledPlanarPathWithFrontAndBackFacesHasPlanarStateSet() {
        let mesh = Mesh.fill(.square())
        XCTAssertEqual(mesh.planarIfSet, true)
        XCTAssertTrue(mesh.isPlanar)
    }

    func testFilledNonPlanarPathHasPlanarStateSet() {
        let path = Path([
            .point(0, 0, 0),
            .point(1, 0, 0),
            .point(1, 1, 1),
            .point(0, 1, 0),
            .point(0, 0, 0),
        ])
        let mesh = Mesh.fill(path, faces: .front)
        XCTAssertEqual(mesh.planarIfSet, false)
        XCTAssertFalse(mesh.isPlanar)
    }

    func testTransformingPlanarMeshPreservesPlanarState() {
        let mesh = Mesh.fill(.square())
        XCTAssertEqual(mesh.planarIfSet, true)
        XCTAssertEqual(mesh.translated(by: .one).planarIfSet, true)
        XCTAssertEqual(mesh.rotated(by: .roll(.pi / 4)).planarIfSet, true)
        XCTAssertEqual(mesh.scaled(by: [1, 2, 3]).planarIfSet, true)
        XCTAssertEqual(mesh.scaled(by: 2).planarIfSet, true)
        XCTAssertEqual(mesh.transformed(by: .translation(.one)).planarIfSet, true)
    }

    func testIcosphereIsWatertightAndConvex() {
        let mesh = Mesh.icosphere()
        XCTAssertEqual(mesh.watertightIfSet, true)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssert(mesh.makeWatertight().isWatertight)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
    }

    func testCubeTubeTexcoordsAreDistributedByHeight() {
        let mesh = Mesh.cube(wrapMode: .tube)
        assertTubeTexcoordsDistributedByHeight(in: mesh)
    }

    func testIcosphereTubeTexcoordsAreDistributedByHeight() {
        let mesh = Mesh.icosphere(wrapMode: .tube)
        assertTubeTexcoordsDistributedByHeight(in: mesh)
    }

    func testCubeMappedMatchesDefaultCubeTexcoords() {
        let mesh = Mesh.cube(wrapMode: .none).cubeMapped()
        let expected = Mesh.cube()
        assertTexcoords(in: mesh, equalTexcoordsIn: expected)
    }

    func testCubeBoxWrapModeUsesDefaultMapping() {
        let mesh = Mesh.cube(wrapMode: .box)
        let expected = Mesh.cube()
        assertTexcoords(in: mesh, equalTexcoordsIn: expected)
    }

    func testIcosphereBoxWrapModeUsesCubeMapping() {
        let mesh = Mesh.icosphere(wrapMode: .box)
        let expected = Mesh.icosphere(wrapMode: .none).cubeMapped()
        assertTexcoords(in: mesh, equalTexcoordsIn: expected)
    }

    func testLatheBoxWrapModeUsesCubeMapping() {
        let profile = Path([
            .point(0, 1),
            .point(-1, 1),
            .point(-1, -1),
            .point(0, -1),
        ])
        let mesh = Mesh.lathe(profile, wrapMode: .box)
        let expected = Mesh.lathe(profile, wrapMode: .none).cubeMapped()
        assertTexcoords(in: mesh, equalTexcoordsIn: expected)
    }

    func testLatheCircleIsWatertightAndConvex() {
        let mesh = Mesh.lathe(.circle())
        XCTAssertNil(mesh.watertightIfSet)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertFalse(mesh.isKnownConvex) // can't determine this yet
        XCTAssert(mesh.isActuallyConvex)
    }

    func testLatheOffsetCircleIsWatertightButNotConvex() {
        let mesh = Mesh.lathe(.circle().translated(by: [1, 0]))
        XCTAssertNil(mesh.watertightIfSet)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertFalse(mesh.isKnownConvex)
        XCTAssertFalse(mesh.isActuallyConvex)
    }

    func testFilledSquareIsWatertightAndConvex() {
        let mesh = Mesh.fill(.square())
        XCTAssertEqual(mesh.watertightIfSet, true)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
    }

    func testOpenSquareIsConvexButNotWatertight() {
        let mesh = Mesh.fill(.square(), faces: .front)
        XCTAssertEqual(mesh.watertightIfSet, false)
        XCTAssertFalse(mesh.isWatertight)
        XCTAssertFalse(mesh.polygons.areWatertight)
        XCTAssertTrue(mesh.isKnownConvex)
        XCTAssertTrue(mesh.isActuallyConvex)
    }

    func testFilledLetterOIsWatertightButNotConvex() {
        #if canImport(CoreText)
        let mesh = Mesh.fill(.text("O"))
        XCTAssertEqual(mesh.watertightIfSet, true)
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertTrue(mesh.polygons.areWatertight)
        XCTAssertFalse(mesh.isKnownConvex)
        XCTAssertFalse(mesh.isActuallyConvex)
        #endif
    }

    func testLetterGIsWatertightButNotConvex() {
        #if canImport(CoreText)
        let mesh = Mesh.fill(.text("G"))
        XCTAssertEqual(mesh.watertightIfSet, true)
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertTrue(mesh.polygons.areWatertight)
        XCTAssertFalse(mesh.isKnownConvex)
        XCTAssertFalse(mesh.isActuallyConvex)
        #endif
    }

    func testOpenShapeExtrusionIsWatertightButNotConvex() {
        let path = Path([.point(0, 0), .point(1, 0), .point(1, 1), .point(0, 1)])
        let mesh = Mesh.extrude(path)
        XCTAssertEqual(mesh.watertightIfSet, true)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertFalse(mesh.isKnownConvex)
        XCTAssertFalse(mesh.isActuallyConvex)
    }

    func testSingleSidedOpenShapeExtrusionIsNotWatertight() {
        let path = Path([.point(0, 0), .point(1, 0), .point(1, 1), .point(0, 1)])
        let mesh = Mesh.extrude(path, faces: .front)
        XCTAssertNil(mesh.watertightIfSet)
        XCTAssertFalse(mesh.isWatertight)
        XCTAssertFalse(mesh.polygons.areWatertight)
    }

    func testMergedMeshNotAssumedToBeWatertight() {
        let cube = Mesh.cube()
        XCTAssert(cube.isWatertight)
        let mesh = cube.merge(.sphere())
        XCTAssertNil(mesh.watertightIfSet)
        XCTAssert(mesh.isWatertight)
    }

    func testMultimergedMeshesNotAssumedToBeWatertight() {
        let cube = Mesh.cube()
        XCTAssert(cube.isWatertight)
        let mesh = Mesh.merge([cube, .sphere(), .cylinder()])
        XCTAssertNil(mesh.watertightIfSet)
        XCTAssert(mesh.isWatertight)
    }

    func testOddEdgeNumberDoesntConfuseWatertightCheck() {
        let polygons = [
            Polygon(unchecked: [[-1, 0, -1], [0, 0], [0, 1], [-1, 1, -1]]),
            Polygon(unchecked: [[0, 0], [0, 1], [0, 1, 1], [0, 0, 1]]),
            Polygon(unchecked: [[0, 0], [0, 0, 1], [0, 1, 1], [0, 1]]),
            Polygon(unchecked: [[0, 0], [1, 0, -1], [1, 1, -1], [0, 1]]),
            Polygon(unchecked: [[-1, 0, -1], [1, 0, -1], [1, 1, -1], [-1, 1, -1]]),
            Polygon(unchecked: [[-1, 0, -1], [1, 0, -1], [0, 0, 0]]),
            Polygon(unchecked: [[1, 1, -1], [-1, 1, -1], [0, 1, 0]]),
        ]
        let mesh = Mesh(polygons)
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertFalse(mesh.isKnownConvex)
        XCTAssertFalse(mesh.isActuallyConvex)
    }

    func testOddEdgeNumberDoesntConfuseWatertightCheck2() {
        let polygons = [
            Polygon(unchecked: [[-1, 0, -1], [0, 0], [0, 1], [-1, 1, -1]]),
            Polygon(unchecked: [[0, 0], [0, 1], [0, 1, 1], [0, 0, 1]]),
            Polygon(unchecked: [[0, 0], [1, 0, -1], [1, 1, -1], [0, 1]]),
            Polygon(unchecked: [[-1, 0, -1], [1, 0, -1], [1, 1, -1], [-1, 1, -1]]),
            Polygon(unchecked: [[-1, 0, -1], [1, 0, -1], [0, 0, 0]]),
            Polygon(unchecked: [[1, 1, -1], [-1, 1, -1], [0, 1, 0]]),
        ]
        let mesh = Mesh(polygons)
        XCTAssertFalse(mesh.isWatertight)
        XCTAssertFalse(mesh.isActuallyConvex)
    }

    // MARK: makeWatertight

    func testAddMissingTriangleVertex() {
        let a = Polygon(unchecked: [
            [0, 0],
            [0, -2],
            [2, 0],
        ])
        let b = Polygon(unchecked: [
            [2, 0],
            [1, -1],
            [2, -2],
        ])
        let m = Mesh([a, b])
        let m2 = m.makeWatertight()
        XCTAssertEqual(m2.polygons[0].vertices.count, 4)
    }

    func testMakeWatertightIsDeterministic() {
        let a = Mesh.cube(size: 0.8)
        let b = Mesh.sphere(slices: 16)
        let c = a.subtracting(b)
        XCTAssertFalse(c.isWatertight)
        #if !arch(wasm32)
        XCTAssertEqual(c.triangulate().polygons.count, 336)
        #endif
        let d = c.makeWatertight()
        XCTAssertTrue(d.isWatertight)
        XCTAssertTrue(d.polygons.areWatertight)
        let fingerprint = d.orderedFingerprint
        for _ in 0 ..< 20 {
            XCTAssertEqual(c.makeWatertight().orderedFingerprint, fingerprint)
        }
        #if !arch(wasm32)
        XCTAssertEqual(d.triangulate().polygons.count, 524)
        #endif
    }

    func testMakeWatertightCanBeCancelledImmediately() {
        let mesh = Mesh.cube().makeWatertight {
            true
        }
        XCTAssert(mesh.isEmpty)
    }

    func testMakeWatertightCanBeCancelled() {
        let mesh = Mesh(Mesh.sphere(slices: 128).polygons)
        nonisolated(unsafe) var checks = 0
        let result = mesh.makeWatertight {
            checks += 1
            return checks > 1
        }
        XCTAssertGreaterThan(checks, 1)
        XCTAssertFalse(result.isEmpty)
        XCTAssertEqual(result.polygons, mesh.polygons)
    }

    func testMakeWatertightCancellationDuringOpenMeshEdgeScan() {
        let mesh = Mesh(Array(Mesh.cube().polygons.dropLast()))
        XCTAssertFalse(mesh.isWatertight)
        nonisolated(unsafe) var checks = 0
        let result = mesh.makeWatertight {
            checks += 1
            return checks >= 2
        }
        XCTAssertEqual(result.polygons, mesh.polygons)
        XCTAssertFalse(result.isWatertight)
    }

    func testMakeWatertightCancellationAtEveryCheckpointPreservesInput() {
        let cube = Mesh.cube()
        let open = Mesh(Array(cube.polygons.dropLast()))
        let uncached = Mesh(cube.polygons)
        let reversed = Mesh(cube.polygons.enumerated().map { index, polygon in
            index == 0 ? polygon.inverted() : polygon
        })
        XCTAssertTrue(reversed.isWatertight) // Exercise the cached, inconsistent-winding path.
        for mesh in [open, uncached, reversed] {
            nonisolated(unsafe) var total = 0
            let complete = mesh.makeWatertight {
                total += 1
                return false
            }
            XCTAssertTrue(complete.isWatertight)
            XCTAssertGreaterThan(total, 1)
            for checkpoint in 2 ... total {
                let input = Mesh(mesh.polygons)
                if mesh.watertightIfSet != nil {
                    _ = input.isWatertight
                }
                nonisolated(unsafe) var checks = 0
                let result = input.makeWatertight {
                    checks += 1
                    return checks >= checkpoint
                }
                XCTAssertEqual(result.polygons, mesh.polygons, "Cancelled at checkpoint \(checkpoint)")
                XCTAssertEqual(result.isWatertight, result.polygons.areWatertight)
            }
        }
    }

    func testMakeExtrudedTextWatertight() {
        #if canImport(CoreText)
        let detail = 16
        let font = CTFontCreateWithName("comic sans ms" as CFString, 1, nil)
        var mesh = Mesh.difference([
            .union(Path.text("Hello\nWorld!", font: font, detail: detail / 8).map {
                .extrude($0, along: .circle(radius: 0.5, segments: detail))
            }),
            .cube(size: 12).translated(by: [6, 0]),
        ])
        XCTAssertFalse(mesh.isWatertight)
        mesh = mesh.makeWatertight()
        XCTAssertTrue(mesh.isWatertight)
        #endif
    }

    func testMakeCompoundExtrudedTextWatertight() {
        #if canImport(CoreText)
        let detail = 16
        let font = CTFontCreateWithName("comic sans ms" as CFString, 1, nil)
        let paths = Path.text("Hello\nWorld!", font: font, detail: detail / 8)
        let circle = Path.circle(radius: 0.5, segments: detail)
        let text = Mesh.extrude(
            Path(subpaths: paths),
            along: circle
        ).translated(by: [6, 0])
        let expectedText = Mesh.union(paths.map {
            Mesh.extrude($0, along: circle)
        }).translated(by: [6, 0])
        XCTAssertEqual(text.bounds, expectedText.bounds)
        var mesh = Mesh.difference([
            text,
            .cube(size: 12),
        ])
        XCTAssertFalse(mesh.isWatertight)
        mesh = mesh.makeWatertight()
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertTrue(text.bounds.contains(mesh.bounds), "\(text.bounds) does not contain \(mesh.bounds)")
        #endif
    }

    func testMakeWatertightCapUsesSurroundingMaterial() throws {
        let red = Color(red: 1, green: 0, blue: 0)
        let blue = Color(red: 0, green: 0, blue: 1)
        let mesh = Mesh(openBoxPolygons(topMaterials: [red, red, blue, red]))

        let watertight = mesh.makeWatertight()
        let cap = try XCTUnwrap(watertight.polygons.first(where: { polygon in
            polygon.vertices.allSatisfy { $0.position.z == 1 }
        }))

        XCTAssertTrue(watertight.isWatertight)
        XCTAssertEqual(cap.material, red)
    }

    func testMakeWatertightCapMaterialTieUsesFirstSurroundingMaterial() throws {
        let red = Color(red: 1, green: 0, blue: 0)
        let blue = Color(red: 0, green: 0, blue: 1)
        let mesh = Mesh(openBoxPolygons(topMaterials: [red, blue, red, blue]))

        let watertight = mesh.makeWatertight()
        let cap = try XCTUnwrap(watertight.polygons.first(where: { polygon in
            polygon.vertices.allSatisfy { $0.position.z == 1 }
        }))

        XCTAssertTrue(watertight.isWatertight)
        XCTAssertEqual(cap.material, red)
    }

    func testMakeWatertightCapUsesInterpolatedNormalsAndTexcoords() throws {
        let red = Color(red: 1, green: 0, blue: 0)
        let mesh = Mesh(openBoxPolygons(topMaterials: [red, red, red, red]))

        let watertight = mesh.makeWatertight()
        let cap = try XCTUnwrap(watertight.polygons.first(where: { polygon in
            polygon.vertices.allSatisfy { $0.position.z == 1 }
        }))

        XCTAssertTrue(watertight.isWatertight)
        XCTAssertFalse(cap.hasVertexNormals)
        XCTAssertTrue(cap.hasTexcoords)
        for vertex in cap.vertices {
            XCTAssert(vertex.normal.isApproximatelyEqual(to: cap.plane.normal))
            XCTAssert((0 ... 1).contains(vertex.texcoord.x))
            XCTAssert((0 ... 1).contains(vertex.texcoord.y))
        }
        XCTAssertGreaterThan(Set(cap.vertices.map(\.texcoord)).count, 1)
    }

    func testMakeWatertightCapPreservesBoundaryVertexColors() {
        let red = Color(red: 1, green: 0, blue: 0)
        let sidePolygons = Mesh.extrude(
            .circle(color: red),
            along: Path([
                .point(0, 0),
                .point(1, 0),
                .point(1, 0, 1),
            ])
        ).polygons.filter {
            abs($0.plane.normal.x) < 0.9 && abs($0.plane.normal.z) < 0.9
        }

        let watertight = Mesh(sidePolygons).makeWatertight()
        let vertices = watertight.polygons.flatMap(\.vertices)

        XCTAssertFalse(vertices.isEmpty)
        XCTAssertTrue(watertight.isWatertight)
        XCTAssertTrue(watertight.hasVertexColors)
        XCTAssertTrue(vertices.allSatisfy { $0.color == red })
    }

    func testMeshIntersectionReconcilesClippingCracks() {
        let rotation = Rotation.yaw(.radians(0.0123121232135 * .pi))
        let box = Mesh.cube(size: 0.5).triangulate().rotated(by: rotation)
        let cutter = Mesh.sphere(radius: 0.1, slices: 64, wrapMode: .none)
            .translated(by: [0.2162137794494629, 0.15651879429817198, 0.24216435909271242])
            .rotated(by: rotation)

        let boundary = Path(box.edges(intersecting: cutter).sorted())

        XCTAssertFalse(boundary.isEmpty)
        XCTAssertEqual(boundary.subpaths.count, 1)
        XCTAssertTrue(boundary.isClosed)
    }

    func testMeshIntersectionPreservesSmallSeparateContours() {
        let box = Mesh.cube(size: 2)
        let large = Mesh.sphere(radius: 0.2, slices: 32).translated(by: [-0.5, 0, 1])
        let small = Mesh.sphere(radius: 0.002, slices: 32).translated(by: [0.5, 0, 1])

        let boundary = Path(box.edges(intersecting: large.merge(small)).sorted())

        XCTAssertEqual(boundary.subpaths.count, 2)
        XCTAssertTrue(boundary.isClosed)
        XCTAssertTrue(boundary.subpaths.contains { $0.length < 0.02 })
    }

    // MARK: plane intersection

    func testCubePlaneIntersection() {
        let mesh = Mesh.cube()
        let plane = Plane(unchecked: .unitX, pointOnPlane: .zero)
        let edges = mesh.edges(intersecting: plane)
        XCTAssertEqual(edges, [
            LineSegment(start: [0, 0.5, -0.5], end: [0, 0.5, 0.5]),
            LineSegment(start: [0, -0.5, -0.5], end: [0, -0.5, 0.5]),
            LineSegment(start: [0, -0.5, 0.5], end: [0, 0.5, 0.5]),
            LineSegment(start: [0, -0.5, -0.5], end: [0, 0.5, -0.5]),
        ])
    }

    func testCubeTouchingPlane() {
        let mesh = Mesh.cube().translated(by: [-0.5, 0])
        let plane = Plane(unchecked: .unitX, pointOnPlane: .zero)
        let edges = mesh.edges(intersecting: plane)
        XCTAssertEqual(edges, [
            LineSegment(start: [0, 0.5, -0.5], end: [0, 0.5, 0.5]),
            LineSegment(start: [0, -0.5, -0.5], end: [0, -0.5, 0.5]),
            LineSegment(start: [0, -0.5, 0.5], end: [0, 0.5, 0.5]),
            LineSegment(start: [0, -0.5, -0.5], end: [0, 0.5, -0.5]),
        ])
    }

    func testCubeTouchingPlane2() {
        let mesh = Mesh.cube().translated(by: [0.5, 0])
        let plane = Plane(unchecked: .unitX, pointOnPlane: .zero)
        let edges = mesh.edges(intersecting: plane)
        XCTAssertEqual(edges, [
            LineSegment(start: [0, 0.5, -0.5], end: [0, 0.5, 0.5]),
            LineSegment(start: [0, -0.5, -0.5], end: [0, -0.5, 0.5]),
            LineSegment(start: [0, -0.5, 0.5], end: [0, 0.5, 0.5]),
            LineSegment(start: [0, -0.5, -0.5], end: [0, 0.5, -0.5]),
        ])
    }

    func testPentagonSpanningPlane() {
        let mesh = Mesh.fill(.circle(segments: 5))
        let plane = Plane(unchecked: .unitX, pointOnPlane: .zero)
        let edges = mesh.edges(intersecting: plane)
        XCTAssertEqual(edges, [
            LineSegment(start: [0, -0.404508497187], end: [0, 0.5]),
        ])
    }

    func testDiamondSpanningPlane() {
        let mesh = Mesh.fill(.circle(segments: 4))
        let plane = Plane(unchecked: .unitX, pointOnPlane: .zero)
        let edges = mesh.edges(intersecting: plane)
        XCTAssertEqual(edges, [
            LineSegment(start: [0, -0.5], end: [0, 0.5]),
        ])
    }

    // MARK: submeshes

    func testSubmeshes() {
        let sphere = Mesh.sphere()
        let cube = Mesh.cube(size: 0.8)
        let mesh = sphere.merge(cube)
        XCTAssertEqual(mesh.submeshes.count, 2)
        XCTAssertEqual(mesh.submeshes.first, sphere)
        XCTAssertEqual(Set(mesh.submeshes.last?.polygons ?? []), Set(cube.polygons))
    }

    func testSubmeshesDontCreateCircularReference() {
        weak var material: AnyObject?
        do {
            let temp = NSObject()
            material = temp
            let mesh = Mesh.sphere(material: temp)
            XCTAssertEqual(mesh.submeshes, [mesh])
        }
        XCTAssertNil(material)
    }

    func testSubmeshesDontCreateCircularReference2() {
        weak var material: AnyObject?
        do {
            let temp = NSObject()
            material = temp
            let mesh = Mesh.sphere(material: temp)
            XCTAssertEqual(mesh.submeshes, [mesh])
            let mesh2 = Mesh(
                unchecked: mesh.polygons,
                bounds: mesh.bounds,
                bsp: nil,
                isConvex: true,
                isWatertight: mesh.watertightIfSet,
                isPlanar: mesh.planarIfSet,
                submeshes: mesh.submeshes
            )
            XCTAssertEqual(mesh2.submeshes, [mesh2])
            XCTAssertEqual(mesh2.submeshes, [mesh])
        }
        XCTAssertNil(material)
    }

    // MARK: surfaceArea

    func testCubeArea() {
        let mesh = Mesh.cube()
        XCTAssertEqual(mesh.surfaceArea, 6)
    }

    func testSquareArea() {
        let mesh = Mesh.fill(.square())
        XCTAssertEqual(mesh.surfaceArea, 2)
    }

    // MARK: signedVolume

    func testCubeVolume() {
        let mesh = Mesh.cube(size: 2)
        XCTAssertEqual(mesh.signedVolume, 8)
    }

    func testSphereVolume() {
        let mesh = Mesh.sphere(slices: 128, stacks: 64)
        XCTAssertEqual(mesh.signedVolume, (4.0 / 3) * .pi * pow(0.5, 3), accuracy: 0.001)
    }

    func testSquareVolume() {
        let mesh = Mesh.fill(.square())
        XCTAssertEqual(mesh.signedVolume, 0)
    }

    func testInvertedCubeVolume() {
        let mesh = Mesh.cube(size: 2).inverted()
        XCTAssertEqual(mesh.signedVolume, -8)
    }

    // MARK: intersects

    func testCubeContainsPoint() {
        let edgePoints: [Vector] = [
            [0.5, 0, 0],
            [0, 0.5, 0],
            [0, 0, 0.5],
            [0.5, 0.5, 0],
            [0, 0.5, 0.5],
            [0.5, 0, 0.5],
            [-0.5, 0, 0],
            [0, -0.5, 0],
            [0, 0, -0.5],
            [-0.5, -0.5, 0],
            [0, -0.5, -0.5],
            [-0.5, 0, -0.5],
        ]
        let insidePoints = [.zero] + edgePoints.map { $0 * 0.999 }
        let outsidePoints = edgePoints.map { $0 * 1.001 }
        let mesh = Mesh.cube()
        let bsp = BSP(mesh) { false }
        for point in insidePoints {
            XCTAssertTrue(mesh.intersects(point))
            XCTAssertTrue(bsp.intersects(point))
        }
        for point in outsidePoints {
            XCTAssertFalse(mesh.intersects(point))
            XCTAssertFalse(bsp.intersects(point))
        }
    }

    func testSquareContainsPoint() {
        let edgePoints: [Vector] = [
            [0.5, 0],
            [0, 0.5],
            [0.5, 0.5],
            [-0.5, 0],
            [0, -0.5],
            [-0.5, -0.5],
        ]
        let insidePoints = [.zero] + edgePoints.map { $0 * 0.999 }
        let outsidePoints = edgePoints.map { $0 * 1.001 }
            + insidePoints.translated(by: .unitZ * (planeEpsilon * 2))
            + insidePoints.translated(by: .unitZ * (-planeEpsilon * 2))
        let mesh = Mesh.fill(.square())
        let bsp = BSP(mesh) { false }
        let r = Rotation(roll: .pi / 3)
        for point in insidePoints {
            XCTAssertTrue(mesh.intersects(point))
            XCTAssertTrue(bsp.intersects(point))
            XCTAssertTrue(mesh.rotated(by: r).intersects(point.rotated(by: r)))
        }
        for point in outsidePoints {
            XCTAssertFalse(mesh.intersects(point))
            XCTAssertFalse(bsp.intersects(point))
            XCTAssertFalse(mesh.rotated(by: r).intersects(point.rotated(by: r)))
        }
    }

    func testSphereContainsPoint() {
        let edgePoints = ([
            [0.5, 0, 0],
            [0, 0.5, 0],
            [0, 0, 0.5],
            [0.5, 0.5, 0],
            [0, 0.5, 0.5],
            [0.5, 0, 0.5],
            [-0.5, 0, 0],
            [0, -0.5, 0],
            [0, 0, -0.5],
            [-0.5, -0.5, 0],
            [0, -0.5, -0.5],
            [-0.5, 0, -0.5],
        ] as [Vector]).map { $0.normalized() * 0.5 }
        let insidePoints = [.zero] + edgePoints.map { $0 * 0.999 }
        let outsidePoints = edgePoints.map { $0 * 1.001 }
        let mesh = Mesh.sphere(slices: 8, stacks: 4)
        let bsp = BSP(mesh) { false }
        for point in insidePoints {
            XCTAssertTrue(mesh.intersects(point))
            XCTAssertTrue(bsp.intersects(point))
        }
        for point in outsidePoints {
            XCTAssertFalse(mesh.intersects(point))
            XCTAssertFalse(bsp.intersects(point))
        }
    }

    func testLContainsPoint() {
        let edgePoints: [Vector] = [
            [0, 0, 0],
            [0, 0.5, 0],
            [-0.5, 0, 0],
        ].translated(by: [-0.25, 0.25])
        let insidePoints = [.zero] + edgePoints.map { $0 * 0.999 }
        let outsidePoints = edgePoints.map { $0 * 1.001 }
        let mesh = Mesh
            .cube(size: [2, 2, 1])
            .subtracting(Mesh.cube().translated(by: [-0.5, 0.5, 0]))
            .translated(by: [-0.25, 0.25])
        let bsp = BSP(mesh) { false }
        for point in insidePoints {
            XCTAssertTrue(mesh.intersects(point))
            XCTAssertTrue(bsp.intersects(point))
        }
        for point in outsidePoints {
            XCTAssertFalse(mesh.intersects(point))
            XCTAssertFalse(bsp.intersects(point))
        }
    }

    // MARK: Optimization

    func testMeshWithoutTexcoords() {
        let mesh = Mesh.cube().withoutTexcoords()
        XCTAssertFalse(mesh.hasTexcoords)
    }

    func testMeshWithoutVertexNormals() {
        let cube = Mesh.cube()
        XCTAssertFalse(cube.hasVertexNormals)
        let sphere = Mesh.sphere().smoothingNormals(forAnglesGreaterThan: .zero)
        XCTAssertFalse(sphere.hasVertexNormals)
    }

    func testSmoothingNormalsWeightsCoplanarPolygonGroups() {
        let center = Vertex(0, 0, 0)
        let topCorners = [
            Vertex(-1, 0, -1),
            Vertex(1, 0, -1),
            Vertex(1, 0, 1),
            Vertex(-1, 0, 1),
        ]
        let bottomCorners = [
            Vertex(-1, -0.2, -1),
            Vertex(1, -0.2, -1),
            Vertex(1, -0.2, 1),
            Vertex(-1, -0.2, 1),
        ]
        let top = topCorners.indices.map { i in
            Polygon(unchecked: [
                center,
                topCorners[(i + 1) % topCorners.count],
                topCorners[i],
            ])
        }
        let sides = topCorners.indices.map { i in
            Polygon(unchecked: [
                topCorners[i],
                topCorners[(i + 1) % topCorners.count],
                bottomCorners[(i + 1) % bottomCorners.count],
                bottomCorners[i],
            ])
        }

        let mesh = Mesh(top + sides).smoothingNormals(forAnglesGreaterThan: .pi)
        let smoothedTop = mesh.polygons.prefix(top.count)
        for polygon in smoothedTop {
            for vertex in polygon.vertices {
                XCTAssertEqual(vertex.normal.y, 1, accuracy: 0.02)
            }
        }
    }

    func testSmoothingNormalsReconstructsSmoothSphereNormals() {
        let sphere = Mesh.sphere(slices: 32)
        let smoothed = sphere.flatteningNormals().smoothingNormals(forAnglesGreaterThan: .pi)
        for (expected, actual) in zip(sphere.polygons, smoothed.polygons) {
            for (expected, actual) in zip(expected.vertices, actual.vertices) {
                XCTAssertEqual(actual.position, expected.position)
                XCTAssertGreaterThan(actual.normal.dot(expected.normal), 0.99)
            }
        }
    }

    func testSmoothingNormalsForPiSmoothsAllSphereFacesAtEachVertex() {
        let smoothed = Mesh.sphere(slices: 32)
            .flatteningNormals()
            .smoothingNormals(forAnglesGreaterThan: .pi)

        var normalsByPosition = [Vector: Vector]()
        for polygon in smoothed.polygons {
            for vertex in polygon.vertices {
                if let normal = normalsByPosition[vertex.position] {
                    XCTAssertEqual(vertex.normal, normal)
                } else {
                    normalsByPosition[vertex.position] = vertex.normal
                }
            }
        }
    }

    func testSmoothingNormalsAreIndependentOfPolygonOrder() throws {
        struct VertexKey: Hashable {
            let position: Vector
            let plane: Plane
        }

        func normalsByVertex(in mesh: Mesh) -> [VertexKey: Vector] {
            var result = [VertexKey: Vector]()
            for polygon in mesh.polygons {
                for vertex in polygon.vertices {
                    result[VertexKey(position: vertex.position, plane: polygon.plane)] = vertex.normal
                }
            }
            return result
        }

        let polygons = Mesh.sphere(slices: 32).flatteningNormals().polygons
        let forward = Mesh(polygons).smoothingNormals(forAnglesGreaterThan: .pi)
        let reversed = Mesh(Array(polygons.reversed())).smoothingNormals(forAnglesGreaterThan: .pi)
        let expectedNormals = normalsByVertex(in: forward)

        XCTAssertEqual(normalsByVertex(in: reversed).count, expectedNormals.count)
        for (key, normal) in normalsByVertex(in: reversed) {
            let expectedNormal = try XCTUnwrap(expectedNormals[key])
            XCTAssertEqual(normal, expectedNormal)
        }
    }

    // MARK: Reflection

    func testQuadReflectionAlongPlane() {
        let quad = Polygon(unchecked: [
            Vertex(-0.5, 1.0, 0.5, normal: .unitY, texcoord: [0.0, 1.0], color: .black),
            Vertex(0.5, 1.0, 0.5, normal: .unitY, texcoord: [1.0, 1.0], color: .black),
            Vertex(0.5, 1.0, -0.5, normal: .unitY, texcoord: [1.0, 0.0], color: .white),
            Vertex(-0.5, 1.0, -0.5, normal: .unitY, texcoord: [0.0, 0.0], color: .white),
        ])

        let expected = Polygon(unchecked: [
            Vertex(-0.5, -1.0, -0.5, normal: -.unitY, texcoord: [0.0, 0.0], color: .white),
            Vertex(0.5, -1.0, -0.5, normal: -.unitY, texcoord: [1.0, 0.0], color: .white),
            Vertex(0.5, -1.0, 0.5, normal: -.unitY, texcoord: [1.0, 1.0], color: .black),
            Vertex(-0.5, -1.0, 0.5, normal: -.unitY, texcoord: [0.0, 1.0], color: .black),
        ])

        let reflection = quad.reflected(along: .xz)

        XCTAssertEqual(reflection.plane.normal, -.unitY)
        XCTAssertEqual(reflection.vertices, expected.vertices)
    }
}

private extension MeshTests {
    func assertTexcoords(
        in mesh: Mesh,
        equalTexcoordsIn expected: Mesh,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(mesh.polygons.count, expected.polygons.count, file: file, line: line)
        for (polygon, expectedPolygon) in zip(mesh.polygons, expected.polygons) {
            XCTAssertEqual(polygon.vertices.count, expectedPolygon.vertices.count, file: file, line: line)
            for (vertex, expectedVertex) in zip(polygon.vertices, expectedPolygon.vertices) {
                XCTAssertEqual(vertex.position, expectedVertex.position, file: file, line: line)
                XCTAssertEqual(vertex.texcoord, expectedVertex.texcoord, file: file, line: line)
            }
        }
    }

    func assertTubeTexcoordsDistributedByHeight(
        in mesh: Mesh,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let bounds = mesh.bounds
        let height = bounds.size.y
        XCTAssertGreaterThan(height, epsilon, file: file, line: line)
        for polygon in mesh.polygons {
            for vertex in polygon.vertices {
                let expectedY = (bounds.max.y - vertex.position.y) / height
                XCTAssertEqual(vertex.texcoord.y, expectedY, accuracy: epsilon, file: file, line: line)
                XCTAssert((0 ... 1).contains(vertex.texcoord.y), file: file, line: line)
            }
        }
    }

    func openBoxPolygons(topMaterials: [Mesh.Material?]) -> [Euclid.Polygon] {
        precondition(topMaterials.count == 4)
        let bottom = Polygon(unchecked: [
            [-1, -1, -1],
            [-1, 1, -1],
            [1, 1, -1],
            [1, -1, -1],
        ])
        let front = Polygon([
            [-1, -1, -1],
            [1, -1, -1],
            [1, -1, 1],
            [-1, -1, 1],
        ], material: topMaterials[0])!
        let right = Polygon([
            [1, -1, -1],
            [1, 1, -1],
            [1, 1, 1],
            [1, -1, 1],
        ], material: topMaterials[1])!
        let back = Polygon([
            [1, 1, -1],
            [-1, 1, -1],
            [-1, 1, 1],
            [1, 1, 1],
        ], material: topMaterials[2])!
        let left = Polygon([
            [-1, 1, -1],
            [-1, -1, -1],
            [-1, -1, 1],
            [-1, 1, 1],
        ], material: topMaterials[3])!
        return [bottom, front, right, back, left]
    }
}
