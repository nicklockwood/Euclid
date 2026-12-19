//
//  Mesh+OBJ.swift
//  Euclid
//
//  Created by Nick Lockwood on 21/08/2023.
//  Copyright © 2023 Nick Lockwood. All rights reserved.
//

import Foundation

// MARK: Export

public extension Mesh {
    /// Return Wavefront OBJ string data for the mesh.
    func objString() -> String {
        // This overload cannot cancel, so the throwing implementation cannot fail.
        try! objString(isCancelled: { false })
    }

    /// Returns OBJ text, throwing `CancellationError` when cancelled.
    func objString(isCancelled: CancellationHandler) throws -> String {
        var cancellationCountdown = cancellationCheckInterval
        try checkCancellation(isCancelled)
        var vertices = [Vertex](), indicesByVertex = [Vertex: Int]()
        var texcoords = [Vector](), indicesByTexcoord = [Vector: Int]()
        var normals = [Vector](), indicesByNormal = [Vector: Int]()
        let hasTexcoords = hasTexcoords, hasVertexNormals = hasVertexNormals
        let hasVertexColors = hasVertexColors

        let indices = try polygons.tessellate(isCancelled: isCancelled).map { polygon -> [OBJVertex] in
            try checkCancellation(isCancelled, countdown: &cancellationCountdown)
            return try polygon.vertices.map { vertex -> OBJVertex in
                try checkCancellation(isCancelled, countdown: &cancellationCountdown)
                let texcoordIndex = hasTexcoords ? indicesByTexcoord[vertex.texcoord] ?? {
                    let index = indicesByTexcoord.count + 1
                    indicesByTexcoord[vertex.texcoord] = index
                    texcoords.append(vertex.texcoord)
                    return index
                }() : 0
                let normalIndex = hasVertexNormals ? indicesByNormal[vertex.normal] ?? {
                    let index = indicesByNormal.count + 1
                    indicesByNormal[vertex.normal] = index
                    normals.append(vertex.normal)
                    return index
                }() : 0
                let vertex = Vertex(vertex.position, color: vertex.color)
                let vertexIndex = indicesByVertex[vertex] ?? {
                    let index = indicesByVertex.count + 1
                    indicesByVertex[vertex] = index
                    vertices.append(vertex)
                    return index
                }()
                return (vertexIndex, texcoordIndex, normalIndex)
            }
        }

        func vertexIndexString(_ vertex: OBJVertex) -> String {
            if hasTexcoords {
                if hasVertexNormals {
                    return "\(vertex.0)/\(vertex.texcoord)/\(vertex.normal)"
                }
                return "\(vertex.vertex)/\(vertex.texcoord)"
            } else if hasVertexNormals {
                return "\(vertex.vertex)//\(vertex.normal)"
            }
            return "\(vertex.vertex)"
        }

        func vertexString(_ vertex: Vertex) -> String {
            "v \(vertex.position.objString)\(hasVertexColors ? " \(vertex.color.objString)" : "")"
        }

        func textcoordString(_ vector: Vector) -> String {
            vector.z == 0 ? "vt \(vector.x.compactString) \(vector.y.compactString)" : "vt \(vector.objString)"
        }

        let vertexStrings = try vertices.map {
            try checkCancellation(isCancelled, countdown: &cancellationCountdown)
            return vertexString($0)
        }
        let texcoordStrings = try hasTexcoords ? texcoords.map {
            try checkCancellation(isCancelled, countdown: &cancellationCountdown)
            return textcoordString($0)
        } : nil
        let normalStrings = try hasVertexNormals ? normals.map {
            try checkCancellation(isCancelled, countdown: &cancellationCountdown)
            return "vn \($0.objString)"
        } : nil
        let indexStrings = try indices.map {
            try checkCancellation(isCancelled, countdown: &cancellationCountdown)
            return "f \($0.map(vertexIndexString).joined(separator: " "))"
        }
        try checkCancellation(isCancelled)
        return [
            vertexStrings.joined(separator: "\n"),
            texcoordStrings?.joined(separator: "\n"),
            normalStrings?.joined(separator: "\n"),
            indexStrings.joined(separator: "\n"),
        ].compactMap { $0 }.joined(separator: "\n\n")
    }
}

private extension Color {
    var objString: String {
        "\(red.compactString) \(green.compactString) \(blue.compactString)"
    }
}

private extension Vector {
    var objString: String {
        "\(x.compactString) \(y.compactString) \(z.compactString)"
    }
}

private typealias OBJVertex = (
    vertex: Int,
    texcoord: Int,
    normal: Int
)

// MARK: Import

public extension Mesh {
    /// Create a mesh from a Wavefront OBJ string.
    /// - Parameters:
    ///   - objString: OBJ string data.
    ///   - options: The import options.
    init?(objString: String, options: ImportOptions = .init()) {
        try? self.init(objString: objString, options: options, isCancelled: { false })
    }

