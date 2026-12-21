//
//  BoundsTests.swift
//  EuclidTests
//
//  Created by Nick Lockwood on 22/01/2020.
//  Copyright © 2020 Nick Lockwood. All rights reserved.
//

@testable import Euclid
import XCTest

final class BoundsTests: XCTestCase {
    func testUndirectedEdgesForDegenerateBounds() {
        XCTAssertEqual(Path.square(size: 2).bounds.undirectedEdges.count, 4)
        XCTAssertEqual(Bounds(.zero, .unitZ).undirectedEdges.count, 1)
        XCTAssertTrue(Bounds(.zero, .zero).undirectedEdges.isEmpty)
        XCTAssertTrue(Bounds.empty.undirectedEdges.isEmpty)
    }

    func testBoundsIsFinite() {
        XCTAssertTrue(Bounds(.zero, .zero).isFinite)
        XCTAssertFalse(Bounds.empty.isFinite)
        XCTAssertFalse(Bounds(min: .zero, max: [1, .infinity, 1]).isFinite)
    }

    func testBoundsOfPolygonCollection() {
        let polygons = Mesh.cube().polygons.dropFirst(2)
        XCTAssertEqual(Bounds(polygons), Bounds(polygons.flatMap(\.vertices)))
        XCTAssertEqual(Bounds(polygons.prefix(0)), .empty)
    }

    func testPointMinkowskiSum() {
        let box = Bounds(min: .zero, max: [1, 1, 1])
        let point = Vector(5, 0, 0)
        XCTAssertEqual(box.minkowskiSum(with: Bounds([point])), box.translated(by: point))
    }

    // MARK: Union

    func testUnionOfCoincidingBounds() {
        let a = Bounds(min: -.one, max: .one)
        let b = Bounds(min: -.one, max: .one)
        let c = a.union(b)
        XCTAssertEqual(c, a)
    }

    func testUnionOfAdjacentBounds() {
        let a = Bounds(min: [-1, -0.5, -0.5], max: [0, 0.5, 0.5])
        let b = Bounds(min: [0, -0.5, -0.5], max: [1, 0.5, 0.5])
        let c = Bounds(min: [-1, -0.5, -0.5], max: [1, 0.5, 0.5])
        XCTAssertEqual(a.union(b), c)
    }

    func testUnionOfEmptyAndBounds() {
        let a = Bounds.empty
        let b = Bounds(min: -.one, max: .one)
        let c = a.union(b)
        XCTAssertEqual(c, b)
    }

    func testUnionOfBoundsAndEmpty() {
        let a = Bounds(min: -.one, max: .one)
        let b = Bounds.empty
        let c = a.union(b)
        XCTAssertEqual(c, a)
    }

    func testUnionOfPointBounds() {
        let a = Bounds(.zero, .zero)
        let b = Bounds(.unitZ, .unitZ)
        let expected = Bounds(.zero, .unitZ)
        XCTAssertEqual(a.union(b), expected)
        XCTAssertEqual(b.union(a), expected)
        XCTAssertEqual(Bounds([a, b]), expected)
    }

    func testUnionOfPointAndFlatBounds() {
        let point = Bounds(.unitZ, .unitZ)
        let plane = Bounds([-1, -1, 0], [1, 1, 0])
        let expected = Bounds([-1, -1, 0], [1, 1, 1])
        XCTAssertEqual(point.union(plane), expected)
        XCTAssertEqual(plane.union(point), expected)
        XCTAssertEqual(Bounds([point, plane]), expected)
    }

    func testUnionIgnoresInvertedBounds() {
        let inverted = Bounds(min: [2, 3, 4], max: [1, 5, 6])
        let point = Bounds(.unitZ, .unitZ)
        XCTAssertEqual(inverted.union(point), point)
        XCTAssertEqual(point.union(inverted), point)
        XCTAssertEqual(Bounds([point, inverted]), point)
        XCTAssertEqual(Bounds([inverted]), .empty)
        XCTAssertEqual(inverted.union(.empty), .empty)
    }

    // MARK: Intersection

    func testDisjointIntersectionRemainsEmpty() {
        let a = Bounds(min: .zero, max: [1, 1, 1])
        let empty = a.intersection(a.translated(by: [2, 0, 0]))
        let enclosing = Bounds(min: [-5, -5, -5], max: [5, 5, 5])
        XCTAssertFalse(empty.intersects(enclosing))
        XCTAssertFalse(enclosing.intersects(empty))
        XCTAssertTrue(enclosing.intersects(Bounds(.zero, .zero)))
    }

    func testIntersectionOfCoincidingBounds() {
        let a = Bounds(min: -.one, max: .one)
        let b = Bounds(min: -.one, max: .one)
        let c = a.intersection(b)
        XCTAssertEqual(c, a)
    }

    func testIntersectionOfAdjacentBounds() {
        let a = Bounds(min: [-1, -0.5, -0.5], max: [0, 0.5, 0.5])
        let b = Bounds(min: [0, -0.5, -0.5], max: [1, 0.5, 0.5])
        let c = Bounds(min: [0, -0.5, -0.5], max: [0, 0.5, 0.5])
        XCTAssertEqual(a.intersection(b), c)
    }

