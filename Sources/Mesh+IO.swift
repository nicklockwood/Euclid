//
//  Mesh+IO.swift
//  Euclid
//
//  Created by Nick Lockwood on 26/01/2024.
//  Copyright © 2024 Nick Lockwood. All rights reserved.
//

import Foundation

#if canImport(ModelIO)
import ModelIO
#endif

#if canImport(SceneKit)
import SceneKit
#endif

public extension Mesh {
    /// Configuration options for mesh import.
    struct ImportOptions: Sendable {
        /// Should face winding be repaired after loading? Use `nil` for format-specific default.
        public var repairWinding: Bool?

        public init(repairWinding: Bool? = nil) {
            self.repairWinding = repairWinding
        }
    }

    /// Input/output error.
    struct IOError: Error, CustomNSError {
        let message: String

        init(_ message: String) {
            self.message = message
        }

        public var errorUserInfo: [String: Any] {
            [NSLocalizedDescriptionKey: message]
        }
    }

    /// Loads a mesh from a file, with optional material mapping.
    ///
    /// Uses native readers for STL, OFF and ASCII PLY, then prefers SceneKit for other formats.
    /// Falls back to Model I/O if SceneKit is unavailable or cannot load the file.
    /// - Parameters:
    ///   - url: The `URL` of the file to be loaded.
    ///   - options: The import options.
    ///   - isCancelled: Return `true` to stop with `CancellationError`.
    ///   - materialLookup: Maps format-specific materials to Euclid materials. Platform loaders supply
    ///     `MDLMaterial` or `SCNMaterial`; native readers may supply colors. If omitted, materials are retained.
    init(
        url: URL,
        options: ImportOptions = .init(),
        isCancelled: @escaping CancellationHandler = { false },
        materialLookup: (@Sendable (AnyHashable?) -> Material?)? = nil
    ) throws {
        try checkCancellation(isCancelled)
        switch url.pathExtension.lowercased() {
        case "stl", "stla":
            let data = try Data(contentsOf: url)
            guard let mesh = try Mesh(
                stlData: data,
                options: options,
                materialLookup: materialLookup,
                isCancelled: isCancelled
            ) else {
                throw IOError("Invalid STL file")
            }
            self = mesh
        case "off", "coff":
            let string = try String(contentsOf: url)
            guard let mesh = try Mesh(
                offString: string,
                options: options,
                materialLookup: materialLookup,
                isCancelled: isCancelled
            ) else {
                throw IOError("Invalid OFF file")
            }
            self = mesh
        case "ply":
            let data = try Data(contentsOf: url)
            if let string = String(data: data, encoding: .utf8),
               let mesh = try Mesh(plyString: string, options: options, isCancelled: isCancelled)
            {
                self = mesh
                try checkCancellation(isCancelled)
                return
            }
            #if canImport(ModelIO)
            // Retain the platform loader for binary PLY and other supported variants.
            fallthrough
            #else
            throw IOError("Invalid or unsupported PLY file")
            #endif
        case "obj":
            #if canImport(ModelIO)
            // Platform loaders support material libraries.
            fallthrough
            #else
            let string = try String(contentsOf: url)
            guard let mesh = try Mesh(objString: string, options: options, isCancelled: isCancelled) else {
                throw IOError("Invalid OBJ file")
            }
            self = mesh
            #endif
        default:
            if !FileManager.default.isReadableFile(atPath: url.path) {
                _ = try Data(contentsOf: url) // Will throw error if unreachable
            }
            var sceneKitError: Error?
            #if canImport(SceneKit)
            do {
                let sceneOptions: [SCNSceneSource.LoadingOption: Any] = [
                    .checkConsistency: true,
                    .flattenScene: true,
                    .createNormalsIfAbsent: true,
                    .convertToYUp: true,
                    .preserveOriginalTopology: true,
                ]
                guard let source = SCNSceneSource(url: url, options: sceneOptions) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let importedScene = try source.scene(options: sceneOptions, isCancelled: isCancelled)
                if url.pathExtension.lowercased() == "obj" {
                    try importedScene.restoreOBJOpacityMaps(from: url, isCancelled: isCancelled)
                }
                try self.init(
                    importedScene.rootNode,
                    linearColors: !["ply", "obj"].contains(url.pathExtension.lowercased()),
                    materialLookup: materialLookup,
                    isCancelled: isCancelled
                )
                if options.repairWinding == true {
                    self = withConsistentWinding(isCancelled: isCancelled)
                }
                try checkCancellation(isCancelled)
                return
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                sceneKitError = error
            }
            #endif
            #if canImport(ModelIO)
            if MDLAsset.canImportFileExtension(url.pathExtension.lowercased()) {
                self = try Mesh(
                    modelIOURL: url,
                    options: options,
                    isCancelled: isCancelled,
                    materialLookup: materialLookup
                )
                try checkCancellation(isCancelled)
                return
            }
            #endif
            try sceneKitError.map { throw $0 }
            throw IOError("Unsupported mesh file format '\(url.pathExtension)'")
        }
    }

