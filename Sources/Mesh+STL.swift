//
//  Mesh+STL.swift
//  Euclid
//
//  Created by Nick Lockwood on 14/04/2023.
//  Copyright © 2023 Nick Lockwood. All rights reserved.
//

import Foundation

private let headerSize = 80
private let triangleSize = 50

// MARK: Export

/// Configuration options for text/ASCII STL export.
public struct STLTextOptions: Sendable {
    /// The name to be embedded in the file.
    public var name: String
    /// A whitespace string to use as the indent value.
    public var indent: String
    /// Should normal values be zeroed out?
    public var zeroNormals: Bool

    public init(
        name: String = "",
        indent: String = "\t",
        zeroNormals: Bool = false
    ) {
        self.name = name
        self.indent = indent
        self.zeroNormals = zeroNormals
    }
}

/// Configuration options for binary STL export.
public struct STLBinaryOptions: Sendable {
    /// Data to use for file header.
    /// - Note: Data will be padded to 80 bytes. If more than 80 bytes are provided, data will be truncated.
    public var header: Data
    /// Should normal values be zeroed out?
    public var zeroNormals: Bool
    /// A closure that maps each polygon's material to an STL facet color.
    public var colorLookup: Mesh.STLColorProvider

    public init(
        header: Data = .init(),
        zeroNormals: Bool = false,
        colorLookup: Mesh.STLColorProvider? = nil
    ) {
        self.header = header
        self.zeroNormals = zeroNormals
        self.colorLookup = colorLookup ?? defaultColorMapping
    }
}

/// Configuration for exported STL file.
public enum STLFormat: Sendable {
    /// Export in ASCII format.
    case text(STLTextOptions)
    /// Export in binary format.
    case binary(STLBinaryOptions)
}

public extension Mesh {
    /// Return ASCII STL string data for the mesh.
    func stlString(name: String = "") -> String {
        stlString(options: .init(name: name))
    }

    /// Return ASCII STL string data for the mesh.
    func stlString(options: STLTextOptions) -> String {
        try! stlString(options: options, isCancelled: { false })
    }

    /// Returns ASCII STL data, throwing `CancellationError` when cancelled.
    func stlString(name: String = "", isCancelled: CancellationHandler) throws -> String {
        try stlString(options: .init(name: name), isCancelled: isCancelled)
    }

    /// Returns ASCII STL data, throwing `CancellationError` when cancelled.
    func stlString(options: STLTextOptions, isCancelled: CancellationHandler) throws -> String {
        var cancellationCountdown = cancellationCheckInterval
        try checkCancellation(isCancelled)
        let triangles = triangulate(isCancelled: isCancelled).polygons
        let strings = try triangles.map { polygon in
            try checkCancellation(isCancelled, countdown: &cancellationCountdown)
            return polygon.stlString(options: options)
        }
        try checkCancellation(isCancelled)
        return """
        solid \(options.name)
        \(strings.joined(separator: "\n"))
        endsolid \(options.name)
        """
    }

    /// A closure that maps a Euclid material to an STL facet color.
    /// - Parameter m: A Euclid material to convert, or `nil` for the default material.
    /// - Returns: A Euclid `Color` value.
    typealias STLColorProvider = @Sendable (_ m: Material?) -> Color?

    /// Return binary STL data for the mesh.
    /// - Parameter colorLookup: A closure to map Euclid materials to STL facet colors. Use `nil` for default mapping.
    /// - Returns: A Euclid `Color` value.
    func stlData(colorLookup: STLColorProvider? = nil) -> Data {
        stlData(options: .init(colorLookup: colorLookup))
    }

    /// Return binary STL data for the mesh.
    /// - Parameter options: The output ooptions for the STL file
    /// - Returns: The encoded STL data.
    /// - Note: Facet RGB components are clamped to 0...1 and quantized to 5 bits using the VisCAM/SolidView
    ///   convention, without gamma conversion. STL color extensions do not declare a color space.
    ///   Use `colorLookup` to convert components when the destination requires another convention.
    func stlData(options: STLBinaryOptions) -> Data {
        try! stlData(options: options, isCancelled: { false })
    }

