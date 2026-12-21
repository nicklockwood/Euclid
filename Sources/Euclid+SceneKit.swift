//
//  Euclid+SceneKit.swift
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

#if canImport(SceneKit)

import SceneKit

#if canImport(SceneKit.ModelIO)
import SceneKit.ModelIO
#endif

let scnMaterialTypes: [AnyClass] = [SCNMaterial.self]

// MARK: export

public extension SCNVector3 {
    /// Creates a 3D SceneKit vector from a vector.
    /// - Parameter v: The vector to convert.
    init(_ v: Vector) {
        self.init(v.x, v.y, v.z)
    }
}

public extension SCNVector4 {
    /// Creates a 4D SceneKit vector from a color.
    /// - Parameter c: The color to convert.
    init(_ c: Color) {
        self.init(c.red, c.green, c.blue, c.alpha)
    }
}

public extension SCNQuaternion {
    /// Creates a new SceneKit quaternion from a `Rotation`
    /// - Parameter rotation: The rotation to convert.
    /// - Note: `SCNQuaternion` is actually just a typealias for ``SCNVector4`` so be
    ///   careful to avoid type ambiguity when using this value.
    init(_ rotation: Rotation) {
        self.init(rotation.x, rotation.y, rotation.z, rotation.w)
    }
}

public extension SCNMatrix4 {
    /// Creates a new SceneKit matrix from a `Transform`
    /// - Parameter transform: The transform to convert
    init(_ transform: Transform) {
        let node = SCNNode()
        node.setTransform(transform)
        self = node.transform
    }
}

public extension SCNNode {
    /// Applies the transform to the node.
    ///
    /// The transform applies to the orientation, scale, and position of the node.
    /// - Parameter transform: The transform to apply.
    func setTransform(_ transform: Transform) {
        scale = SCNVector3(transform.scale)
        orientation = SCNQuaternion(transform.rotation)
        position = SCNVector3(transform.translation)
    }
}

func defaultMaterialLookup(_ material: Polygon.Material?) -> SCNMaterial? {
    switch material {
    case let scnMaterial as SCNMaterial:
        return scnMaterial
    #if canImport(SceneKit.ModelIO)
    case let material as MDLMaterial:
        let result = SCNMaterial(mdlMaterial: material)
        // Model I/O scalar textures use red; SceneKit's opacity shader samples alpha instead.
        if let texture = material.property(with: .opacity)?.textureSamplerValue?.texture,
           texture.channelCount == 1,
           let image = texture.imageFromTexture()?.takeUnretainedValue(),
           let mask = image.objOpacityImage(for: .red)
        {
            result.transparent.contents = mask
            result.transparent.textureComponents = .all
        }
        return result
    #endif
    case let color as Color:
        return defaultMaterialLookup(OSColor(color))
    case let cfType as CFTypeRef where [
        CGImage.typeID, CGColor.typeID,
    ].contains(CFGetTypeID(cfType)):
        fallthrough
    case is OSColor, is OSImage:
        let scnMaterial = SCNMaterial()
        scnMaterial.diffuse.contents = material
        scnMaterial.diffuse.wrapS = .repeat
        scnMaterial.diffuse.wrapT = .repeat
        scnMaterial.diffuse.magnificationFilter = .nearest
        return scnMaterial
    default:
        return nil
    }
}

extension SCNGeometrySource {
    convenience init(colors: [SCNVector4]) {
        let data = Data(bytes: colors, count: colors.count * MemoryLayout<SCNVector4>.size)

        self.init(
            data: data,
            semantic: .color,
            vectorCount: colors.count,
            usesFloatComponents: true,
            componentsPerVector: 4,
            bytesPerComponent: MemoryLayout<OSColorComponent>.size,
            dataOffset: 0,
            dataStride: 0
        )
    }
}