    /// Saves a mesh to a file, with optional material mapping.
    ///
    /// Uses native writers for STL, OFF and ASCII PLY, then prefers SceneKit for other formats.
    /// Falls back to Model I/O if SceneKit is unavailable or cannot export the file.
    /// Platform exports accept `MDLMaterial`, `SCNMaterial`, color and image materials.
    /// Format capabilities vary;
    /// not all exporters preserve vertex colors, alpha or textures.
    /// - Parameters:
    ///   - url: The `URL` of the file to be written.
    ///   - isCancelled: Return `true` to stop with `CancellationError`.
    ///   - materialLookup: A closure to map Euclid materials to format-appropriate materials. Use `nil` for default
    ///     mapping.
    func write(
        to url: URL,
        isCancelled: @escaping CancellationHandler = { false },
        materialLookup: (@Sendable (Material?) -> AnyHashable?)? = nil
    ) throws {
        try checkCancellation(isCancelled)
        let manager = FileManager.default
        let directory = try manager.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: url, create: true
        )
        defer { try? manager.removeItem(at: directory) }
        let output = directory.appendingPathComponent(url.lastPathComponent)
        try writeFile(to: output, isCancelled: isCancelled, materialLookup: materialLookup)
        try checkCancellation(isCancelled)
        try publishMesh(output, to: url, isCancelled: isCancelled)
    }

    private func writeFile(
        to url: URL,
        isCancelled: @escaping CancellationHandler,
        materialLookup: (@Sendable (Material?) -> AnyHashable?)?
    ) throws {
        switch url.pathExtension.lowercased() {
        case "stl":
            let colorLookup = materialLookup.map { lookup in
                { @Sendable in defaultColorMapping(lookup($0)) }
            }
            let data = try stlData(colorLookup: colorLookup, isCancelled: isCancelled)
            #if os(WASI)
            try data.write(to: url)
            #else
            try data.write(to: url, options: .atomic)
            #endif
        case "stla":
            let string = try stlString(name: "", isCancelled: isCancelled)
            try string.write(to: url, atomically: true, encoding: .utf8)
        case "off", "coff":
            let colorLookup = materialLookup.map { lookup in
                { @Sendable in defaultColorMapping(lookup($0)) }
            }
            let string = try url.pathExtension.lowercased() == "coff" ?
                coffString(colorLookup: colorLookup, isCancelled: isCancelled) :
                offString(colorLookup: colorLookup, isCancelled: isCancelled)
            try string.write(to: url, atomically: true, encoding: .utf8)
        case "ply":
            let colorLookup = materialLookup.map { lookup in
                { @Sendable in defaultColorMapping(lookup($0)) }
            }
            let string = try plyString(colorLookup: colorLookup, isCancelled: isCancelled)
            try string.write(to: url, atomically: true, encoding: .utf8)
        case "obj":
            #if canImport(ModelIO)
            fallthrough
            #else
            let string = try objString(isCancelled: isCancelled)
            try string.write(to: url, atomically: true, encoding: .utf8)
            #endif
        default:
            #if canImport(SceneKit) && !os(watchOS)
            if ["scn", "scnz", "dae"].contains(url.pathExtension.lowercased()) {
                let scene = SCNScene()
                let lookup = materialLookup.map { lookup in { defaultMaterialLookup(lookup($0)) } }
                try scene.rootNode.addChildNode(SCNNode(geometry: SCNGeometry(
                    polygons: self,
                    materialLookup: lookup,
                    isCancelled: isCancelled
                )))
                if try scene.write(to: url, isCancelled: isCancelled) { return }
            }
            #endif
            #if canImport(ModelIO)
            let isUSD = ["usd", "usda", "usdc", "usdz"].contains(url.pathExtension.lowercased())
            let canExport = MDLAsset.canExportFileExtension(url.pathExtension.lowercased())
            #if !canImport(SceneKit) || os(watchOS)
            guard canExport else { throw IOError("Unsupported mesh file format '\(url.pathExtension)'") }
            #endif
            do {
                let colorEncoding = ModelIOColorEncoding(fileExtension: url.pathExtension)
                let linearColors = colorEncoding?.isLinear ?? true
                let names = Dictionary(uniqueKeysWithValues: materials.enumerated().map {
                    ($1, "material_\($0)")
                })
                let mappedMaterial: MDLAsset.MDLMaterialProvider = { material in
                    try checkCancellation(isCancelled)
                    let mapped: AnyHashable? = if let materialLookup {
                        materialLookup(material)
                    } else {
                        material
                    }
                    return try defaultMDLMaterialLookup(
                        mapped,
                        name: names[material] ?? "material",
                        linearColors: linearColors
                    )
                }
                let asset: MDLAsset
                if isUSD, materials.count > 1 {
                    // Model I/O's USD writer loses per-submesh bindings. Give each material its own mesh.
                    // Build separate vertex buffers so unused vertices are not duplicated across groups.
                    asset = MDLAsset()
                    let groups = polygonsByMaterial
                    for (index, material) in materials.enumerated() {
                        let part = try MDLAsset(
                            Mesh(groups[material] ?? []), linearColors: linearColors, isCancelled: isCancelled,
                            materialLookup: mappedMaterial
                        )
                        for objectIndex in 0 ..< part.count {
                            let object = part.object(at: objectIndex)
                            object.name = "mesh_\(index)"
                            asset.add(object)
                        }
                    }
                } else {
                    asset = try MDLAsset(
                        self,
                        linearColors: linearColors,
                        isCancelled: isCancelled,
                        materialLookup: mappedMaterial
                    )
                }
                if let colorEncoding {
                    for case let mesh as MDLMesh in asset.childObjects(of: MDLMesh.self) {
                        for case let submesh as MDLSubmesh in mesh.submeshes ?? [] {
                            submesh.material = submesh.material?.forExport(linearColors: colorEncoding.isLinear)
                        }
                    }
                }
                #if canImport(SceneKit) && !os(watchOS)
                do {
                    // Use the material bridge to preserve texture bytes and opacity, then prefer SceneKit's writer.
                    let scene = SCNScene()
                    var objMaterials = [String: MDLMaterial]()
                    for index in 0 ..< asset.count {
                        let object = asset.object(at: index)
                        let node = SCNNode(mdlObject: object)
                        if let mesh = object as? MDLMesh, let geometry = node.geometry,
                           let submeshes = mesh.submeshes as? [MDLSubmesh]
                        {
                            for (material, submesh) in zip(geometry.materials, submeshes) {
                                if url.pathExtension.lowercased() == "obj", let source = submesh.material {
                                    let name = "material_\(objMaterials.count)"
                                    material.name = name
                                    objMaterials[name] = source
                                }
                                for (property, semantic) in [
                                    (material.diffuse, MDLMaterialSemantic.baseColor),
                                    (material.emission, .emission), (material.specular, .specular),
                                ] {
                                    // Avoid the bridge's shading-model conversion of numeric RGB.
                                    if let source = submesh.material?.property(with: semantic),
                                       let color = Color(source, linearColors: false)
                                    {
                                        property.contents = CGColor(
                                            srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha
                                        )
                                    }
                                }
                            }
                        }
                        scene.rootNode.addChildNode(node)
                    }
                    if try scene.write(to: url, isCancelled: isCancelled) {
                        if !objMaterials.isEmpty { try restoreExportedOBJMaterials(
                            at: url,
                            materials: objMaterials,
                            isCancelled: isCancelled
                        ) }
                        try checkCancellation(isCancelled)
                        return
                    }
                }
                #endif
                guard canExport else { throw IOError("Failed to export '\(url.pathExtension)' file") }
                try checkCancellation(isCancelled)
                try asset.export(to: url)
                try checkCancellation(isCancelled)
                try checkCancellation(isCancelled)
            }
            #else
            throw IOError("Unsupported mesh file format '\(url.pathExtension)'")
            #endif
        }
    }
}

