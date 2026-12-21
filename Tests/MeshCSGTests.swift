//
//  MeshCSGTests.swift
//  GeometryScriptTests
//
//  Created by Nick Lockwood on 31/10/2018.
//  Copyright © 2018 Nick Lockwood. All rights reserved.
//

@testable import Euclid
import XCTest

final class MeshCSGTests: XCTestCase {
    // MARK: Subtraction / Difference

    func testPlanarityAfterDifference() {
        let sheet = Path.square(size: 2)
        let face = Mesh.fill(sheet)
        let sheets = face.merge(face.translated(by: [0, 0, 3]))
        XCTAssertFalse(sheets.isPlanar)
        let remainder = sheets.subtracting(.cube(center: [0, 0, 3], size: 2.5))
        XCTAssertEqual(remainder.isPlanar, Mesh(remainder.polygons).isPlanar)
        XCTAssertEqual(remainder.inset(by: 0.25).bounds.size, [1.5, 1.5, 0])
    }

    func testSubtractCoincidingBoxes() {
        let a = Mesh.cube()
        let b = Mesh.cube()
        let c = a.subtracting(b)
        XCTAssert(c.polygons.isEmpty)
        XCTAssertEqual(c, .difference([a, b]))
    }

    func testSubtractCoincidingBoxesWhenTriangulated() {
        let a = Mesh.cube().triangulate()
        let b = Mesh.cube().triangulate()
        let c = a.subtracting(b)
        XCTAssert(c.polygons.isEmpty)
        XCTAssertEqual(c, .difference([a, b]))
    }

    func testSubtractAdjacentBoxes() {
        let a = Mesh.cube()
        let b = Mesh.cube().translated(by: .unitX)
        let c = a.subtracting(b)
        XCTAssertEqual(c.bounds, a.bounds)
        XCTAssertEqual(c, .difference([a, b]))
    }

    func testSubtractOverlappingBoxes() {
        let a = Mesh.cube()
        let b = Mesh.cube().translated(by: [0.5, 0, 0])
        let c = a.subtracting(b)
        XCTAssertEqual(c.bounds, Bounds(
            min: [-0.5, -0.5, -0.5],
            max: [0, 0.5, 0.5]
        ))
        XCTAssertEqual(c, .difference([a, b]))
    }

    func testSubtractEmptyMesh() {
        let a = Mesh.empty
        let b = Mesh.cube()
        XCTAssertEqual(a.subtracting(b), a)
        XCTAssertEqual(b.subtracting(a), b)
        XCTAssertEqual(a.subtracting(b), .difference([a, b]))
        XCTAssertEqual(b.subtracting(a), .difference([b, a]))
    }

    func testSubtractIsDeterministic() {
        let a = Mesh.cube(size: 0.8)
        let b = Mesh.sphere(slices: 16)
        let c = a.subtracting(b)
        #if !arch(wasm32)
        XCTAssertEqual(c.polygons.count, 188)
        #endif
        XCTAssertEqual(c, .difference([a, b]))
    }

    func testDifferenceOfOne() {
        let mesh = Mesh.cube()
        XCTAssertEqual(mesh, .difference([mesh]))
    }

    func testDifferenceOfNone() {
        XCTAssertEqual(Mesh.empty, .difference([]))
    }

    // MARK: Symmetric Difference (XOR)

    func testXorCoincidingCubes() {
        let a = Mesh.cube()
        let b = Mesh.cube()
        let c = a.symmetricDifference(b)
        XCTAssert(c.polygons.isEmpty)
        XCTAssertEqual(c, .symmetricDifference([a, b]))
    }

    func testXorAdjacentCubes() {
        let a = Mesh.cube()
        let b = Mesh.cube().translated(by: .unitX)
        let c = a.symmetricDifference(b)
        XCTAssertEqual(c.bounds, a.bounds.union(b.bounds))
        XCTAssertEqual(c, .symmetricDifference([a, b]))
    }

    func testXorOverlappingCubes() {
        let a = Mesh.cube()
        let b = Mesh.cube().translated(by: [0.5, 0, 0])
        let c = a.symmetricDifference(b)
        XCTAssertEqual(c.bounds, Bounds(
            min: .init(size: -0.5),
            max: [1, 0.5, 0.5]
        ))
        XCTAssertEqual(c, .symmetricDifference([a, b]))
    }

    func testXorWithEmptyMesh() {
        let a = Mesh.empty
        let b = Mesh.cube()
        XCTAssertEqual(a.symmetricDifference(b), b)
        XCTAssertEqual(b.symmetricDifference(a), b)
        XCTAssertEqual(a.symmetricDifference(b), .symmetricDifference([a, b]))
        XCTAssertEqual(b.symmetricDifference(a), .symmetricDifference([b, a]))
    }

    func testXorIsDeterministic() {
        let a = Mesh.cube(size: 0.8)
        let b = Mesh.sphere(slices: 16)
        let c = a.symmetricDifference(b)
        #if !arch(wasm32)
        XCTAssertEqual(c.polygons.count, 322)
        #endif
        XCTAssertEqual(c, .symmetricDifference([a, b]))
    }

    func testXorOfOne() {
        let mesh = Mesh.cube()
        XCTAssertEqual(mesh, .symmetricDifference([mesh]))
    }

    func testXorOfNone() {
        XCTAssertEqual(Mesh.empty, .symmetricDifference([]))
    }

    // MARK: Union

    func testUnionOfCoincidingBoxes() {
        let a = Mesh.cube()
        let b = Mesh.cube()
        let c = a.union(b)
        XCTAssertEqual(c.bounds, a.bounds)
        XCTAssertEqual(c, .union([a, b]))
    }

    func testUnionOfAdjacentBoxes() {
        let a = Mesh.cube()
        let b = Mesh.cube().translated(by: .unitX)
        let c = a.union(b)
        XCTAssertEqual(c.bounds, a.bounds.union(b.bounds))
        XCTAssertEqual(c, .union([a, b]))
    }

    func testUnionOfOverlappingBoxes() {
        let a = Mesh.cube()
        let b = Mesh.cube().translated(by: [0.5, 0, 0])
        let c = a.union(b)
        XCTAssertEqual(c.bounds, Bounds(
            min: .init(size: -0.5),
            max: [1, 0.5, 0.5]
        ))
        XCTAssertEqual(c, .union([a, b]))
    }

    func testUnionWithEmptyMesh() {
        let a = Mesh.empty
        let b = Mesh.cube()
        XCTAssertEqual(a.union(b).bounds, b.bounds)
        XCTAssertEqual(b.union(a).bounds, b.bounds)
        XCTAssertEqual(a.union(b), .union([a, b]))
        XCTAssertEqual(b.union(a), .union([b, a]))
    }

    func testUnionIsDeterministic() {
        let a = Mesh.cube(size: 0.8)
        let b = Mesh.sphere(slices: 16)
        let c = a.union(b)
        #if !arch(wasm32)
        XCTAssertEqual(c.polygons.count, 236)
        #endif
        XCTAssertEqual(c, .union([a, b]))
    }

    func testUnionOfOne() {
        let mesh = Mesh.cube()
        XCTAssertEqual(mesh, .union([mesh]))
    }

    func testUnionOfNone() {
        XCTAssertEqual(Mesh.empty, .union([]))
    }

    // MARK: Intersection

    func testIntersectionOfCoincidingBoxes() {
        let a = Mesh.cube()
        let b = Mesh.cube()
        let c = a.intersection(b)
        XCTAssertEqual(c.bounds, a.bounds)
        XCTAssertEqual(c, .intersection([a, b]))
    }

    func testIntersectionOfAdjacentBoxes() {
        let a = Mesh.cube()
        let b = Mesh.cube().translated(by: .unitX)
        let c = a.intersection(b)
        // TODO: ideally this should probably be empty, but it's not clear
        // how to achieve that while also getting desired planar behavior
        XCTAssertEqual(c.bounds, Bounds(
            min: [0.5, -0.5, -0.5],
            max: [0.5, 0.5, 0.5]
        ))
        XCTAssertEqual(c, .intersection([a, b]))
    }

    func testIntersectionOfOverlappingBoxes() {
        let a = Mesh.cube()
        let b = Mesh.cube().translated(by: [0.5, 0, 0])
        let c = a.intersection(b)
        XCTAssertEqual(c.bounds, Bounds(
            min: [0, -0.5, -0.5],
            max: [0.5, 0.5, 0.5]
        ))
        XCTAssertEqual(c, .intersection([a, b]))
    }