public extension SCNGeometry {
    /// A closure that maps a Euclid material to a SceneKit material.
    /// - Parameter m: A Euclid material to convert, or `nil` for the default material.
    /// - Returns: An `SCNMaterial` used by SceneKit.
    typealias SCNMaterialProvider = (_ m: Polygon.Material?) -> SCNMaterial?

    /// Creates a geometry from a ``Mesh`` using the default tessellation method.
    /// - Parameters:
    ///   - mesh: The mesh to convert into a SceneKit geometry.
    ///   - materialLookup: A closure to map the polygon material to a SceneKit material.
    convenience init(_ mesh: Mesh, materialLookup: SCNMaterialProvider? = nil) {
        self.init(triangles: mesh, materialLookup: materialLookup)
    }

    /// Creates a geometry from a ``Mesh`` using triangles.
    /// - Parameters:
    ///   - mesh: The mesh to convert into a SceneKit geometry.
    ///   - materialLookup: A closure to map the polygon material to a SceneKit material.
    convenience init(triangles mesh: Mesh, materialLookup: SCNMaterialProvider? = nil) {
        try! self.init(triangles: mesh, materialLookup: materialLookup, isCancelled: { false })
    }

    /// Creates geometry, throwing `CancellationError` when cancelled.
    convenience init(
        triangles mesh: Mesh,
        materialLookup: SCNMaterialProvider? = nil,
        isCancelled: CancellationHandler
    ) throws {
        var cancellationCountdown = cancellationCheckInterval
        try checkCancellation(isCancelled)
        var elements = [SCNGeometryElement]()
        var vertices = [SCNVector3]()
        var normals = [SCNVector3]()
        var texcoords = [CGPoint]()
        var colors = [SCNVector4]()
        var materials = [SCNMaterial]()
        var indicesByVertex = [Vertex: UInt32]()
        let hasTexcoords = mesh.hasTexcoords
        let hasVertexColors = mesh.hasVertexColors
        let materialLookup = materialLookup ?? defaultMaterialLookup
        let polygonsByMaterial = mesh.polygonsByMaterial
        for material in mesh.materials {
            let polygons = polygonsByMaterial[material] ?? []
            materials.append(materialLookup(material) ?? SCNMaterial())
            var indices = [UInt32]()
            for triangle in polygons.triangulate(isCancelled: isCancelled) {
                try checkCancellation(isCancelled, countdown: &cancellationCountdown)
                for vertex in triangle.vertices {
                    if let index = indicesByVertex[vertex] {
                        indices.append(index)
                        continue
                    }
                    let index = UInt32(indicesByVertex.count)
                    indicesByVertex[vertex] = index
                    indices.append(index)
                    vertices.append(SCNVector3(vertex.position))
                    normals.append(SCNVector3(vertex.normal))
                    if hasTexcoords {
                        texcoords.append(CGPoint(vertex.texcoord))
                    }
                    if hasVertexColors {
                        colors.append(SCNVector4(vertex.color.toLinear()))
                    }
                }
            }
            elements.append(SCNGeometryElement(indices: indices, primitiveType: .triangles))
        }
        var sources = [SCNGeometrySource(vertices: vertices)]
        sources.append(SCNGeometrySource(normals: normals))
        if hasTexcoords {
            sources.append(SCNGeometrySource(textureCoordinates: texcoords))
        }
        if hasVertexColors {
            sources.append(SCNGeometrySource(colors: colors))
        }
        try checkCancellation(isCancelled)
        self.init(sources: sources, elements: elements)
        self.materials = materials
    }

    /// Creates a geometry from a ``Mesh`` using convex polygons.
    /// - Parameters:
    ///   - mesh: The mesh to convert into a SceneKit geometry.
    ///   - materialLookup: A closure to map the polygon material to a SceneKit material.
    convenience init(polygons mesh: Mesh, materialLookup: SCNMaterialProvider? = nil) {
        try! self.init(polygons: mesh, materialLookup: materialLookup, isCancelled: { false })
    }