// Validate the whole export before touching the destination. Publish the model last.
func publishMesh(_ file: URL, to destination: URL, isCancelled: CancellationHandler) throws {
    let manager = FileManager.default
    let directory = file.deletingLastPathComponent()
    let parent = destination.deletingLastPathComponent()
    var files = [(source: URL, target: URL, exists: Bool)]()
    var folders = [URL]()
    func prepare(_ source: URL, _ target: URL) throws {
        try checkCancellation(isCancelled)
        let attributes = try manager.attributesOfItem(atPath: source.path)
        let type = attributes[.type] as? FileAttributeType
        let existing = try? manager.attributesOfItem(atPath: target.path)
        if let existing, existing[.type] as? FileAttributeType != type {
            throw CocoaError(.fileWriteFileExists, userInfo: [NSURLErrorKey: target])
        }
        if type == .typeDirectory, source != file {
            if existing == nil { folders.append(target) }
            for child in try manager.contentsOfDirectory(at: source, includingPropertiesForKeys: nil) {
                try prepare(child, target.appendingPathComponent(child.lastPathComponent))
            }
        } else {
            guard type == .typeRegular, let size = attributes[.size] as? Int, size > 0 else {
                throw Mesh.IOError("Empty or invalid mesh export")
            }
            files.append((source, target, existing != nil))
        }
    }
    for child in try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        where child.lastPathComponent != file.lastPathComponent
    {
        try prepare(child, parent.appendingPathComponent(child.lastPathComponent))
    }
    try prepare(file, destination)
    func replace(_ target: URL, with source: URL) throws {
        #if os(Linux)
        // Foundation's replaceItemAt can remove the destination and then fail on Linux.
        if rename(source.path, target.path) != 0 {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        #else
        _ = try manager.replaceItemAt(target, withItemAt: source)
        #endif
    }
    var created = [URL]()
    var published = [(target: URL, backup: URL?)]()
    do {
        for folder in folders {
            try manager.createDirectory(at: folder, withIntermediateDirectories: false)
            created.append(folder)
        }
        for (source, target, exists) in files {
            try checkCancellation(isCancelled)
            var backup: URL?
            if exists {
                if source != file {
                    let copy = directory.appendingPathComponent(UUID().uuidString)
                    try manager.copyItem(at: target, to: copy)
                    backup = copy
                }
                try replace(target, with: source)
            } else {
                try manager.moveItem(at: source, to: target)
            }
            published.append((target, backup))
        }
    } catch {
        for (target, backup) in published.reversed() {
            if let backup {
                try? replace(target, with: backup)
            } else {
                try? manager.removeItem(at: target)
            }
        }
        for folder in created.reversed() where (try? manager.contentsOfDirectory(atPath: folder.path).isEmpty) == true {
            try? manager.removeItem(at: folder)
        }
        throw error
    }
}