    /// Creates a mesh from OBJ text, throwing `CancellationError` if the callback returns `true`.
    init?(objString: String, options: ImportOptions = .init(), isCancelled: CancellationHandler) throws {
        var cancellationCountdown = cancellationCheckInterval
        try checkCancellation(isCancelled)
        var vertices = [Vertex]()
        var normals = [Vector]()
        var texcoords = [Vector]()
        var faces = [[OBJVertex]]()

        var lines = StringLines(objString)
        while let command = try lines.readCommand(isCancelled: isCancelled) {
            try checkCancellation(isCancelled, countdown: &cancellationCountdown)
            switch command {
            case .invalid:
                return nil
            case let .vertex(vertex):
                vertices.append(vertex)
            case let .normal(normal):
                normals.append(normal)
            case let .texcoord(texcoord):
                texcoords.append(texcoord)
            case let .face(indices):
                // Relative indices count backwards from the declarations preceding this face.
                func absolute(_ index: Int, count: Int) -> Int {
                    index < 0 ? count + index + 1 : index
                }
                faces.append(indices.map {
                    (
                        absolute($0.vertex, count: vertices.count),
                        absolute($0.texcoord, count: texcoords.count),
                        absolute($0.normal, count: normals.count)
                    )
                })
            }
        }

        func lookup<T>(_ index: Int, in vectors: [T]) -> T? {
            index > 0 && index <= vectors.count ? vectors[index - 1] : nil
        }

        func lookup(_ index: OBJVertex) -> Vertex? {
            guard var vertex = lookup(index.vertex, in: vertices) else {
                return nil
            }
            lookup(index.texcoord, in: texcoords).map { vertex.texcoord = $0 }
            lookup(index.normal, in: normals).map { vertex.normal = $0 }
            return vertex
        }

        var mesh = try Mesh(faces.flatMap {
            try checkCancellation(isCancelled, countdown: &cancellationCountdown)
            let vertices = $0.compactMap(lookup)
            guard vertices.count == $0.count else { return [Polygon]() }
            return [Polygon](vertices, material: nil, isCancelled: isCancelled)
        })
        if options.repairWinding ?? false {
            mesh = mesh.withConsistentWinding(isCancelled: isCancelled)
        }
        try checkCancellation(isCancelled)
        self = mesh
    }
}

private enum OBJCommand {
    case invalid
    case vertex(Vertex)
    case normal(Vector)
    case texcoord(Vector)
    case face([OBJVertex])
}

private extension StringLines {
    mutating func skipBlankLinesAndComments(isCancelled: CancellationHandler) throws {
        var cancellationCountdown = cancellationCheckInterval
        while let line = first?.trimmingCharacters(in: .whitespaces),
              line.isEmpty || line.hasPrefix("#")
        {
            try checkCancellation(isCancelled, countdown: &cancellationCountdown)
            removeFirst()
        }
    }

    mutating func readCommand(isCancelled: CancellationHandler) throws -> OBJCommand? {
        var cancellationCountdown = cancellationCheckInterval
        while true {
            try checkCancellation(isCancelled, countdown: &cancellationCountdown)
            try skipBlankLinesAndComments(isCancelled: isCancelled)
            guard let line = popFirst() else { return nil }

            var parts = ArraySlice(
                line.prefix { $0 != "#" }.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
            )

            func readIndex() -> OBJVertex? {
                guard let part = parts.popFirst() else {
                    return nil
                }
                let indexParts = part.components(separatedBy: "/")
                func index(at position: Int) -> Int {
                    indexParts.indices.contains(position) ? Int(indexParts[position]) ?? 0 : 0
                }
                return (index(at: 0), index(at: 1), index(at: 2))
            }

            func readFace() throws -> [OBJVertex] {
                var indices = [OBJVertex]()
                while let index = readIndex() {
                    try checkCancellation(isCancelled, countdown: &cancellationCountdown)
                    indices.append(index)
                }
                return indices
            }

            switch parts.popFirst()?.lowercased() {
            case let command? where ["v", "vn", "vt"].contains(command):
                let values = parts.compactMap(Double.init)
                guard values.count == parts.count, values.allSatisfy(\.isFinite) else { return .invalid }
                if command == "vt" {
                    guard (1 ... 3).contains(values.count) else { return .invalid }
                    return .texcoord(Vector(values))
                }
                if command == "vn" {
                    guard values.count == 3 else { return .invalid }
                    return .normal(Vector(values))
                }
                guard [3, 4, 6, 7].contains(values.count) else { return .invalid }
                // A fourth component is the vertex weight. Six or seven components include RGB or RGBA.
                let color = (6 ... 7).contains(values.count) ? Color(values.dropFirst(3)) : nil
                return .vertex(Vertex(Vector(values), color: color))
            case "f":
                return try .face(readFace())
            default:
                continue
            }
        }
    }
}