    /// Creates geometry, throwing `CancellationError` when cancelled.
    convenience init(
        polygons mesh: Mesh,
        materialLookup: SCNMaterialProvider? = nil,
        isCancelled: CancellationHandler
    ) throws {
        var cancellationCountdown = cancellationCheckInterval
        try checkCancellation(isCancelled)
        var elementData = [(Int, Data)]()
        var vertices = [SCNVector3]()
        var normals = [SCNVector3]()
        var texcoords = [CGPoint]()
        var colors = [SCNVector4]()
        var materials = [SCNMaterial]()
        var indicesByVertex = [Vertex: UInt32]()
        let hasTexcoords = mesh.hasTexcoords
        let hasVertexColors = mesh.hasVertexColors
        let materialLookup = materialLookup ?? defaultMaterialLookup
        let polygonsByMaterial = mesh.polygonsByMaterial
        for material in mesh.materials {
            materials.append(materialLookup(material) ?? SCNMaterial())
            let polygons = polygonsByMaterial[material]?.tessellate(
                isCancelled: isCancelled
            ) ?? []
            let bufferSize = polygons.reduce(polygons.count) { $0 + $1.vertices.count }
            let indexBuffer = Buffer(capacity: bufferSize * 4)
            for polygon in polygons {
                indexBuffer.append(UInt32(polygon.vertices.count))
            }
            for polygon in polygons {
                try checkCancellation(isCancelled, countdown: &cancellationCountdown)
                for vertex in polygon.vertices {
                    if let index = indicesByVertex[vertex] {
                        indexBuffer.append(index)
                        continue
                    }
                    let index = UInt32(indicesByVertex.count)
                    indicesByVertex[vertex] = index
                    indexBuffer.append(index)
                    vertices.append(SCNVector3(vertex.position))
                    normals.append(SCNVector3(vertex.normal))
                    if hasTexcoords {
                        texcoords.append(CGPoint(vertex.texcoord))
                    }
                    if hasVertexColors {
                        colors.append(SCNVector4(vertex.color.toLinear()))
                    }
                }
            }
            elementData.append((polygons.count, Data(indexBuffer)))
        }
        var sources = [SCNGeometrySource(vertices: vertices)]
        sources.append(SCNGeometrySource(normals: normals))
        if hasTexcoords {
            sources.append(SCNGeometrySource(textureCoordinates: texcoords))
        }
        if hasVertexColors {
            sources.append(SCNGeometrySource(colors: colors))
        }
        try checkCancellation(isCancelled)
        self.init(
            sources: sources,
            elements: elementData.map { count, indexData in
                SCNGeometryElement(
                    data: indexData,
                    primitiveType: .polygon,
                    primitiveCount: count,
                    bytesPerIndex: 4
                )
            }
        )
        self.materials = materials
    }

    /// Creates a wireframe geometry from a collection of line segments.
    /// - Parameter edges: The collection of ``LineSegment`` to convert.
    convenience init(_ edges: some Collection<LineSegment>) {
        var indices = [UInt32]()
        var vertices = [SCNVector3]()
        var indicesByVertex = [Vector: UInt32]()
        func addVertex(_ vertex: Vector) {
            if let index = indicesByVertex[vertex] {
                indices.append(index)
                return
            }
            let index = UInt32(indicesByVertex.count)
            indicesByVertex[vertex] = index
            indices.append(index)
            vertices.append(SCNVector3(vertex))
        }
        for edge in edges {
            addVertex(edge.start)
            addVertex(edge.end)
        }
        self.init(
            sources: [SCNGeometrySource(vertices: vertices)],
            elements: [
                SCNGeometryElement(indices: indices, primitiveType: .line),
            ]
        )
    }

    /// Creates a wireframe geometry from a mesh.
    /// - Parameter mesh: The ``Mesh`` to use for the wireframe geometry.
    convenience init(wireframe mesh: Mesh) {
        self.init(mesh.uniqueEdges)
    }