    /// Returns binary STL data, throwing `CancellationError` when cancelled.
    func stlData(colorLookup: STLColorProvider? = nil, isCancelled: CancellationHandler) throws -> Data {
        try stlData(options: .init(colorLookup: colorLookup), isCancelled: isCancelled)
    }

    /// Returns binary STL data, throwing `CancellationError` when cancelled.
    func stlData(options: STLBinaryOptions, isCancelled: CancellationHandler) throws -> Data {
        var cancellationCountdown = cancellationCheckInterval
        try checkCancellation(isCancelled)
        let triangles = triangulate(isCancelled: isCancelled).polygons
        try checkCancellation(isCancelled)
        guard let count = UInt32(exactly: triangles.count),
              triangles.count <= (Int.max - headerSize - 4) / triangleSize
        else { throw IOError("Too many triangles for binary STL") }
        let bufferSize = headerSize + 4 + triangles.count * triangleSize
        let buffer = Buffer(capacity: bufferSize)
        options.header.copyBytes(to: buffer.buffer, count: min(options.header.count, 80))
        buffer.count = headerSize
        buffer.append(count)
        for triangle in triangles {
            try checkCancellation(isCancelled, countdown: &cancellationCountdown)
            buffer.append(triangle, options: options)
        }
        try checkCancellation(isCancelled)
        return Data(buffer)
    }

    /// Return STL data for the mesh.
    func stlData(format: STLFormat) -> Data {
        try! stlData(format: format, isCancelled: { false })
    }

    /// Returns STL data in the selected format, throwing `CancellationError` when cancelled.
    func stlData(format: STLFormat, isCancelled: CancellationHandler) throws -> Data {
        switch format {
        case let .binary(options):
            try stlData(options: options, isCancelled: isCancelled)
        case let .text(options):
            try Data(stlString(options: options, isCancelled: isCancelled).utf8)
        }
    }
}

private extension Polygon {
    func stlString(options: STLTextOptions) -> String {
        """
        facet normal \((options.zeroNormals ? .zero : plane.normal).stlString)
        \(options.indent)outer loop
        \(vertices.map {
            "\(options.indent)\(options.indent)vertex \($0.position.stlString)"
        }.joined(separator: "\n"))
        \(options.indent)endloop
        endfacet
        """
    }
}

private extension Vector {
    var stlString: String {
        "\(x.compactString) \(y.compactString) \(z.compactString)"
    }
}

private extension Buffer {
    func append(_ vector: Vector) {
        append(Float(vector.x))
        append(Float(vector.y))
        append(Float(vector.z))
    }

    func append(_ color: Color) {
        let red = UInt16(round(color.red.clamped(to: 0 ... 1) * 31))
        let green = UInt16(round(color.green.clamped(to: 0 ... 1) * 31))
        let blue = UInt16(round(color.blue.clamped(to: 0 ... 1) * 31))
        append(0x8000 | red << 10 | green << 5 | blue)
    }

    func append(_ polygon: Polygon, options: STLBinaryOptions) {
        append(options.zeroNormals ? .zero : polygon.plane.normal)
        polygon.vertices.forEach { append($0.position) }
        if let color = options.colorLookup(polygon.material) {
            append(color)
        } else {
            count += 2
        }
    }
}

#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

#if canImport(ModelIO)
import ModelIO
#endif

#if canImport(SceneKit)
import SceneKit
#endif

@Sendable
func defaultColorMapping(_ material: Polygon.Material?) -> Color? {
    if let color = material as? Color {
        return color
    }
    #if canImport(AppKit) || canImport(UIKit)
    if let cfType = material as? CFTypeRef, CFGetTypeID(cfType) == CGColor.typeID {
        return Color(material as! CGColor)
    } else if let color = material as? OSColor {
        return Color(color)
    }
    #endif
    #if canImport(ModelIO)
    if let mdlMaterial = material as? MDLMaterial,
       let color = mdlMaterial.property(with: .baseColor).flatMap({ Color($0) })
    {
        let opacity = mdlMaterial.property(with: .opacity)
        let alpha = opacity?.type == .float ? Double(opacity?.floatValue ?? 1) : 1
        return color.withAlphaComponent(color.alpha * alpha)
    }
    #endif
    #if canImport(SceneKit)
    if let scnMaterial = material as? SCNMaterial {
        return defaultColorMapping(scnMaterial.diffuse.contents as? AnyHashable)
    }
    #endif
    return nil
}