    func testIntersectionOfNonOverlappingBoxes() {
        let a = Mesh.cube()
        let b = Mesh.cube().translated(by: [2, 0, 0])
        let c = a.intersection(b)
        XCTAssertEqual(c, .empty)
        XCTAssertEqual(c, .intersection([a, b]))
    }

    func testIntersectionWithEmptyMesh() {
        let a = Mesh.empty
        let b = Mesh.cube()
        XCTAssert(a.intersection(b).bounds.isEmpty)
        XCTAssert(b.intersection(a).bounds.isEmpty)
    }

    func testIntersectIsDeterministic() {
        let a = Mesh.cube(size: 0.8)
        let b = Mesh.sphere(slices: 16)
        let c = a.intersection(b)
        XCTAssertEqual(c.polygons.count, 86)
        XCTAssertEqual(c, .intersection([a, b]))
    }

    func testIntersectonOfOne() {
        let mesh = Mesh.cube()
        XCTAssertEqual(mesh, .intersection([mesh]))
    }

    func testIntersectionOfNone() {
        XCTAssertEqual(Mesh.empty, .intersection([]))
    }

    func testIntersectionCanBeCancelled() {
        let a = Mesh.cube()
        let b = Mesh.cube().rotated(by: .roll(.degrees(30)))
        XCTAssertEqual(a.intersection(b, isCancelled: { true }), .empty)
    }

    func testIntersectionOfRotatedBoxes() throws {
        // Rotations from the OpenSCAD intersecting-boxes fixture.
        let matrices: [[Double]] = [
            [1, 0, 0, 0, 1, 0, 0, 0, 1],
            [
                0.46984631039,
                -0.81379768134,
                -0.34202014332,
                0.88256411925,
                0.44096961053,
                0.16317591116,
                0.01802831123,
                -0.37852230637,
                0.92541657839,
            ],
            [
                0.41721770627,
                0.64245892818,
                -0.64278760968,
                0.66835566162,
                -0.69617191219,
                -0.26200263022,
                -0.61581660836,
                -0.32029860173,
                -0.71984631039,
            ],
            [
                0.0190076282,
                0.02926918072,
                -0.99939082701,
                -0.60192849838,
                0.79846077351,
                0.01193633086,
                0.7983237394,
                0.60133493846,
                0.03279479952,
            ],
        ]
        let meshes = try matrices.map { matrix in
            let rotation = try JSONDecoder().decode(Rotation.self, from: JSONEncoder().encode(matrix))
            return Mesh.cube(size: Vector(100, 20, 20)).rotated(by: rotation)
        }
        var mesh = meshes[0]
        for other in meshes.dropFirst() {
            mesh = mesh.intersection(other)
            XCTAssertTrue(mesh.isKnownConvex)
            XCTAssertTrue(mesh.isActuallyConvex)
            XCTAssertTrue(mesh.isWatertight)
            XCTAssertEqual(mesh.polygons.groupedSubmeshIndices.count, 1)
            XCTAssertGreaterThan(mesh.signedVolume, 0)
        }
        XCTAssertEqual(mesh, .intersection(meshes))
    }

    // MARK: Convex Hull

    func testConvexHullOfCubes() {
        let mesh1 = Mesh.cube().translated(by: [-1, 0.5, 0.7])
        let mesh2 = Mesh.cube().translated(by: [1, 0])
        let mesh = Mesh.convexHull(of: [mesh1, mesh2])
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh.bounds, mesh1.bounds.union(mesh2.bounds))
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testConvexHullOfCubesPreservesMaterials() {
        let red = AnyHashable("red")
        let blue = AnyHashable("blue")
        let mesh1 = Mesh.cube(material: red).translated(by: [-1, 0.5, 0.7])
        let mesh2 = Mesh.cube(material: blue).translated(by: [1, 0])
        let mesh = Mesh.convexHull(of: [mesh1, mesh2])

        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssertEqual(Set(mesh.polygons.compactMap(\.material)), [red, blue])
    }

    func testConvexHullOfSpheresPreservesTextureSeam() {
        let sphere = Mesh.sphere(slices: 32)
        let hull = Mesh.convexHull(of: [sphere, sphere.translated(by: [0, -0.3, 0])])
        for polygon in hull.polygons {
            let bounds = Bounds(polygon.vertices.map(\.texcoord))
            XCTAssertLessThanOrEqual(bounds.size.x, 1.0 / 32 + epsilon)
        }
        XCTAssert(hull.isWatertight)
    }

    func testConvexHullOfSpheres() {
        let mesh1 = Mesh.sphere().translated(by: [-1, 0.2, -0.1])
        let mesh2 = Mesh.sphere().translated(by: [1, 0])
        let mesh = Mesh.convexHull(of: [mesh1, mesh2])
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh.bounds, mesh1.bounds.union(mesh2.bounds))
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testConvexHullOfDetail50YAxisAlignedSpheresDetessellates() {
        let radius = 0.0042 / 2
        let innerRadius = 0.296 + 0.019 * 0.18 - (0.022 - 0.0042)
        let outerRadius = 0.296 + 0.019 * 0.18
        let mesh1 = Mesh.sphere(radius: radius, slices: 50).translated(by: [0, -innerRadius, 0])
        let mesh2 = Mesh.sphere(radius: radius, slices: 50).translated(by: [0, -outerRadius, 0])
        let mesh = Mesh.convexHull(of: [mesh1, mesh2]).detessellate()
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh.bounds, mesh1.bounds.union(mesh2.bounds))
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testConvexHullOfProblematicDetailDiagonalSpheresDetessellates() {
        for detail in [52, 54, 63] {
            let mesh1 = Mesh.sphere(slices: detail)
                .scaled(by: 0.0018)
                .translated(by: [0.021920310216782973, 0.02192031021678297, 0.029])
            let mesh2 = Mesh.sphere(slices: detail)
                .scaled(by: 0.0018)
                .translated(by: [-0.10966680337261942, 0.2648919860483299, 0])
            let mesh = Mesh.convexHull(of: [mesh1, mesh2])
            XCTAssert(mesh.isKnownConvex)
            XCTAssert(mesh.isWatertight)
            XCTAssert(mesh.polygons.areWatertight)
            XCTAssertLessThan(mesh.polygons.count, 5_000)
            XCTAssertEqual(mesh.bounds, mesh1.bounds.union(mesh2.bounds))
            XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
        }
    }

    func testConvexHullReconstructsSmoothNormalsFromFlatSphere() {
        let sphere = Mesh.sphere(slices: 16).flatteningNormals()
        let mesh = Mesh.convexHull(of: sphere.polygons)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)