    /// Creates line-segment geometry representing the vertex normals of a mesh.
    /// - Parameters:
    ///   - mesh: The input ``Mesh``.
    ///   - scale: The line length of the normal indicators.
    convenience init(normals mesh: Mesh, scale: Double = 1) {
        self.init(Set(mesh.polygons.flatMap { $0.vertices.compactMap {
            LineSegment(start: $0.position, end: $0.position + $0.normal * scale)
        }}))
    }

    /// Creates a wrieframe geometry from a path.
    /// - Parameter path: The ``Path`` to convert into a geometry.
    convenience init(_ path: Path) {
        var indices = [UInt32]()
        var vertices = [SCNVector3]()
        var colors = [SCNVector4]()
        var indicesByPoint = [Vector: UInt32]()
        let hasColors = path.hasColors
        for path in path.subpaths {
            for vertex in path.edgeVertices {
                let position = vertex.position
                if let index = indicesByPoint[position] {
                    indices.append(index)
                    continue
                }
                let index = UInt32(indicesByPoint.count)
                indicesByPoint[position] = index
                indices.append(index)
                vertices.append(SCNVector3(position))
                if hasColors {
                    colors.append(SCNVector4(vertex.color.toLinear()))
                }
            }
        }
        var sources = [SCNGeometrySource(vertices: vertices)]
        if hasColors {
            sources.append(SCNGeometrySource(colors: colors))
        }
        self.init(
            sources: sources,
            elements: [
                SCNGeometryElement(indices: indices, primitiveType: .line),
            ]
        )
    }

    /// Creates a wireframe geometry from a bounding box.
    /// - Parameter bounds: The ``Bounds`` to convert into a geometry.
    convenience init(_ bounds: Bounds) {
        let vertices = bounds.corners.map { SCNVector3($0) }
        let indices: [UInt32] = [
            // bottom
            0, 1, 1, 2, 2, 3, 3, 0,
            // top
            4, 5, 5, 6, 6, 7, 7, 4,
            // columns
            0, 4, 1, 5, 2, 6, 3, 7,
        ]
        self.init(
            sources: [SCNGeometrySource(vertices: vertices)],
            elements: [
                SCNGeometryElement(indices: indices, primitiveType: .line),
            ]
        )
    }
}

// MARK: import

private extension Data {
    func index(at index: Int, bytes: Int) -> UInt32 {
        switch bytes {
        case 1: UInt32(self[index])
        case 2: UInt32(uint16(at: index * 2))
        case 4: uint32(at: index * 4)
        default: preconditionFailure()
        }
    }

    func uint16(at index: Int) -> UInt16 {
        var int: UInt16 = 0
        withUnsafeMutablePointer(to: &int) { pointer in
            copyBytes(
                to: UnsafeMutableBufferPointer(start: pointer, count: 1),
                from: index ..< index + 2
            )
        }
        return int
    }

    func uint32(at index: Int) -> UInt32 {
        var int: UInt32 = 0
        withUnsafeMutablePointer(to: &int) { pointer in
            copyBytes(
                to: UnsafeMutableBufferPointer(start: pointer, count: 1),
                from: index ..< index + 4
            )
        }
        return int
    }

    func float(at index: Int) -> Double {
        var float: Float = 0
        withUnsafeMutablePointer(to: &float) { pointer in
            copyBytes(
                to: UnsafeMutableBufferPointer(start: pointer, count: 1),
                from: index ..< index + 4
            )
        }
        return Double(float)
    }

    func vector(at index: Int) -> Vector {
        [float(at: index), float(at: index + 4), float(at: index + 8)]
    }

    func color(at index: Int, hasAlpha: Bool) -> Color {
        Color(
            red: float(at: index),
            green: float(at: index + 4),
            blue: float(at: index + 8),
            alpha: hasAlpha ? float(at: index + 12) : 1
        )
    }
}

public extension Vector {
    /// Creates a new vector from a SceneKit vector.
    /// - Parameter v: The SceneKit `SCNVector3`.
    init(_ v: SCNVector3) {
        self.init(Double(v.x), Double(v.y), Double(v.z))
    }
}