// MARK: Import

public extension Mesh {
    /// Create a mesh from an STL string.
    /// - Parameters:
    ///   - stlString: ASCII STL string data.
    ///   - options: The import options.
    init?(stlString: String, options: ImportOptions = .init()) {
        try? self.init(stlString: stlString, options: options, isCancelled: { false })
    }

    /// Creates a mesh from STL text, throwing `CancellationError` if the callback returns `true`.
    init?(
        stlString: String,
        options: ImportOptions = .init(),
        isCancelled: CancellationHandler
    ) throws {
        try checkCancellation(isCancelled)
        var lines = StringLines(stlString)
        guard let mesh = try lines.readSolids(isCancelled: isCancelled) else {
            return nil
        }
        self = (options.repairWinding ?? true) ? mesh.withConsistentWinding(isCancelled: isCancelled) : mesh
        try checkCancellation(isCancelled)
    }

    /// A closure that maps an STL facet color to a Euclid material.
    /// - Parameter c: A Euclid `Color` to convert, or `nil` for the default color.
    /// - Returns: A Euclid `Material` value, or `nil` for the default material.
    typealias STLMaterialProvider = @Sendable (_ c: Color?) -> Material?

    /// Create a mesh from STL data.
    /// - Parameters:
    ///   - stlData: binary or ASCII STL file data
    ///   - options: The import options.
    ///   - materialLookup: A closure to map STL facet colors to Euclid materials. Use `nil` for default mapping.
    /// - Note: Binary facet and header color components are normalized without gamma conversion.
    ///   STL color extensions do not declare a color space. Colors use Euclid's sRGB convention
    ///   unless `materialLookup` supplies a source-specific conversion.
    init?(
        stlData: Data,
        options: ImportOptions = .init(),
        materialLookup: STLMaterialProvider? = nil
    ) {
        try? self.init(
            stlData: stlData,
            options: options,
            materialLookup: materialLookup,
            isCancelled: { false }
        )
    }

    /// Creates a mesh from STL data, throwing `CancellationError` when cancelled.
    init?(
        stlData: Data,
        options: ImportOptions = .init(),
        materialLookup: STLMaterialProvider? = nil,
        isCancelled: CancellationHandler
    ) throws {
        var cancellationCountdown = cancellationCheckInterval
        try checkCancellation(isCancelled)
        // A binary header can also start with "solid". Check the record layout first.
        var offset = headerSize
        let payloadSize = stlData.count - headerSize - 4
        guard payloadSize >= 0, payloadSize.isMultiple(of: triangleSize),
              let count = Int(exactly: stlData.withUnsafeBytes { $0.readUInt32(at: &offset) }),
              count == payloadSize / triangleSize
        else {
            guard let string = String(data: stlData, encoding: .utf8) else { return nil }
            try self.init(stlString: string, options: options, isCancelled: isCancelled)
            return
        }
        var baseColor: Color?
        let colorPrefix = "COLOR=".data(using: .utf8)!
        if let range = stlData.prefix(headerSize).range(of: colorPrefix),
           range.upperBound <= stlData.startIndex + headerSize - 4
        {
            baseColor = Color(
                red: Double(stlData[range.upperBound]) / 255,
                green: Double(stlData[range.upperBound + 1]) / 255,
                blue: Double(stlData[range.upperBound + 2]) / 255,
                alpha: Double(stlData[range.upperBound + 3]) / 255
            )
        }
        let materialLookup = materialLookup ?? { $0 }
        let triangles = try stlData.withUnsafeBytes { buffer -> [Polygon]? in
            var triangles = [Polygon]()
            for _ in 0 ..< count {
                try checkCancellation(isCancelled, countdown: &cancellationCountdown)
                let normal = buffer.readVector(at: &offset)
                let vertices = (0 ..< 3).map { _ in buffer.readVector(at: &offset) }
                guard normal.isFinite, vertices.allSatisfy(\.isFinite) else { return nil }
                let color = baseColor.map { buffer.readMaterialiseMagicsColor(at: &offset) ?? $0 } ??
                    buffer.readSolidViewColor(at: &offset)
                if let triangle = Polygon(vertices, material: materialLookup(color)) {
                    triangles.append(triangle)
                }
            }
            return triangles
        }
        guard let triangles else { return nil }
        var mesh = Mesh(triangles)
        if options.repairWinding ?? true {
            mesh = mesh.withConsistentWinding(isCancelled: isCancelled)
        }
        try checkCancellation(isCancelled)
        self = mesh
    }
}