    func testIntersectionOfEmptyAndBounds() {
        let a = Bounds.empty
        let b = Bounds(min: -.one, max: .one)
        let c = a.intersection(b)
        XCTAssertEqual(c, .empty)
    }

    func testIntersectionOfBoundsAndEmpty() {
        let a = Bounds(min: -.one, max: .one)
        let b = Bounds.empty
        let c = a.intersection(b)
        XCTAssertEqual(c, .empty)
    }

    // MARK: isEmpty

    func testEmptyBoundsIsEmpty() {
        let bounds = Bounds.empty
        XCTAssert(bounds.isEmpty)
    }

    func testNegativeVolumeBoundsIsEmpty() {
        let bounds = Bounds(min: .one, max: -.one)
        XCTAssert(bounds.isEmpty)
    }

    func testZeroSizedBoundsIsEmpty() {
        let bounds = Bounds(min: .zero, max: .zero)
        XCTAssert(bounds.isEmpty)
    }

    func testBoundsWithNegativeWidthIsEmpty() {
        let bounds = Bounds(min: .zero, max: [-1, 1, 1])
        XCTAssert(bounds.isEmpty)
    }

    func testBoundsWithZeroWidthIsNotEmpty() {
        let bounds = Bounds(min: .zero, max: [0, 1, 1])
        XCTAssertFalse(bounds.isEmpty)
    }

    func testBoundsWithNegativeHeightIsEmpty() {
        let bounds = Bounds(min: .zero, max: [1, -1, 1])
        XCTAssert(bounds.isEmpty)
    }

    func testBoundsWithZeroHeightIsNotEmpty() {
        let bounds = Bounds(min: .zero, max: [1, 0, 1])
        XCTAssertFalse(bounds.isEmpty)
    }

    func testBoundsWithNegativeDepthIsEmpty() {
        let bounds = Bounds(min: .zero, max: [1, 1, -1])
        XCTAssert(bounds.isEmpty)
    }

    func testBoundsWithZeroDepthIsNotEmpty() {
        let bounds = Bounds(min: .zero, max: [1, 1, 0])
        XCTAssertFalse(bounds.isEmpty)
    }

    func testTransformPointBounds() {
        let point = Vector(1, 2, 3)
        let bounds = Bounds([point])
        let rotation = Rotation.roll(.halfPi)
        XCTAssertEqual(bounds.rotated(by: rotation), Bounds([point.rotated(by: rotation)]))
        XCTAssertEqual(bounds.scaled(by: 2), Bounds([point * 2]))
        XCTAssertEqual(bounds.scaled(by: [-1, 2, 3]), Bounds([Vector(-1, 4, 9)]))
    }

    func testRotatedEmptyBoundsIsEmpty() {
        let rotation = Rotation(
            roll: .radians(-0.5 * .pi),
            yaw: .radians(-0.4999 * .pi),
            pitch: .radians(-0.5 * .pi)
        )
        XCTAssert(Bounds.empty.rotated(by: rotation).isEmpty)
        XCTAssert(Bounds.empty.transformed(by: .rotation(rotation)).isEmpty)
    }

    func testTranslatedEmptyBoundsIsEmpty() {
        let offset = Vector(2.5539, 0.5531, 0.0131)
        XCTAssert(Bounds.empty.translated(by: offset).isEmpty)
        XCTAssert(Bounds.empty.transformed(by: .translation(offset)).isEmpty)
    }

    func testScaledEmptyBoundsIsEmpty() {
        XCTAssert(Bounds.empty.scaled(by: 0).isEmpty)
        XCTAssert(Bounds.empty.scaled(by: -1).isEmpty)
        XCTAssert(Bounds.empty.transformed(by: .scale(.zero)).isEmpty)
        XCTAssert(Bounds.empty.transformed(by: .scale(-.one)).isEmpty)
    }

    // MARK: PointComparable

    func testNearestPoint() {
        let bounds = Bounds(min: -.one, max: .one)
        let point = Vector(-10, 0, 0)
        XCTAssertEqual(bounds.nearestPoint(to: point), [-1, 0, 0])
    }

    func testNearestPointToEmptyBounds() {
        let bounds = Bounds.empty
        let point = Vector(-10, 0, 0)
        XCTAssertEqual(bounds.nearestPoint(to: point), bounds.min)
    }

    func testPointInsideBounds() {
        let transform = Transform.random()
        let bounds = Bounds(min: -.one, max: .one).transformed(by: transform)
        let point = Vector.random(in: -.one ... .one).transformed(by: transform)
        XCTAssertEqual(bounds.nearestPoint(to: point), point)
        XCTAssert(bounds.intersects(point))
    }

    // MARK: LineComparable

    func testDistanceFromParallelLine() {
        let bounds = Bounds(min: -.one, max: .one)
        let line = Line(unchecked: .unitY * 2, direction: .unitX)
            .rotated(by: .random(in: .xz))
        XCTAssertEqual(bounds.distance(from: line), 1)
        XCTAssertFalse(bounds.intersects(line))
    }

    func testDistanceFromIntersectingLine() {
        let bounds = Bounds(min: -.one, max: .one)
        let line = Line(unchecked: .zero, direction: .unitX)
            .translated(by: .random(in: -.one ... .one))
            .rotated(by: .random())
        XCTAssertEqual(bounds.distance(from: line), 0)
        XCTAssert(bounds.intersects(line))
    }
}