public extension Rotation {
    /// Creates a rotation from a SceneKit quaternion.
    /// - Parameter q: The `SCNQuaternion` to convert.
    init(_ q: SCNQuaternion) {
        self.init(Double(q.x), Double(q.y), Double(q.z), Double(q.w))
    }
}

public extension Transform {
    /// Creates a transform from a SceneKit transform matrix.
    /// - Parameter scnMatrix: The `SCNMatrix4` from which to determine the transform.
    init(_ scnMatrix: SCNMatrix4) {
        let node = SCNNode()
        node.transform = scnMatrix
        self = .transform(from: node)
    }

    /// Creates a transform from the current position, scale and orientation of a SceneKit node.
    /// - Parameter scnNode: The `SCNNode` from which to determine the transform.
    static func transform(from scnNode: SCNNode) -> Transform {
        Transform(
            scale: Vector(scnNode.scale),
            rotation: Rotation(scnNode.orientation),
            translation: Vector(scnNode.position)
        )
    }
}

public extension Bounds {
    /// Creates a bounds from two SceneKit vectors.
    /// - Parameter scnBoundingBox: A tuple of two `SCNVector3` that
    ///   represent opposite corners of the bounding box volume.
    init(_ scnBoundingBox: (min: SCNVector3, max: SCNVector3)) {
        self.init(
            min: Vector(scnBoundingBox.min),
            max: Vector(scnBoundingBox.max)
        )
    }
}

public extension Mesh {
    /// A closure that maps a SceneKit material to a Euclid material.
    /// - Parameter m: An `SCNMaterial` material to convert.
    /// - Returns: A ``Material`` instance, or `nil` for the default material.
    typealias SCNMaterialProvider = (_ m: SCNMaterial) -> Material?

    /// Creates a mesh from a SceneKit node, with optional material mapping.
    /// - Parameters:
    ///   - scnNode: The `SCNNode` to convert into a mesh.
    ///   - ignoringTransforms: Should transforms from the input node and its children be ignored.
    ///   - linearColors: Interpret vertex RGB as linear light and convert to sRGB. Alpha is unchanged.
    ///   - materialLookup: An optional closure to map the SceneKit materials to Euclid materials.
    ///     If omitted, the `SCNMaterial` will be directly used as the mesh material.
    init(
        _ scnNode: SCNNode,
        ignoringTransforms: Bool = false,
        linearColors: Bool = true,
        materialLookup: SCNMaterialProvider? = nil
    ) {
        var meshes = [Mesh]()
        if let mesh = scnNode.geometry.flatMap({
            Mesh($0, linearColors: linearColors, materialLookup: materialLookup)
        }) {
            meshes.append(mesh)
        }
        meshes += scnNode.childNodes.map {
            Mesh($0, ignoringTransforms: ignoringTransforms, linearColors: linearColors, materialLookup: materialLookup)
        }
        var mesh = Mesh.merge(meshes)
        if !ignoringTransforms {
            if !SCNMatrix4IsIdentity(scnNode.pivot) {
                mesh = mesh.transformed(by: Transform(SCNMatrix4Invert(scnNode.pivot)))
            }
            mesh = mesh.transformed(by: .transform(from: scnNode))
        }
        self = mesh
    }