private extension StringLines {
    mutating func readSolids(isCancelled: CancellationHandler) throws -> Mesh? {
        var countdown = cancellationCheckInterval
        func vector(_ values: ArraySlice<Substring>) -> Vector? {
            guard values.count == 3 else { return nil }
            let xyz = values.compactMap { Double($0) }
            guard xyz.count == 3, xyz.allSatisfy(\.isFinite) else { return nil }
            return Vector(xyz)
        }
        var triangles = [Polygon]()
        var insideSolid = false
        var sawSolid = false
        var vertices = [Vector]()
        while let line = popFirst() {
            try checkCancellation(isCancelled, countdown: &countdown)
            let words = line.split(whereSeparator: \.isWhitespace)
            guard let command = words.first?.lowercased() else { continue }
            if !insideSolid {
                guard command == "solid" else { return nil }
                insideSolid = true
                sawSolid = true
                continue
            }
            if command == "endsolid" {
                insideSolid = false
                continue
            }
            guard command == "facet", words.count == 5, words[1].lowercased() == "normal",
                  vector(words.dropFirst(2)) != nil,
                  try readSTLWords(isCancelled: isCancelled) == ["outer", "loop"]
            else { return nil }
            vertices.removeAll(keepingCapacity: true)
            for _ in 0 ..< 3 {
                let vertex = try readSTLWords(isCancelled: isCancelled)
                guard vertex.first == "vertex", let point = vector(vertex.dropFirst()) else { return nil }
                vertices.append(point)
            }
            guard try readSTLWords(isCancelled: isCancelled) == ["endloop"],
                  try readSTLWords(isCancelled: isCancelled) == ["endfacet"]
            else { return nil }
            if let triangle = Polygon(vertices) { triangles.append(triangle) }
        }
        return sawSolid && !insideSolid ? Mesh(triangles) : nil
    }

    mutating func readSTLWords(isCancelled: CancellationHandler) throws -> [Substring] {
        while let line = popFirst() {
            let words = line.lowercased().split(whereSeparator: \.isWhitespace)
            if !words.isEmpty { return words }
            try checkCancellation(isCancelled)
        }
        return []
    }
}

private extension UnsafeRawBufferPointer {
    func readUInt16(at offset: inout Int) -> UInt16 {
        defer { offset += 2 }
        return UInt16(littleEndian: loadUnaligned(fromByteOffset: offset, as: UInt16.self))
    }

    func readUInt32(at offset: inout Int) -> UInt32 {
        defer { offset += 4 }
        return UInt32(littleEndian: loadUnaligned(fromByteOffset: offset, as: UInt32.self))
    }

    func readFloat(at offset: inout Int) -> Float {
        defer { offset += 4 }
        return Float(bitPattern: UInt32(littleEndian: loadUnaligned(fromByteOffset: offset, as: UInt32.self)))
    }

    func readVector(at offset: inout Int) -> Vector {
        .init(
            Double(readFloat(at: &offset)),
            Double(readFloat(at: &offset)),
            Double(readFloat(at: &offset))
        )
    }

    func readSolidViewColor(at offset: inout Int) -> Color? {
        let color = readUInt16(at: &offset)
        guard color & 0x8000 > 0 else {
            return nil
        }
        let blue = Double(color & 31) / 31
        let green = Double((color & (31 << 5)) >> 5) / 31
        let red = Double((color & (31 << 10)) >> 10) / 31
        return .init(red: red, green: green, blue: blue)
    }

    func readMaterialiseMagicsColor(at offset: inout Int) -> Color? {
        let color = readUInt16(at: &offset)
        guard color & 0x8000 == 0 else {
            return nil
        }
        let red = Double(color & 31) / 31
        let green = Double((color & (31 << 5)) >> 5) / 31
        let blue = Double((color & (31 << 10)) >> 10) / 31
        return .init(red: red, green: green, blue: blue)
    }
}
