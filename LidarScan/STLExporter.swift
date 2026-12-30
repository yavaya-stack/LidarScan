import Foundation
import ModelIO
import simd

/// Schreibt alle Meshes einer USDZ als binäres STL in Millimetern, Z nach oben (Slicer-üblich).
enum STLExporter {
    enum ExportError: LocalizedError {
        case empty
        var errorDescription: String? { "Das Modell enthält keine Dreiecke." }
    }

    /// realExtent: größte Kantenlänge in Metern laut RealityKit. Damit wird die Einheit der Datei ausgeglichen.
    static func export(usdz: URL, to target: URL, realExtent: Float) throws {
        let asset = MDLAsset(url: usdz)
        var points: [SIMD3<Float>] = []   // je 3 Punkte = 1 Dreieck
        for case let mesh as MDLMesh in asset.childObjects(of: MDLMesh.self) {
            append(mesh, to: &points)
        }
        guard let first = points.first else { throw ExportError.empty }

        var low = first, high = first
        for p in points { low = simd_min(low, p); high = simd_max(high, p) }
        let fileExtent = (high - low).max()
        guard fileExtent > 0, realExtent > 0 else { throw ExportError.empty }
        let scale = realExtent / fileExtent * 1000

        let out = points.map { p -> SIMD3<Float> in
            let q = (p - low) * scale
            return SIMD3(q.x, -q.z, q.y)
        }

        let count = out.count / 3
        var data = Data(count: 80)
        data.reserveCapacity(84 + count * 50)
        withUnsafeBytes(of: UInt32(count).littleEndian) { data.append(contentsOf: $0) }
        for i in 0..<count {
            let a = out[i * 3], b = out[i * 3 + 1], c = out[i * 3 + 2]
            let n = simd_cross(b - a, c - a)
            let length = simd_length(n)
            let normal = length > 0 ? n / length : SIMD3<Float>(repeating: 0)
            for v in [normal, a, b, c] {
                for f in [v.x, v.y, v.z] {
                    withUnsafeBytes(of: f.bitPattern.littleEndian) { data.append(contentsOf: $0) }
                }
            }
            data.append(contentsOf: [0, 0])
        }
        try data.write(to: target, options: .atomic)
    }

    private static func append(_ mesh: MDLMesh, to points: inout [SIMD3<Float>]) {
        guard let attribute = mesh.vertexAttributeData(
            forAttributeNamed: MDLVertexAttributePosition, as: .float3) else { return }
        let matrix = MDLTransform.globalTransform(with: mesh, atTime: 0)
        let mirrored = simd_determinant(matrix) < 0

        let vertices = (0..<mesh.vertexCount).map { i -> SIMD3<Float> in
            let p = attribute.dataStart.advanced(by: i * attribute.stride)
            let x = p.loadUnaligned(fromByteOffset: 0, as: Float.self)
            let y = p.loadUnaligned(fromByteOffset: 4, as: Float.self)
            let z = p.loadUnaligned(fromByteOffset: 8, as: Float.self)
            let w = matrix * SIMD4<Float>(x, y, z, 1)
            return SIMD3(w.x, w.y, w.z)
        }

        func triangle(_ a: Int, _ b: Int, _ c: Int) {
            guard max(a, b, c) < vertices.count else { return }
            points.append(vertices[a])
            points.append(vertices[mirrored ? c : b])
            points.append(vertices[mirrored ? b : c])
        }

        for case let submesh as MDLSubmesh in mesh.submeshes ?? [] {
            let buffer = submesh.indexBuffer(asIndexType: .uInt32)
            let map = buffer.map()
            let idx = (0..<submesh.indexCount).map {
                Int(map.bytes.loadUnaligned(fromByteOffset: $0 * 4, as: UInt32.self))
            }
            func polygon(_ start: Int, _ n: Int) {
                guard n >= 3, start + n <= idx.count else { return }
                for k in 1..<(n - 1) { triangle(idx[start], idx[start + k], idx[start + k + 1]) }
            }
            switch submesh.geometryType {
            case .triangles:
                for s in stride(from: 0, to: idx.count, by: 3) { polygon(s, 3) }
            case .quads:
                for s in stride(from: 0, to: idx.count, by: 4) { polygon(s, 4) }
            case .triangleStrips where idx.count >= 3:
                for i in 0..<(idx.count - 2) {
                    if i % 2 == 0 { triangle(idx[i], idx[i + 1], idx[i + 2]) }
                    else { triangle(idx[i + 1], idx[i], idx[i + 2]) }
                }
            case .variableTopology:
                guard let topology = submesh.topology, let faces = topology.faceTopology else { continue }
                let faceMap = faces.map()
                var start = 0
                for f in 0..<topology.faceCount {
                    let n = Int(faceMap.bytes.load(fromByteOffset: f, as: UInt8.self))
                    polygon(start, n)
                    start += n
                }
            default:
                continue
            }
        }
    }
}