    /// Creates a mesh from a node, throwing `CancellationError` when cancelled.
    init(
        _ scnNode: SCNNode,
        ignoringTransforms: Bool = false,
        linearColors: Bool = true,
        materialLookup: SCNMaterialProvider? = nil,
        isCancelled: CancellationHandler
    ) throws {
        try checkCancellation(isCancelled)
        var meshes = [Mesh]()
        if let mesh = try scnNode.geometry.map({
            try Mesh($0, linearColors: linearColors, materialLookup: materialLookup, isCancelled: isCancelled)
        }) {
            meshes.append(mesh)
        }
        meshes += try scnNode.childNodes.map {
            try Mesh(
                $0,
                ignoringTransforms: ignoringTransforms,
                linearColors: linearColors,
                materialLookup: materialLookup,
                isCancelled: isCancelled
            )
        }
        var mesh = Mesh.merge(meshes)
        if !ignoringTransforms {
            if !SCNMatrix4IsIdentity(scnNode.pivot) {
                mesh = mesh.transformed(by: Transform(SCNMatrix4Invert(scnNode.pivot)))
            }
            mesh = mesh.transformed(by: .transform(from: scnNode))
        }
        try checkCancellation(isCancelled)
        self = mesh
    }

    /// Creates a mesh from a SceneKit geometry, with optional material mapping.
    /// - Parameters:
    ///   - scnGeometry: The `SCNGeometry` to convert into a mesh.
    ///   - linearColors: Interpret vertex RGB as linear light and convert to sRGB. Alpha is unchanged.
    ///   - materialLookup: An optional closure to map SceneKit materials to Euclid materials.
    ///     If omitted, the `SCNMaterial` will be directly used as the mesh material.
    init?(
        _ scnGeometry: SCNGeometry,
        linearColors: Bool = true,
        materialLookup: SCNMaterialProvider? = nil
    ) {
        do {
            try self.init(scnGeometry, linearColors: linearColors, materialLookup: materialLookup) { false }
        } catch {
            print(error)
            return nil
        }
    }