        for polygon in mesh.polygons {
            for vertex in polygon.vertices {
                let radialNormal = vertex.position.normalized()
                XCTAssertGreaterThan(vertex.normal.dot(radialNormal), 0.98)
            }
        }
    }

    func testConvexHullOfOffsetCylindersDetessellatesWatertight() {
        func cylinder(size: Vector, position: Vector) -> Mesh {
            Mesh.cylinder(slices: 16)
                .scaled(by: size)
                .rotated(by: Rotation(roll: .radians(.pi / 2)))
                .translated(by: position)
        }

        let meshes = [
            cylinder(size: [0.3, 1, 0.3], position: [0, 0.15, 0.5]),
            cylinder(size: [0.3, 1, 0.3], position: [0, 0.15, -0.5]),
            cylinder(size: [0.2, 1.1, 0.2], position: [0, 0.15, 0.5]),
            cylinder(size: [0.2, 1.1, 0.2], position: [0, 0.15, -0.5]),
        ]
        let hull = Mesh.convexHull(of: meshes)
        let detessellated = hull.detessellate()

        XCTAssert(hull.isKnownConvex)
        XCTAssert(hull.isActuallyConvex)
        XCTAssert(hull.polygons.areWatertight)
        XCTAssert(detessellated.polygons.areWatertight)
        XCTAssert(detessellated.isWatertight)
    }

    func testMinkowskiSumOfConeAndSphereIsWatertight() {
        let cone = Mesh.cone(slices: 16)
        let sphere = Mesh.sphere(slices: 16)
        let mesh = cone.minkowskiSum(with: sphere)

        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssert(mesh.detessellate().polygons.areWatertight)
        XCTAssert(mesh.detessellate().isWatertight)
    }

    func testMinkowskiSumOfDetail51CylinderAndSphere() {
        let cylinder = Mesh.cylinder(radius: 0.165, height: 1.08, slices: 51)
        let sphere = Mesh.sphere(radius: 0.06, slices: 51)
        let mesh = cylinder.minkowskiSum(with: sphere)

        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh.bounds, cylinder.bounds.minkowskiSum(with: sphere.bounds))
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testMinkowskiSumRepairBeforeDetessellateIsWatertight() {
        let cube = Mesh.cube()
        let cylinder = Mesh.cylinder(radius: 0.225, height: 1.2, slices: 16)
            .rotated(by: Rotation(roll: .halfPi))
            .translated(by: [0.45, 0, 0])
        let source = Mesh.union([cube, cylinder]).makeWatertight()
        let mesh = source.inset(by: 0.06)
            .minkowskiSum(with: Mesh.sphere(radius: 0.06, slices: 16))
            .makeWatertight()
            .detessellate()

        XCTAssertTrue(source.isWatertight)
        XCTAssertTrue(mesh.isWatertight, "hole edges: \(mesh.polygons.holeEdges.count)")
        XCTAssertTrue(mesh.polygons.areWatertight)
    }

    func testUnionOfMinkowskiComponentsDoesNotUseIntermediateResultAsBSP() {
        let cube = Mesh.cube()
        let cylinder = Mesh.cylinder(radius: 0.225, height: 1.2, slices: 8)
            .rotated(by: Rotation(roll: .halfPi))
            .translated(by: [0.45, 0, 0])
        let source = Mesh.union([cube, cylinder]).makeWatertight().inset(by: 0.06)
        let sphere = Mesh.sphere(radius: 0.06, slices: 8)
        let components = [source.translated(by: sphere.bounds.center)] + source.polygons.map {
            sphere.minkowskiSum(with: $0)
        }

        let expected = Mesh.union(components)
        let progressive = components.dropFirst().reduce(components[0]) {
            $0.union($1)
        }
        let result = source.minkowskiSum(with: sphere)

        XCTAssertNotEqual(expected, progressive)
        XCTAssertEqual(result, expected)
    }

    func testMinkowskiHullDoesNotRetainInternalSeedFaces() {
        let polygon = Polygon(unchecked: [
            Vector(-0.44, -0.44, -0.44),
            Vector(0.44, -0.44, -0.44),
            Vector(0.44, -0.44, -0.061911096256999996),
            Vector(0.44, -0.44, 0.44),
            Vector(-0.44, -0.44, 0.44),
        ])
        let sphere = Mesh.sphere(radius: 0.06, slices: 51)
        let spherePoints = Set(sphere.polygons.flatMap { $0.vertices.map(\.position) })
        let points = polygon.vertices.flatMap { vertex in
            spherePoints.map { $0 + vertex.position }
        }
        let hull = sphere.minkowskiSum(with: polygon)

        XCTAssertTrue(hull.polygons.areWatertight)
        XCTAssertTrue(hull.isActuallyConvex)
        XCTAssertTrue(hull.polygons.allSatisfy { hullPolygon in
            points.allSatisfy {
                $0.signedDistance(from: hullPolygon.plane) <= planeEpsilon
            }
        })
    }

    func testConvexHullOfCubeIsItself() {
        let cube = Mesh.cube()
        let mesh = Mesh.convexHull(of: [cube])
        XCTAssertEqual(cube, mesh)
        let mesh2 = Mesh.convexHull(of: cube.polygons)
        XCTAssertEqual(
            Set(cube.polygons.flatMap(\.vertices)),
            Set(mesh2.polygons.flatMap(\.vertices))
        )
        XCTAssertEqual(cube.polygons.count, mesh2.detessellate().polygons.count)
    }

    func testConvexHullOfNothing() {
        let mesh = Mesh.convexHull(of: [] as [Mesh])
        XCTAssertEqual(mesh, .empty)
    }

    func testConvexHullOfSingleTriangle() {
        let triangle = Polygon(unchecked: [
            [0, 0],
            [1, 0],
            [1, 1],
        ])
        let mesh = Mesh.convexHull(of: [triangle])
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh.bounds, triangle.bounds)
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testConvexHullOfConcavePolygon() {
        let shape = Polygon(unchecked: [
            [0, 0],
            [1, 0],
            [1, 1],
            [0.5, 1],
            [0.5, 0.5],
        ])
        let mesh = Mesh.convexHull(of: [shape])
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh.bounds, shape.bounds)
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testConvexHullOfConcavePolygonMesh() {
        let shape = Mesh([Polygon(unchecked: [
            [0, 0],
            [1, 0],
            [1, 1],
            [0.5, 1],
            [0.5, 0.5],
        ])])
        let mesh = Mesh.convexHull(of: [shape])
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh.bounds, shape.bounds)
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testConvexHullOfCoplanarTriangles() {
        let triangle1 = Polygon(unchecked: [
            [0, 0],
            [1, 0],
            [1, 1],
        ])
        let triangle2 = Polygon(unchecked: [
            [2, 0],
            [3, 0],
            [3, 1],
        ])
        let mesh = Mesh.convexHull(of: [triangle1, triangle2])
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh.signedVolume, 0)
        XCTAssertEqual(mesh.bounds, triangle1.bounds.union(triangle2.bounds))
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testConvexHullOfOverlappingSquares() throws {
        let square1 = try XCTUnwrap(Polygon(.square()))
        for _ in 0 ..< 10 {
            let square2 = try XCTUnwrap(Polygon(.square())?.translated(by: [0.5, 0.5]).rotated(by: .random(in: .xy)))
            let mesh = Mesh.convexHull(of: [square1, square2])
            XCTAssert(mesh.isKnownConvex)
            XCTAssert(mesh.isActuallyConvex)
            XCTAssert(mesh.isWatertight)
            XCTAssert(mesh.polygons.areWatertight)
            XCTAssertEqual(mesh.signedVolume, 0)
            XCTAssertEqual(mesh.bounds, square1.bounds.union(square2.bounds))
            XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
        }
    }

    func testPlanarHullConvexityEdgeCase() throws {
        let square1 = try XCTUnwrap(Polygon(.square()))
        let r = Rotation(unchecked: .unitZ, angle: .radians(1.9113781280442135))
        let square2 = try XCTUnwrap(Polygon(.square())?.translated(by: [0.5, 0.5]).rotated(by: r))
        let mesh = Mesh.convexHull(of: [square1, square2])
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh.signedVolume, 0)
        XCTAssertEqual(mesh.bounds, square1.bounds.union(square2.bounds))
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testConvexHullOfEightSpheres() {
        let corners = Set(Mesh.cube().polygons.flatMap(\.vertices).map(\.position)).sorted()
        XCTAssertEqual(corners.count, 8)
        let spheres = corners.map { Mesh.sphere().translated(by: $0) }
        let mesh = Mesh.convexHull(of: spheres)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh.bounds, Bounds(spheres))
    }

    func testConvexHullVertexColorBlending() {
        let mesh1 = Mesh.cube().mapVertexColors { _ in .red }
        let mesh2 = Mesh.cube().translated(by: [1, 0]).mapVertexColors { _ in .blue }
        let mesh = Mesh.convexHull(of: [mesh1, mesh2])
        let vertices = mesh.polygons.flatMap(\.vertices)
        XCTAssert(vertices.allSatisfy { $0.color == .red || $0.color == .blue })
        XCTAssert(vertices.contains(where: { $0.color == .blue }))
        XCTAssert(vertices.contains(where: { $0.color == .red }))
    }

    func testConvexHullPathPointColorBlending() {
        let path1 = Path.square(color: .red)
        let path2 = Path.circle(color: .blue).translated(by: [1, 0])
        let mesh = Mesh.convexHull(of: [path1, path2])
        let vertices = mesh.polygons.flatMap(\.vertices)
        XCTAssert(vertices.allSatisfy { $0.color == .red || $0.color == .blue })
        XCTAssert(vertices.contains(where: { $0.color == .blue }))
        XCTAssert(vertices.contains(where: { $0.color == .red }))
    }

    func testConvexHullPathPointColorBlending2() {
        let path = Path([
            .curve(0, 1, 0.75),
            .curve(-1, 0),
            .curve(0, -1, 0.25),
            .curve(1, 0),
            .curve(1, 1),
            .curve(0, 1, 0.75),
        ], color: .green)
        let mesh = Mesh.convexHull(of: [path])
        let vertices = mesh.polygons.flatMap(\.vertices)
        XCTAssert(vertices.allSatisfy { $0.color == .green })
    }

    func testConvexHullOfVertices() {
        let detail = 16
        let a = Mesh.sphere(slices: detail)
        let b = a.translated(by: [1, 0, 0])
        let vertices = (a.polygons + b.polygons).flatMap(\.vertices)
        let mesh = Mesh.convexHull(of: vertices)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
    }

    func testConvexHullOfLineSegments() {
        let detail = 16
        let a = Mesh.sphere(slices: detail)
        let b = a.translated(by: [1, 0, 0])
        let edges = (a.polygons + b.polygons).flatMap(\.orderedEdges)
        let mesh = Mesh.convexHull(of: edges)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
    }

    func testConvexHullOfCurvedProfilesHasFlatCaps() {
        let a = Path.circle(segments: 32).translated(by: [0, 0, -1])
        let b = Path.circle(segments: 32).scaled(by: [1, 2, 1]).translated(by: [0, 0, 1])
        // ShapeScript builds planar hulls for its path children first.
        let profiles = [a, b].map { Mesh.convexHull(of: [$0]) }
        for mesh in [Mesh.convexHull(of: [a, b]), Mesh.convexHull(of: profiles)] {
            let caps = mesh.polygons.filter { abs($0.plane.normal.z) > 1 - epsilon }
            XCTAssertFalse(caps.isEmpty)
            for cap in caps {
                for vertex in cap.vertices {
                    XCTAssertEqual(vertex.normal, cap.plane.normal)
                }
            }
            let sides = mesh.polygons.filter { abs($0.plane.normal.z) < 1 - epsilon }
            XCTAssertTrue(sides.contains { polygon in
                polygon.vertices.contains { !$0.normal.isApproximatelyEqual(to: polygon.plane.normal) }
            })
        }
    }

    func testConvexHullOfPaths() {
        let detail = 16
        let a = Mesh.sphere(slices: detail)
        let b = a.translated(by: [1, 0, 0])
        let paths = Path((a.polygons + b.polygons).flatMap(\.orderedEdges)).subpaths
        let mesh = Mesh.convexHull(of: paths)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
    }

    func testConvexHullOfCircleAndPointSmoothsSides() {
        let profile = Path.circle(segments: 16, color: .red)
        let apex = Path([.point(.unitZ, color: .blue)])
        let mesh = Mesh.convexHull(of: [profile, apex])
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertEqual(mesh.bounds.size, [1, 1, 1])
        let caps = mesh.polygons.filter { $0.plane.normal == -.unitZ }
        XCTAssertFalse(caps.isEmpty)
        XCTAssertTrue(caps.flatMap(\.vertices).allSatisfy { $0.normal == -.unitZ })
        let sides = mesh.polygons.filter { $0.plane.normal.z > 0 }
        XCTAssertEqual(sides.count, 16)
        for vertex in sides.flatMap(\.vertices) {
            if vertex.position == .unitZ {
                XCTAssertEqual(vertex.color, .blue)
            } else {
                XCTAssertEqual(vertex.color, .red)
                let radial = vertex.position.normalized()
                let normal = Vector(radial.x, radial.y, 0.5).normalized()
                XCTAssertTrue(vertex.normal.isApproximatelyEqual(to: normal))
            }
        }
    }

    func testConvexHullOfCircleAndTwoPointsSmoothsRimAndKeepsRidgeSharp() {
        let profile = Path.circle(segments: 16)
        let ridge = [Vector(-0.5, 0, 1), Vector(0.5, 0, 1)]
        let mesh = Mesh.convexHull(of: [profile] + ridge.map { Path([.point($0)]) })
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertEqual(mesh.bounds.size, [1, 1, 1])
        let caps = mesh.polygons.filter { $0.plane.normal == -.unitZ }
        XCTAssertFalse(caps.isEmpty)
        XCTAssertTrue(caps.flatMap(\.vertices).allSatisfy { $0.normal == -.unitZ })

        let sides = mesh.polygons.filter { face in face.vertices.contains { $0.position.z > 0 } }
        let rim = Dictionary(grouping: sides.flatMap(\.vertices).filter { $0.position.z == 0 }, by: \.position)
        XCTAssertEqual(rim.count, 16)
        for (position, vertices) in rim {
            let normal = vertices[0].normal
            if abs(position.x) < 0.5 - epsilon {
                XCTAssertGreaterThan(normal.z, 0)
            } else {
                XCTAssertEqual(normal.z, 0, accuracy: epsilon)
            }
            XCTAssertTrue(vertices.allSatisfy { $0.normal.isApproximatelyEqual(to: normal) })
        }
        let ridgeFaces = sides.filter { face in
            ridge.allSatisfy { point in face.vertices.contains { $0.position == point } }
        }
        XCTAssertEqual(ridgeFaces.count, 2)
        for face in ridgeFaces {
            for vertex in face.vertices where ridge.contains(vertex.position) {
                XCTAssertTrue(vertex.normal.isApproximatelyEqual(to: face.plane.normal))
            }
        }
    }

    func testConvexHullOfCircleWithPointsOnBothSidesKeepsSharpRim() {
        let paths: [(path: Path, material: Mesh.Material?)] = [
            (.circle(segments: 16), "profile"),
            (Path([.point(.unitZ)]), "upper"),
            (Path([.point(-Vector.unitZ)]), "lower"),
        ]
        let mesh = Mesh.convexHull(of: paths)
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertEqual(mesh.bounds.size, [1, 1, 2])
        XCTAssertEqual(mesh.polygons.count, 32)

        for (height, material) in [(1.0, "upper"), (-1.0, "lower")] {
            let faces = mesh.polygons.filter { face in face.vertices.contains { $0.position.z == height } }
            XCTAssertEqual(faces.count, 16)
            XCTAssertTrue(faces.allSatisfy { $0.material == AnyHashable(material) })
            for vertex in faces.flatMap(\.vertices) where vertex.position.z == 0 {
                let radial = vertex.position.normalized()
                let normal = Vector(radial.x, radial.y, height * 0.5).normalized()
                XCTAssertTrue(vertex.normal.isApproximatelyEqual(to: normal))
            }
        }
    }

    func testConvexHullOfSquareAndPointKeepsSharpCorners() {
        let mesh = Mesh.convexHull(of: [Path([.point(.unitZ)]), .square()])
        XCTAssertTrue(mesh.isWatertight)
        XCTAssertTrue(mesh.polygons.allSatisfy { face in
            face.vertices.allSatisfy { $0.normal.isApproximatelyEqual(to: face.plane.normal) }
        })
    }

    func testConvexHullOfProfileAndPointUsesOperandMaterials() {
        let paths: [(path: Path, material: Mesh.Material?)] = [
            (Path([.point(.unitZ)]), "side"),
            (.circle(segments: 8), "cap"),
        ]
        let mesh = Mesh.convexHull(of: paths)
        XCTAssertTrue(mesh.isWatertight)
        let caps = mesh.polygons.filter { $0.plane.normal == -.unitZ }
        XCTAssertFalse(caps.isEmpty)
        XCTAssertTrue(caps.allSatisfy { $0.material == AnyHashable("cap") })
        XCTAssertTrue(caps.flatMap(\.vertices).allSatisfy { $0.normal == -.unitZ })
        let sides = mesh.polygons.filter { $0.plane.normal.z > 0 }
        XCTAssertEqual(sides.count, 8)
        XCTAssertTrue(sides.allSatisfy { $0.material == AnyHashable("side") })
        XCTAssertTrue(sides.contains { face in
            face.vertices.contains { !$0.normal.isApproximatelyEqual(to: face.plane.normal) }
        })
    }

    func testConvexHullOfPointsCanBeCancelled() {
        let points = (0 ..< 1_000).map { i in
            Vector(
                Double(i % 10) / 10,
                Double(i % 100) / 100,
                Double(i) / 1_000
            )
        }
        nonisolated(unsafe) var checks = 0
        let mesh = Mesh.convexHull(of: points) {
            checks += 1
            return checks > 1
        }
        XCTAssertEqual(checks, 2)
        XCTAssertEqual(mesh, .empty)
    }

    // MARK: Minkowski Sum

    func testMinkowskiSumOfCubes() {
        let mesh1 = Mesh.cube()
        let mesh2 = Mesh.cube()
        let mesh = mesh1.minkowskiSum(with: mesh2)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh, .minkowskiSum(of: [mesh1, mesh2]))
        XCTAssertEqual(mesh.bounds, mesh1.bounds.minkowskiSum(with: mesh2.bounds))
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testMinkowskiSumOfSphereAndCube() {
        let mesh1 = Mesh.sphere()
        let mesh2 = Mesh.cube()
        let mesh = mesh1.minkowskiSum(with: mesh2)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh, .minkowskiSum(of: [mesh1, mesh2]))
        XCTAssertEqual(mesh.bounds, mesh1.bounds.minkowskiSum(with: mesh2.bounds))
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testMinkowskiSumOfCubeAndSphere() {
        let mesh1 = Mesh.cube()
        let mesh2 = Mesh.sphere()
        let mesh = mesh1.minkowskiSum(with: mesh2)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh, .minkowskiSum(of: [mesh1, mesh2]))
        XCTAssertEqual(mesh.bounds, mesh1.bounds.minkowskiSum(with: mesh2.bounds))
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testMinkowskiSumOrdersConvexMeshesByPolygonCount() {
        let cube = Mesh.cube()
        let sphere = Mesh.sphere()
        XCTAssertEqual(cube.minkowskiSum(with: sphere), sphere.minkowskiSum(with: cube))
        XCTAssertEqual(Mesh.minkowskiSum(of: [cube, sphere]), Mesh.minkowskiSum(of: [sphere, cube]))
    }

    func testMinkowskiSumOfConvexMeshesPollsForCancellation() {
        nonisolated(unsafe) var cancellationChecks = 0
        let mesh = Mesh.cube().minkowskiSum(with: .sphere(slices: 128)) {
            cancellationChecks += 1
            return true
        }
        XCTAssertTrue(mesh.isEmpty)
        XCTAssertGreaterThanOrEqual(cancellationChecks, 8)
    }

    func testMinkowskiSumWithPolygonCanBeCancelled() throws {
        let polygon = try XCTUnwrap(Path.square().facePolygons().first)
        nonisolated(unsafe) var cancellationChecks = 0
        let mesh = Mesh.cube().minkowskiSum(with: polygon) {
            cancellationChecks += 1
            return true
        }

        XCTAssertEqual(mesh, .empty)
        XCTAssertEqual(cancellationChecks, 1)
    }

    func testMinkowskiSumOfTranslatedShapes() {
        let mesh1 = Mesh.cube().translated(by: .random())
        let mesh2 = Mesh.sphere().translated(by: .random())
        let mesh = mesh1.minkowskiSum(with: mesh2)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh, .minkowskiSum(of: [mesh1, mesh2]))
        XCTAssertEqual(mesh.bounds, mesh1.bounds.minkowskiSum(with: mesh2.bounds))
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testMinkowskiSumOfTransformedShaped() {
        let mesh1 = Mesh.cube().transformed(by: .random())
        let mesh2 = Mesh.sphere().transformed(by: .random())
        let mesh = mesh1.minkowskiSum(with: mesh2)
        XCTAssert(mesh.isKnownConvex)
        XCTAssert(mesh.isActuallyConvex)
        XCTAssert(mesh.isWatertight)
        XCTAssert(mesh.polygons.areWatertight)
        XCTAssertEqual(mesh, .minkowskiSum(of: [mesh1, mesh2]))
        XCTAssertEqual(mesh.bounds, mesh1.bounds.minkowskiSum(with: mesh2.bounds))
        XCTAssertEqual(mesh.bounds, Bounds(mesh.polygons))
    }

    func testMinkowskiSumWithEmptyMeshes() {
        let mesh = Mesh.cube().translated(by: .random())
        XCTAssertEqual(Mesh.empty.minkowskiSum(with: mesh), mesh)
        XCTAssertEqual(mesh.minkowskiSum(with: Mesh.empty), mesh)
    }

    func testMinkowskiSumOfConvexAndConcaveMeshes() {
        #if canImport(CoreText)
        let a = Mesh.cube(size: 0.1)
        let b = Mesh.text("G")
        let ab = a.minkowskiSum(with: b)
        let ba = b.minkowskiSum(with: a)
        XCTAssertFalse(ab.isConvex { false })
        XCTAssertFalse(ba.isConvex { false })
        XCTAssertEqual(ab, ba)
        #endif
    }

    func testMinkowskiSumOfTranslatedNonConvexShape() {
        #if canImport(CoreText)
        let a = Mesh.cube(size: 0.1).translated(by: .random())
        let b = Mesh.text("G").translated(by: .random())
        let ab = a.minkowskiSum(with: b)
        let ba = b.minkowskiSum(with: a)
        XCTAssertEqual(ab.bounds, a.bounds.minkowskiSum(with: b.bounds))
        XCTAssertEqual(ba.bounds, a.bounds.minkowskiSum(with: b.bounds))
        #endif
    }

    func testMinkowskiSumWithPolygon() throws {
        let square = try XCTUnwrap(Polygon(.square(color: .red)))
        let mesh = Mesh.cube().minkowskiSum(with: square)
        XCTAssertEqual(mesh.bounds, Bounds(min: [-1, -1, -0.5], max: [1, 1, 0.5]))
        let vertices = mesh.polygons.flatMap(\.vertices)
        XCTAssert(vertices.allSatisfy { $0.color == .red })
    }

    func testMinkowskiSumWithPath() {
        let mesh = Mesh.cube().minkowskiSum(with: .square())
        XCTAssertEqual(mesh.bounds, Bounds(min: [-1, -1, -0.5], max: [1, 1, 0.5]))
    }

    func testMinkowskiSumWithLinePath() {
        let mesh = Mesh.cube().minkowskiSum(with: .line([0, 0], [1, 0]))
        XCTAssertEqual(mesh.bounds, Bounds(min: [-0.5, -0.5, -0.5], max: [1.5, 0.5, 0.5]))
    }

    func testMinkowskiSumWithPointPath() {
        let mesh = Mesh.cube().minkowskiSum(with: Path([.point(1, 0, color: .red)]))
        XCTAssertEqual(mesh.bounds, Bounds(min: [0.5, -0.5, -0.5], max: [1.5, 0.5, 0.5]))
        let vertices = mesh.polygons.flatMap(\.vertices)
        XCTAssert(vertices.allSatisfy { $0.color == .red })
    }

    func testMinkowskiSumWithEmptyPath() {
        let mesh = Mesh.cube().minkowskiSum(with: Path.empty)
        XCTAssertEqual(mesh, .empty)
    }

    func testMinkowskiSumWithLineSegment() {
        let mesh = Mesh.cube().minkowskiSum(with: LineSegment(unchecked: [0, 0], [1, 0]))
        XCTAssertEqual(mesh.bounds, Bounds(min: [-0.5, -0.5, -0.5], max: [1.5, 0.5, 0.5]))
    }

    func testMinkowskiSumConvexMeshColorBlending() {
        let mesh1 = Mesh.cube().mapVertexColors { _ in .red }
        let mesh2 = Mesh.cube().mapVertexColors { _ in .blue }
        let mesh = mesh1.minkowskiSum(with: mesh2)
        let vertices = mesh.polygons.flatMap(\.vertices)
        let blended = Color.red * .blue
        XCTAssert(vertices.allSatisfy { $0.color == blended })
    }

    func testMinkowskiSumConcaveMeshColorBlending() {
        #if canImport(CoreText)
        let mesh1 = Mesh.cube(size: 0.1).mapVertexColors { _ in .red }
        let mesh2 = Mesh.text("G").mapVertexColors { _ in .blue }
        let mesh = mesh1.minkowskiSum(with: mesh2)
        let vertices = mesh.polygons.flatMap(\.vertices)
        let blended = Color.red * .blue
        XCTAssert(vertices.allSatisfy { $0.color == blended })
        #endif
    }

    func testMinkowskiSumPolygonColorBlending() throws {
        let square = try XCTUnwrap(Polygon(.square(color: .red)))
        let mesh = Mesh.cube().mapVertexColors { _ in .blue }.minkowskiSum(with: square)
        XCTAssertEqual(mesh.bounds, Bounds(min: [-1, -1, -0.5], max: [1, 1, 0.5]))
        let vertices = mesh.polygons.flatMap(\.vertices)
        let blended = Color.red * .blue
        XCTAssert(vertices.allSatisfy { $0.color == blended })
    }

    func testMinkowskiSumPathColorBlending() {
        let path = Path.square(color: .red)
        let mesh = Mesh.cube().mapVertexColors { _ in .blue }.minkowskiSum(with: path)
        XCTAssertEqual(mesh.bounds, Bounds(min: [-1, -1, -0.5], max: [1, 1, 0.5]))
        let vertices = mesh.polygons.flatMap(\.vertices)
        let blended = Color.red * .blue
        XCTAssert(vertices.allSatisfy { $0.color == blended })
    }

    // MARK: Planar subtraction

    func testSubtractCoincidingSquares() {
        let a = Mesh.fill(.square())
        let b = Mesh.fill(.square())
        let c = a.subtracting(b)
        XCTAssert(c.polygons.isEmpty)
        XCTAssertEqual(c, .difference([a, b]))
    }

    func testSubtractAdjacentSquares() {
        let a = Mesh.fill(.square())
        let b = Mesh.fill(.square()).translated(by: .unitX)
        let c = a.subtracting(b)
        XCTAssertEqual(c.bounds, a.bounds)
        XCTAssertEqual(c, .difference([a, b]))
    }

    func testSubtractOverlappingSquares() {
        let a = Mesh.fill(.square())
        let b = Mesh.fill(.square()).translated(by: [0.5, 0, 0])
        let c = a.subtracting(b)
        XCTAssertEqual(c.bounds, Bounds(
            min: [-0.5, -0.5, 0],
            max: [0, 0.5, 0]
        ))
        XCTAssertEqual(c, .difference([a, b]))
    }

    // MARK: Planar Symmetric Difference (XOR)

    func testXorCoincidingSquares() {
        let a = Mesh.fill(.square())
        let b = Mesh.fill(.square())
        let c = a.symmetricDifference(b)
        XCTAssert(c.polygons.isEmpty)
        XCTAssertEqual(c, .symmetricDifference([a, b]))
    }

    func testXorAdjacentSquares() {
        let a = Mesh.fill(.square())
        let b = Mesh.fill(.square()).translated(by: .unitX)
        let c = a.symmetricDifference(b)
        XCTAssertEqual(c.bounds, a.bounds.union(b.bounds))
        XCTAssertEqual(c, .symmetricDifference([a, b]))
    }

    func testXorOverlappingSquares() {
        let a = Mesh.fill(.square())
        let b = Mesh.fill(.square()).translated(by: [0.5, 0, 0])
        let c = a.symmetricDifference(b)
        XCTAssertEqual(c.bounds, Bounds(
            min: [-0.5, -0.5, 0],
            max: [1.0, 0.5, 0]
        ))
        XCTAssertEqual(c, .symmetricDifference([a, b]))
    }

    // MARK: Planar union

    func testUnionOfCoincidingSquares() {
        let a = Mesh.fill(.square())
        let b = Mesh.fill(.square())
        let c = a.union(b)
        XCTAssertEqual(c.bounds, a.bounds)
        XCTAssertEqual(c, .union([a, b]))
    }

    func testUnionOfAdjacentSquares() {
        let a = Mesh.fill(.square())
        let b = Mesh.fill(.square()).translated(by: .unitX)
        let c = a.union(b)
        XCTAssertEqual(c.bounds, a.bounds.union(b.bounds))
        XCTAssertEqual(c, .union([a, b]))
    }

    func testUnionOfOverlappingSquares() {
        let a = Mesh.fill(.square())
        let b = Mesh.fill(.square()).translated(by: [0.5, 0, 0])
        let c = a.union(b)
        XCTAssertEqual(c.bounds, Bounds(
            min: [-0.5, -0.5, 0],
            max: [1, 0.5, 0]
        ))
        XCTAssertEqual(c, .union([a, b]))
    }

    // MARK: Planar intersection

    func testIntersectionOfCoincidingSquares() {
        let a = Mesh.fill(.square())
        let b = Mesh.fill(.square())
        let c = a.intersection(b)
        XCTAssertEqual(c.bounds, a.bounds)
        XCTAssertEqual(c, .intersection([a, b]))
    }

    func testIntersectionOfAdjacentSquares() {
        let a = Mesh.fill(.square())
        let b = Mesh.fill(.square()).translated(by: .unitX)
        let c = a.intersection(b)
        XCTAssert(c.polygons.isEmpty)
        XCTAssertEqual(c, .intersection([a, b]))
    }

    func testIntersectionOfOverlappingSquares() {
        let a = Mesh.fill(.square())
        let b = Mesh.fill(.square()).translated(by: [0.5, 0, 0])
        let c = a.intersection(b)
        XCTAssertEqual(c.bounds, Bounds(
            min: [0, -0.5, 0],
            max: [0.5, 0.5, 0]
        ))
        XCTAssertEqual(c, .intersection([a, b]))
    }

    // MARK: Projection and plane intersection

    func testProjectionChoosesColorsOnTheNearerOutline() {
        let square = Mesh.fill(.square(), faces: .front)
        let mesh = Mesh.merge([
            square.mapVertexColors { _ in .red },
            square.mapVertexColors { _ in .blue }.translated(by: .unitZ),
        ])
        let projection = mesh.projected(onto: .xy)
        XCTAssertTrue(projection.isClosed)
        XCTAssertTrue(projection.points.allSatisfy { $0.color == .blue })
        XCTAssertFalse(projection.hasTexcoords)
    }

    func testProjectionRetainsColorChangesAlongAStraightEdge() {
        let a = Mesh.fill(.square(), faces: .front)
        let mesh = Mesh(a.merge(a.translated(by: .unitX)).polygons.flatMap { polygon in
            polygon.mapVertices {
                $0.withColor($0.position.x == 0.5 ? .red : .blue)
            }
        })
        let path = mesh.projected(onto: .xy)
        for y in [-0.5, 0.5] {
            XCTAssertEqual(path.points.first { $0.position == [0.5, y, 0] }?.color, .red)
        }
        XCTAssertEqual(path.facePolygons().surfaceArea, 2, accuracy: epsilon)
    }

    func testMeshSectionInterpolatesColorsAndKeepsHardCorners() {
        let cube = Mesh(Mesh.cube().polygons.flatMap { polygon in
            polygon.mapVertices { $0.withColor($0.position.z > 0 ? .red : .blue) }
        })
        let path = cube.intersection(with: .xy)
        XCTAssertTrue(path.isClosed)
        XCTAssertFalse(path.hasTexcoords)
        let color = Color.red.toLinear().lerp(Color.blue.toLinear(), 0.5).toSRGB()
        XCTAssertTrue(path.points.allSatisfy { $0.color == color })
        XCTAssertFalse(path.points.contains(where: \.isCurved))
    }

    func testProjectionAndSectionInferCurvatureFromSmoothNormals() {
        let sphere = Mesh.sphere(slices: 16)
        for path in [sphere.projected(onto: .xy), sphere.intersection(with: .xy)] {
            XCTAssertTrue(path.isClosed)
            XCTAssertGreaterThan(path.points.count, 4)
            XCTAssertTrue(path.points.allSatisfy(\.isCurved))
            XCTAssertFalse(path.hasColors)
        }
    }

    func testProjectionUnionsOverlappingFacesAndKeepsDisjointRegions() {
        let cube = Mesh.cube()
        let mesh = Mesh.merge([
            cube.translated(by: [0, 0, -2]),
            cube.translated(by: [0.5, 0, 2]),
            cube.translated(by: [3, 0, 2]),
        ])
        let path = mesh.projected(onto: .xy)
        XCTAssertTrue(path.isClosed)
        XCTAssertEqual(path.subpaths.count, 2)
        XCTAssertEqual(path.facePolygons().surfaceArea, 2.5, accuracy: epsilon)
        XCTAssertEqual(path.bounds, Bounds(min: [-0.5, -0.5, 0], max: [3.5, 0.5, 0]))
        XCTAssertTrue(mesh.intersection(with: .xy).isEmpty)
    }

    func testProjectionOntoObliquePlaneReturnsWorldCoordinates() {
        let plane = Plane(unchecked: Vector(1, 1, 1).normalized(), w: 2)
        let path = Mesh.cube().projected(onto: plane)
        XCTAssertTrue(path.isClosed)
        XCTAssertEqual(path.subpaths.count, 1)
        XCTAssertTrue(path.points.allSatisfy { plane.intersects($0.position) })
        XCTAssertTrue(path.faceNormal.isApproximatelyEqual(to: plane.normal))
        XCTAssertEqual(path.facePolygons().surfaceArea, 3.0.squareRoot(), accuracy: epsilon)
    }

    func testProjectionUnionsOverlappingEdgeOnFaces() {
        let square = Mesh.fill(.square(), faces: .front)
        let mesh = Mesh.merge([square, square.translated(by: [2, 0.5, 0])])
        let path = mesh.projected(onto: .yz)
        XCTAssertFalse(path.isClosed)
        XCTAssertEqual(Set(path.points.map(\.position)), Set([[0, -0.5, 0], [0, 1, 0]]))
        XCTAssertEqual(path.length, 1.5, accuracy: epsilon)
    }

    func testProjectionAndPlaneIntersectionPreserveHoles() {
        let ring = Path(subpaths: [.square(size: 4), .square(size: 2)], windingRule: .evenOdd)
        let mesh = Mesh.extrude(ring, depth: 2)
        let cap = Plane(unchecked: .unitZ, w: 1)
        for path in [mesh.projected(onto: .xy), mesh.intersection(with: .xy), mesh.intersection(with: cap)] {
            XCTAssertTrue(path.isClosed)
            XCTAssertEqual(path.subpaths.count, 2)
            XCTAssertEqual(path.facePolygons().surfaceArea, 12, accuracy: epsilon)
        }
    }

    func testPlaneIntersectionIncludesCoplanarFacesOnBothSides() {
        let above = Mesh.cube().translated(by: [-2, 0, 0.5]).triangulate()
        let below = Mesh.cube().translated(by: [2, 0, -0.5]).triangulate()
        let mesh = Mesh.merge([above, below])
        for plane in [Plane.xy, Plane.xy.inverted()] {
            let path = mesh.intersection(with: plane)
            XCTAssertTrue(path.isClosed)
            XCTAssertEqual(path.subpaths.count, 2)
            XCTAssertTrue(path.faceNormal.isApproximatelyEqual(to: plane.normal))
            XCTAssertEqual(path.facePolygons().surfaceArea, 2, accuracy: epsilon)
        }
    }

    func testPlaneIntersectionThroughVerticesReturnsFilledSection() {
        let plane = Plane(unchecked: Vector(1, 1, 0).normalized(), w: 0)
        let path = Mesh.cube().triangulate().intersection(with: plane)
        XCTAssertTrue(path.isClosed)
        XCTAssertEqual(path.subpaths.count, 1)
        XCTAssertTrue(path.points.allSatisfy { plane.intersects($0.position) })
        XCTAssertEqual(path.facePolygons().surfaceArea, 2.0.squareRoot(), accuracy: epsilon)
    }

    func testObliquePlaneIntersectionPreservesHoles() {
        let ring = Path(subpaths: [.square(size: 4), .square(size: 2)], windingRule: .evenOdd)
        let normal = Vector(-3, 4, 2).normalized()
        let rotation = Rotation(from: .unitZ, to: normal)
        let offset = Vector(4, -20, 6)
        let mesh = Mesh.extrude(ring, depth: 2).rotated(by: rotation).translated(by: offset)
        for height in [-1.0, 0, 1] {
            let plane = Plane(unchecked: normal, pointOnPlane: offset + normal * height)
            let path = mesh.intersection(with: plane)
            XCTAssertTrue(path.isClosed)
            XCTAssertEqual(path.subpaths.count, 2)
            XCTAssertTrue(path.points.allSatisfy { plane.intersects($0.position) })
            XCTAssertEqual(path.facePolygons().surfaceArea, 12, accuracy: epsilon)
        }
    }

    func testPlaneIntersectionPreservesPointAndEdgeContacts() {
        let mesh = Mesh.cube()
        let edge = Plane(unchecked: Vector(1, 1, 0).normalized(), pointOnPlane: [0.5, 0.5, 0])
        let corner = Plane(unchecked: Vector(1, 1, 1).normalized(), pointOnPlane: [0.5, 0.5, 0.5])
        let line = mesh.intersection(with: edge)
        XCTAssertFalse(line.isClosed)
        XCTAssertEqual(Set(line.points.map(\.position)), Set([[0.5, 0.5, -0.5], [0.5, 0.5, 0.5]]))
        let point = mesh.intersection(with: corner)
        XCTAssertEqual(point.points.map(\.position), [[0.5, 0.5, 0.5]])
        XCTAssertTrue(point.isClosed)
        XCTAssertTrue(point.facePolygons().isEmpty)
        let colored = mesh.mapVertexColors { _ in .red }
        for plane in [edge, corner] {
            let path = colored.intersection(with: plane)
            XCTAssertTrue(path.hasColors)
            XCTAssertTrue(path.points.allSatisfy { $0.color == .red })
            XCTAssertFalse(path.hasTexcoords)
        }
    }

    func testPlaneIntersectionPreservesAnIsolatedPointAlongsideAnEdge() {
        let cube = Mesh.cube()
        let edgeBody = cube.rotated(by: Rotation(from: Vector(1, 1, 0), to: .unitZ))
        let pointBody = cube.rotated(by: Rotation(from: Vector(1, 1, 1), to: .unitZ))
        let mesh = Mesh.merge([
            edgeBody.translated(by: [0, 0, -edgeBody.bounds.min.z]),
            pointBody.translated(by: [3, 0, -pointBody.bounds.min.z]),
        ])
        let path = mesh.intersection(with: .xy)
        XCTAssertEqual(path.subpaths.map(\.points.count).sorted(), [1, 2])
        XCTAssertEqual(path.length, 1, accuracy: epsilon)
    }

    func testProjectionAndPlaneIntersectionCanBeCancelled() {
        let mesh = Mesh.cube()
        XCTAssertTrue(mesh.projected(onto: .xy) { true }.isEmpty)
        XCTAssertTrue(mesh.intersection(with: .xy) { true }.isEmpty)
    }

    // MARK: Plane clipping

    func testSquareClippedToPlane() {
        let a = Mesh.fill(.square())
        let plane = Plane(unchecked: .unitX, pointOnPlane: .zero)
        let b = a.clipped(to: plane)
        XCTAssertEqual(b.bounds, .init([0, -0.5], [0.5, 0.5]))
    }

    func testPentagonClippedToPlane() {
        let a = Mesh.fill(.circle(segments: 5))
        let plane = Plane(unchecked: .unitX, pointOnPlane: .zero)
        let b = a.clipped(to: plane)
        XCTAssertEqual(b.bounds, .init(
            [0, -0.404508497187],
            [0.475528258148, 0.5]
        ))
    }

    func testDiamondClippedToPlane() {
        let a = Mesh.fill(.circle(segments: 4))
        let plane = Plane(unchecked: .unitX, pointOnPlane: .zero)
        let b = a.clipped(to: plane)
        XCTAssertEqual(b.bounds, .init([0, -0.5], [0.5, 0.5]))
    }

    func testClipMissingSphere() throws {
        let plane = try XCTUnwrap(Plane(normal: [1, 1, 1], pointOnPlane: [0.75, 0.75, 0.75]))
        XCTAssertTrue(Mesh.sphere(radius: 1, slices: 12).clipped(to: plane, fill: Color.red).isEmpty)
    }

    func testCapOnTriangulatedCube() {
        let clipped = Mesh.cube(size: 2).triangulate().clipped(to: .xy, fill: Color.red)
        XCTAssertTrue(Mesh(clipped.polygons).isWatertight)
        XCTAssertEqual(clipped.isWatertight, Mesh(clipped.polygons).isWatertight)
    }

    func testClipToPlaneWithFillPollsForCancellation() {
        nonisolated(unsafe) var cancellationChecks = 0
        _ = Mesh.cube().clipped(to: .yz, fill: Color.white) {
            cancellationChecks += 1
            return true
        }

        XCTAssertGreaterThan(cancellationChecks, 0)
    }

    func testSquareClippedToItsOwnPlane() {
        let a = Mesh.fill(.square())
        let plane = Plane(unchecked: .unitZ, pointOnPlane: .zero)
        let b = a.clipped(to: plane)
        XCTAssertEqual(b.polygons, [a.polygons[0]])
    }

    func testSquareClippedToItsOwnPlaneWithFill() {
        let a = Mesh.fill(.square())
        let plane = Plane(unchecked: .unitZ, pointOnPlane: .zero)
        let b = a.clipped(to: plane, fill: Color.white)
        XCTAssertEqual(b.polygons.first, a.polygons[0])
        guard b.polygons.count == 2 else {
            XCTFail()
            return
        }
        XCTAssertEqual(b.polygons[1].bounds, a.polygons[1].bounds)
    }

    func testSquareClippedToReversePlane() {
        let a = Mesh.fill(.square())
        let plane = Plane(unchecked: -.unitZ, pointOnPlane: .zero)
        let b = a.clipped(to: plane)
        XCTAssertEqual(b.polygons, [a.polygons[1]])
    }

    func testSquareClippedToReversePlaneWithFill() {
        let a = Mesh.fill(.square())
        let plane = Plane(unchecked: -.unitZ, pointOnPlane: .zero)
        let b = a.clipped(to: plane, fill: Color.white)
        XCTAssertEqual(b.polygons.first?.bounds, a.polygons[0].bounds)
        guard b.polygons.count == 2 else {
            XCTFail()
            return
        }
        XCTAssertEqual(b.polygons[1].bounds, a.polygons[1].bounds)
    }

    // MARK: Plane splitting

    func testSquareSplitAlongPlane() {
        let a = Mesh.fill(.square())
        let plane = Plane(unchecked: .unitX, pointOnPlane: .zero)
        let b = a.split(along: plane)
        XCTAssertEqual(b.0?.bounds, .init([0, -0.5], [0.5, 0.5]))
        XCTAssertEqual(b.1?.bounds, .init([-0.5, -0.5], [0, 0.5]))
        XCTAssertEqual(b.front, b.0)
        XCTAssertEqual(b.back, b.1)
    }

    func testSquareSplitAlongItsOwnPlane() {
        let a = Mesh.fill(.square())
        let plane = Plane(unchecked: .unitZ, pointOnPlane: .zero)
        let b = a.split(along: plane)
        XCTAssertEqual(b.front?.polygons, [a.polygons[0]])
        XCTAssertEqual(b.back?.polygons, [a.polygons[1]])
    }

    func testSquareSplitAlongReversePlane() {
        let a = Mesh.fill(.square())
        let plane = Plane(unchecked: -.unitZ, pointOnPlane: .zero)
        let b = a.split(along: plane)
        XCTAssertEqual(b.front?.polygons, [a.polygons[1]])
        XCTAssertEqual(b.back?.polygons, [a.polygons[0]])
    }

    // MARK: Submeshes

    func testIceCubeWithSolidAndHollowBubbles() {
        let cube = Mesh.cube(size: 4, material: "ice")
        let bubble = Mesh.sphere(radius: 1, slices: 12, material: "air")
        let cutter = Mesh.cube(center: [0, 0, -2], size: 4, material: "cut")
        for inverted in [false, true] {
            let sphere = inverted ? bubble.inverted() : bubble
            let ice = Mesh(submeshes: [sphere, cube])
            let halfVolume = (cube.signedVolume + sphere.signedVolume) / 2
            for half in [
                ice.clipped(to: .xy, fill: "cut"),
                ice.subtracting(cutter),
                ice.intersection(cutter),
                cutter.intersection(ice),
            ] {
                XCTAssertEqual(half.signedVolume, halfVolume, accuracy: 1e-7)
                XCTAssertEqual(half.submeshes.count, inverted ? 1 : 2)
                XCTAssertTrue(half.polygons.hasClosedManifoldEdges)
                XCTAssertTrue(half.materials.contains("air"))
                let cap = half.polygons.filter { $0.material as? String == "cut" && abs($0.plane.normal.z) == 1 }
                XCTAssertEqual(cap.surfaceArea, inverted ? 13 : 19, accuracy: 1e-7)
            }
        }
    }

    func testIceCubeAsCutter() {
        let cube = Mesh.cube(size: 4)
        let bubble = Mesh.sphere(radius: 1, slices: 12)
        let block = Mesh.cube(size: 6)
        for inverted in [false, true] {
            let ice = cube.merge(inverted ? bubble.inverted() : bubble)
            let volume = cube.signedVolume - (inverted ? bubble.signedVolume : 0)
            XCTAssertEqual(ice.intersects(.zero), !inverted)
            XCTAssertTrue(ice.intersects([0, 1.5, 0]))
            XCTAssertEqual(block.subtracting(ice).signedVolume, block.signedVolume - volume, accuracy: 1e-7)
            XCTAssertEqual(ice.symmetricDifference(block).signedVolume, block.signedVolume - volume, accuracy: 1e-7)
            let inside = Mesh.cube(size: 0.25)
            XCTAssertEqual(
                ice.union(inside).signedVolume,
                volume + (inverted ? inside.signedVolume : 0),
                accuracy: 1e-7
            )
            XCTAssertEqual(inside.clipped(to: ice).isEmpty, !inverted)
        }
    }

    func testIntersectingNestedSolidsDoesNotDuplicateContainedMesh() {
        let ice = Mesh.cube(size: 4).merge(.sphere(radius: 1, slices: 12))
        let small = Mesh.cube(size: 0.25)
        XCTAssertEqual(ice.intersection(ice), ice)
        for result in [ice.intersection(small), small.intersection(ice)] {
            XCTAssertTrue(result.polygons.hasClosedManifoldEdges)
            XCTAssertEqual(result.signedVolume, small.signedVolume)
        }
    }

    func testOverlappingSubmeshesCutOnlyOnce() {
        let a = Mesh.cube(center: [-0.5, 0, 0], size: 2)
        let b = Mesh.cube(center: [0.5, 0, 0], size: 2)
        let block = Mesh.cube(size: 4)
        for cutter in [a.merge(b), b.merge(a)] {
            let difference = block.subtracting(cutter)
            XCTAssertEqual(difference.signedVolume, 64 - 12)
            XCTAssertTrue(difference.polygons.hasClosedManifoldEdges)
            XCTAssertTrue(cutter.intersects(.zero))
            XCTAssertTrue(cutter.intersects([1.25, 0, 0]))
            XCTAssertTrue(cutter.intersects([-1.25, 0, 0]))
            XCTAssertFalse(cutter.isKnownConvex)
        }
    }

    func testMixedBubblesInTranslatedIceCubes() {
        let cube = Mesh.cube(size: 4)
        let bubble = Mesh.sphere(radius: 0.5, slices: 12)
        let solid = bubble.translated(by: [-1, 0, 0])
        let cavity = bubble.translated(by: [1, 0, 0]).inverted()
        let ice = Mesh(cavity.polygons + solid.polygons + cube.polygons)
        XCTAssertFalse(ice.intersects([1, 0, 0]))
        XCTAssertTrue(ice.intersects([-1, 0, 0]))
        XCTAssertTrue(ice.intersects(.zero))
        let half = ice.clipped(to: .xy, fill: "cut")
        XCTAssertEqual(half.submeshes.count, 2)
        XCTAssertTrue(half.polygons.hasClosedManifoldEdges)
        XCTAssertEqual(half.signedVolume, 32, accuracy: 1e-7)
        // The right half is removed, leaving the solid bubble and removing the cavity.
        let cut = ice.subtracting(ice.translated(by: [2, 0, 0]))
        XCTAssertEqual(cut.signedVolume, 32 + bubble.signedVolume, accuracy: 1e-7)
        XCTAssertTrue(cut.polygons.hasClosedManifoldEdges)
    }

    func testClippingAnOpenSurfaceDoesNotSealIt() {
        let ice = Mesh.cube(size: 4).merge(.sphere(radius: 1, slices: 12))
        let face = Mesh.fill(.square(size: 0.5), faces: .front)
        let cut = face.intersection(ice)
        XCTAssertEqual(cut.polygons, face.polygons)
        XCTAssertFalse(cut.isWatertight)
    }

    func testCancelledSubmeshDiscoveryDoesNotPoisonBSP() {
        let cube = Mesh.cube(size: 4)
        let mesh = cube.merge(.sphere(radius: 1, slices: 12))
        nonisolated(unsafe) var checks = 0
        _ = mesh.bsp {
            checks += 1
            return checks == 1
        }
        XCTAssertNil(mesh.bspIfSet)
        XCTAssertEqual(mesh.submeshes.count, 2)
        XCTAssertEqual(mesh.bsp { false }.boundary.count, cube.polygons.count)
        XCTAssertFalse(mesh.isKnownConvex)
    }

    func testUnionSubmeshes() {
        let a = Mesh.cube()
        let b = Mesh.cube().translated(by: [2, 0, 0])
        let c = a.union(b)
        let d = Mesh.cube().translated(by: [4, 0, 0])
        XCTAssertEqual(c.union(d).submeshes.count, 3)
    }

    func testUnionOfPrecalculatedSubmeshes() {
        let a = Mesh.cube()
        _ = a.submeshes
        let b = Mesh.cube().translated(by: [2, 0, 0])
        _ = b.submeshes
        let c = a.union(b)
        XCTAssertEqual(c.submeshes.count, 2)
        let d = Mesh.cube().translated(by: [4, 0, 0])
        XCTAssertEqual(c.union(d).submeshes.count, 3)
    }

    // MARK: Convexity

    func testConvexityFalsePositive() {
        let square = Mesh.fill(.square(), faces: .front)
        let square2 = Mesh.fill(.square(), faces: .front).translated(by: -.unitZ)
        let mesh = square.merge(square2)
        XCTAssertNil(mesh.watertightIfSet)
        XCTAssertFalse(mesh.isWatertight)
        XCTAssertFalse(mesh.polygons.areWatertight)
        let bsp = BSP(mesh) { false }
        XCTAssertFalse(bsp.isConvex)
    }
}