    /// Creates a mesh from a SceneKit geometry, with optional material mapping.
    /// - Parameters:
    ///   - scnGeometry: The `SCNGeometry` to convert into a mesh.
    ///   - linearColors: Interpret vertex RGB as linear light and convert to sRGB. Alpha is unchanged.
    ///   - materialLookup: An optional closure to map SceneKit materials to Euclid materials.
    ///     If omitted, the `SCNMaterial` will be directly used as the mesh material.
    ///   - isCancelled: Callback used to cancel the operation.
    init(
        _ scnGeometry: SCNGeometry,
        linearColors: Bool = true,
        materialLookup: SCNMaterialProvider? = nil,
        isCancelled: CancellationHandler
    ) throws {
        var cancellationCountdown = cancellationCheckInterval
        try checkCancellation(isCancelled)
        // Force properties to update
        let scnGeometry = scnGeometry.copy() as! SCNGeometry

        var polygons = [Polygon]()
        let sources = scnGeometry.sources
        let sourceChannels: [Int] = if #available(macOS 13.0, iOS 16.0, tvOS 16.0, *) {
            scnGeometry.geometrySourceChannels?.map(\.intValue) ??
                Array(repeating: 0, count: sources.count)
        } else {
            Array(repeating: 0, count: sources.count)
        }
        if sourceChannels.count != sources.count {
            throw IOError("Mismatched source and source-channel counts in SCNGeometry")
        }
        let supportedSources = zip(sources, sourceChannels).filter {
            [.vertex, .normal, .color, .texcoord].contains($0.0.semantic)
        }
        func apply(_ source: SCNGeometrySource, at index: Int, to vertex: inout Vertex) throws {
            guard index >= 0, index < source.vectorCount else {
                throw IOError("SCNGeometry source index \(index) exceeds vector count \(source.vectorCount)")
            }
            let offset = source.dataOffset + index * source.dataStride
            switch source.semantic {
            case .vertex:
                vertex.position = source.data.vector(at: offset)
            case .normal:
                vertex.normal = source.data.vector(at: offset)
            case .color:
                let color = source.data.color(at: offset, hasAlpha: source.componentsPerVector > 3)
                vertex.color = linearColors ? color.toSRGB() : color
            case .texcoord:
                vertex.texcoord = [
                    source.data.float(at: offset),
                    source.data.float(at: offset + 4),
                ]
            default:
                break
            }
        }
        let materialLookup = materialLookup ?? { $0 as Material }
        let materials = scnGeometry.materials.map(materialLookup)
        for (index, element) in scnGeometry.elements.enumerated() {
            let material = materials.isEmpty ? nil : materials[index % materials.count]
            let indexData = element.data
            let indexSize = element.bytesPerIndex
            let indexCount = indexData.count / indexSize
            let channelCount: Int
            let channelsAreInterleaved: Bool
            if #available(macOS 13.0, iOS 16.0, tvOS 16.0, *) {
                channelCount = element.indicesChannelCount
                channelsAreInterleaved = element.hasInterleavedIndicesChannels
            } else {
                channelCount = 1
                channelsAreInterleaved = false
            }
            guard channelCount > 0 else {
                throw IOError("SCNGeometry element has no index channels")
            }
            func sourceIndex(at i: Int, channel: Int, channelIndexCount: Int, offset: Int = 0) throws -> Int {
                guard channel >= 0, channel < channelCount else {
                    throw IOError("SCNGeometry source channel \(channel) exceeds channel count \(channelCount)")
                }
                let index = offset + (channelsAreInterleaved ?
                    i * channelCount + channel :
                    channel * channelIndexCount + i)
                guard index >= 0, index < indexCount else {
                    throw IOError("SCNGeometry element index \(index) exceeds index count \(indexCount)")
                }
                return Int(indexData.index(at: index, bytes: indexSize))
            }
            func vertex(at i: Int, channelIndexCount: Int, offset: Int = 0) throws -> Vertex {
                try checkCancellation(isCancelled, countdown: &cancellationCountdown)
                var vertex = Vertex(.zero)
                for (source, channel) in supportedSources {
                    try apply(
                        source,
                        at: sourceIndex(at: i, channel: channel, channelIndexCount: channelIndexCount, offset: offset),
                        to: &vertex
                    )
                }
                return vertex
            }
            switch element.primitiveType {
            case .triangles:
                let triangleCount = element.primitiveCount
                let channelIndexCount = triangleCount * 3
                if channelIndexCount * channelCount > indexCount {
                    throw IOError("Triangle index count exceeds SCNGeometry element index count")
                }
                for i in 0 ..< triangleCount {
                    try Polygon([
                        vertex(at: i * 3, channelIndexCount: channelIndexCount),
                        vertex(at: i * 3 + 1, channelIndexCount: channelIndexCount),
                        vertex(at: i * 3 + 2, channelIndexCount: channelIndexCount),
                    ], material: material).map {
                        polygons.append($0)
                    }
                }
            case .triangleStrip:
                // TODO: fix the math here
                let channelIndexCount = element.primitiveCount + 2
                if channelIndexCount * channelCount > indexCount {
                    throw IOError("Triangle strip index count exceeds SCNGeometry element index count")
                }
                for i in stride(from: 0, to: element.primitiveCount - 1, by: 2) {
                    try Polygon([
                        vertex(at: i, channelIndexCount: channelIndexCount),
                        vertex(at: i + 1, channelIndexCount: channelIndexCount),
                        vertex(at: i + 2, channelIndexCount: channelIndexCount),
                    ], material: material).map {
                        polygons.append($0)
                    }
                    try Polygon([
                        vertex(at: i + 3, channelIndexCount: channelIndexCount),
                        vertex(at: i + 2, channelIndexCount: channelIndexCount),
                        vertex(at: i + 1, channelIndexCount: channelIndexCount),
                    ], material: material).map {
                        polygons.append($0)
                    }
                }
            case .polygon:
                let polyCount = element.primitiveCount
                if polyCount > indexCount {
                    throw IOError("Polygon count \(polyCount) exceeds index count \(indexCount)")
                }
                let channelIndexCount = (0 ..< polyCount).reduce(0) {
                    $0 + Int(indexData.index(at: $1, bytes: indexSize))
                }
                if polyCount + channelIndexCount * channelCount > indexCount {
                    throw IOError("Polygon indices exceed SCNGeometry element index count")
                }
                var index = 0
                for i in 0 ..< polyCount {
                    let vertexCount = Int(indexData.index(at: i, bytes: indexSize))
                    var vertices = [Vertex]()
                    for _ in 0 ..< vertexCount {
                        try vertices.append(vertex(
                            at: index,
                            channelIndexCount: channelIndexCount,
                            offset: polyCount
                        ))
                        index += 1
                    }
                    polygons += .init(vertices, material: material, isCancelled: isCancelled)
                }
            default:
                throw IOError("Unsupported SCNGeometryPrimitiveType: \(element.primitiveType.rawValue)")
            }
        }
        let isKnownConvex: Bool
        let noSubmeshes: Bool
        switch scnGeometry {
        case is SCNPlane,
             is SCNBox,
             is SCNPyramid,
             is SCNSphere,
             is SCNCylinder,
             is SCNCone,
             is SCNCapsule:
            isKnownConvex = true
            noSubmeshes = true
        case is SCNTube,
             is SCNTorus:
            isKnownConvex = false
            noSubmeshes = true
        case is SCNText,
             is SCNShape:
            isKnownConvex = false
            noSubmeshes = false
        default:
            isKnownConvex = false
            noSubmeshes = false
        }
        try checkCancellation(isCancelled)
        var holeEdges = polygons.holeEdges(isCancelled: isCancelled)
        var precision = epsilon * 10
        for _ in 0 ..< 3 where !holeEdges.isEmpty && !isCancelled() {
            let holePoints = holeEdges.reduce(into: Set<Vector>()) {
                $0.insert($1.start)
                $0.insert($1.end)
            }
            polygons = polygons.mergingVertices(holePoints, withPrecision: precision, isCancelled: isCancelled)
            holeEdges = polygons.holeEdges(isCancelled: isCancelled)
            precision *= 10
        }
        try checkCancellation(isCancelled)
        self.init(
            unchecked: polygons,
            bounds: Bounds(scnGeometry.boundingBox),
            bsp: nil,
            isConvex: isKnownConvex,
            isWatertight: holeEdges.isEmpty,
            isPlanar: nil,
            submeshes: noSubmeshes ? [] : nil
        )
    }

    /// Creates a mesh from a SceneKit geometry, with the material you provide.
    /// - Parameters:
    ///   - scnGeometry: The `SCNGeometry` to convert.
    ///   - material: A ``Material`` to apply to the geometry, replacing any existing materials.
    ///     Pass `nil` to use the default Euclid material.
    init?(_ scnGeometry: SCNGeometry, material: Material?) {
        self.init(scnGeometry) { _ in material }
    }
}

public extension SCNSceneSource {
    /// Loads a scene, throwing `CancellationError` if the callback requests cancellation.
    func scene(
        options: [SCNSceneSource.LoadingOption: Any]? = nil,
        isCancelled: @escaping CancellationHandler
    ) throws -> SCNScene {
        try checkCancellation(isCancelled)
        let cancellation = CancellationState()
        let scene = scene(options: options) { _, _, error, stop in
            cancellation.record(error)
            if cancellation.check(isCancelled) { stop.pointee = true }
        }
        try checkCancellation(isCancelled)
        if cancellation.check(isCancelled) { throw CancellationError() }
        guard let scene else { throw cancellation.failure() ?? CocoaError(.fileReadCorruptFile) }
        return scene
    }
}

#if !os(watchOS)

extension SCNScene {
    func write(to url: URL, isCancelled: @escaping CancellationHandler) throws -> Bool {
        try checkCancellation(isCancelled)
        let cancellation = CancellationState()
        let result = write(to: url, options: nil, delegate: nil) { _, _, stop in
            if cancellation.check(isCancelled) { stop.pointee = true }
        }
        try checkCancellation(isCancelled)
        if cancellation.check(isCancelled) { throw CancellationError() }
        return result
    }
}

#endif

#else

let scnMaterialTypes: [AnyClass] = []

#endif
