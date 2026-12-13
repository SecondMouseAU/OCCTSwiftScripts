// MeasureDistance: minimum distance / contacts between two BREPs (or a
// BREP and a point).
//
// Part of the OCCTMCP-driver introspection batch (OCCTSwiftScripts#18).
// Pure read: input BREP(s) -> JSON envelope on stdout.
//
// Wraps Shape.allDistanceSolutions(to:maxSolutions:) for the multi-contact
// case and Shape.minDistance(to:) for the simple single-distance case.
//
// Two input modes:
//   1. Flag form:
//      occtkit measure-distance <a.brep> <b.brep>
//          [--from-ref <ref>] [--to-ref <ref>] [--compute-contacts]
//
//      Refs (any other ref, or an index out of range, is an error):
//        - omitted               -> whole shape
//        - "point:x,y,z"         -> a point in space (synthesised as a vertex)
//        - "face[N]", "edge[N]", "vertex[N]"
//                                -> that sub-shape, under query-topology's id
//
//   2. JSON form:
//      { "a": "...", "b": "...", "fromRef": "...", "toRef": "...",
//        "computeContacts": true }

import Foundation
import OCCTSwift
import ScriptHarness

enum MeasureDistanceCommand: Subcommand {
    static let name = "measure-distance"
    static let summary = "Minimum distance and contacts between two BREPs (or a BREP and a point)"
    static let usage = """
        Usage:
          measure-distance <a.brep> <b.brep>
              [--from-ref <ref>] [--to-ref <ref>] [--compute-contacts]
          measure-distance <request.json>     (JSON request from file)
          measure-distance                    (JSON request from stdin)

        Refs (--from-ref applies to <a.brep>, --to-ref to <b.brep>; omit for the whole shape):
          face[N], edge[N], vertex[N]   that sub-shape; N is the id query-topology emits
          point:x,y,z                   a point in space, used instead of that BREP
        Any other ref, a repeated ref flag, an index the shape does not have, or a key the JSON
        request does not define is an error.

        isParallel is reported only when each end is a single face on an analytic plane (a face[N]
        ref or a BREP that is one face): true if the normals are parallel or antiparallel within
        1e-4 rad, so coplanar faces count. The key is absent otherwise, including for a flat face
        stored as a B-spline.
        """

    private struct Request {
        var a: String
        var b: String
        var fromRef: String?
        var toRef: String?
        var computeContacts: Bool
    }

    private struct JSONRequest: Decodable {
        let a: String
        let b: String
        let fromRef: String?
        let toRef: String?
        let computeContacts: Bool?

        enum CodingKeys: String, CodingKey { case a, b, fromRef, toRef, computeContacts }
    }

    struct Response: Encodable {
        let minDistance: Double
        /// Nil, which omits the key, unless each end is a single face on an analytic plane.
        let isParallel: Bool?
        let contacts: [Contact]

        struct Contact: Encodable {
            let fromPoint: [Double]
            let toPoint: [Double]
            let distance: Double
        }
    }

    static func run(args: [String]) throws -> Int32 {
        let req = try parseRequest(args: args)
        let aShape = try resolveShape(brepPath: req.a, ref: req.fromRef, label: "from")
        let bShape = try resolveShape(brepPath: req.b, ref: req.toRef, label: "to")

        guard let solutions = aShape.allDistanceSolutions(to: bShape, maxSolutions: 32) else {
            throw ScriptError.message("Distance computation failed")
        }
        let minDistance = solutions.map { $0.distance }.min() ?? 0

        let contacts =
            req.computeContacts
            ? solutions.map { sol in
                Response.Contact(
                    fromPoint: [sol.point1.x, sol.point1.y, sol.point1.z],
                    toPoint: [sol.point2.x, sol.point2.y, sol.point2.z],
                    distance: sol.distance
                )
            } : []

        try GraphIO.emitJSON(
            Response(
                minDistance: minDistance,
                isParallel: planarFacesAreParallel(aShape, bShape),
                contacts: contacts
            ))
        return 0
    }

    /// Whether two single faces on analytic planes are parallel, or nil for any other pair.
    private static func planarFacesAreParallel(_ a: Shape, _ b: Shape) -> Bool? {
        guard let faceA = Face(a), let faceB = Face(b),
            faceA.surfaceType == .plane, faceB.surfaceType == .plane
        else { return nil }
        return faceA.isParallel(to: faceB, toleranceRadians: 1e-4)
    }

    /// The shape one end is measured over: the whole BREP, a point, or a sub-shape.
    ///
    /// A ref that cannot be honoured throws; it never falls back to the whole BREP.
    private static func resolveShape(brepPath: String, ref: String?, label: String) throws -> Shape
    {
        guard let ref else { return try GraphIO.loadBREP(at: brepPath) }
        if ref.hasPrefix("point:") { return try pointVertex(ref, label: label) }
        let topologyRef = try TopologyRef(
            parsing: ref, option: "\(label) ref",
            forms: "'point:x,y,z', 'face[N]', 'edge[N]', or 'vertex[N]'")
        let shape = try GraphIO.loadBREP(at: brepPath)
        guard let sub = topologyRef.subShape(of: shape) else {
            let kind = topologyRef.kind
            let count = shape.subShapeCount(ofType: kind.shapeType)
            throw ScriptError.message(
                "\(label) ref '\(ref)' is out of range: '\(brepPath)' has \(count) "
                    + "\(kind.rawValue) sub-shapes, numbered from 0")
        }
        return sub
    }

    /// The vertex a `point:x,y,z` ref names.
    private static func pointVertex(_ ref: String, label: String) throws -> Shape {
        // Keep empty and unreadable fields, so that none is dropped from the count.
        let fields = ref.dropFirst("point:".count)
            .split(separator: ",", omittingEmptySubsequences: false)
        let v = fields.compactMap { Double($0) }.filter(\.isFinite)
        guard fields.count == 3, v.count == 3 else {
            throw ScriptError.message(
                "\(label) ref '\(ref)' must be 'point:x,y,z' with three finite numbers")
        }
        guard let vertex = Shape.vertex(at: SIMD3(v[0], v[1], v[2])) else {
            throw ScriptError.message("Failed to construct \(label) vertex from '\(ref)'")
        }
        return vertex
    }

    // MARK: - Request parsing

    private static func parseRequest(args: [String]) throws -> Request {
        if let first = args.first, first.hasSuffix(".json"), !first.hasPrefix("-"),
            args.count == 1 || args[1].hasPrefix("-") == false
        {
            // .json with no other positional likely means JSON file
            if args.count == 1 {
                return try decodeJSON(data: try GraphIO.readFile(first))
            }
        }
        if args.count == 1, args[0].hasSuffix(".json") {
            return try decodeJSON(data: try GraphIO.readFile(args[0]))
        }
        if args.isEmpty {
            return try decodeJSON(data: FileHandle.standardInput.readDataToEndOfFile())
        }
        // Flag form: two positionals first, then flags
        guard args.count >= 2, !args[0].hasPrefix("-"), !args[1].hasPrefix("-") else {
            throw ScriptError.message("Expected: <a.brep> <b.brep> [flags]")
        }
        var fromRef: String?
        var toRef: String?
        var computeContacts = false
        var i = 2
        while i < args.count {
            switch args[i] {
            case "--from-ref":
                i += 1
                fromRef = try refValue(args, at: i, flag: "--from-ref", earlier: fromRef)
            case "--to-ref":
                i += 1
                toRef = try refValue(args, at: i, flag: "--to-ref", earlier: toRef)
            case "--compute-contacts":
                computeContacts = true
            default:
                throw ScriptError.message("Unknown flag: \(args[i])")
            }
            i += 1
        }
        return Request(
            a: args[0], b: args[1], fromRef: fromRef, toRef: toRef,
            computeContacts: computeContacts)
    }

    /// The value of a ref flag, which may be given once: a second one would drop the first.
    private static func refValue(
        _ args: [String], at i: Int, flag: String, earlier: String?
    ) throws -> String {
        let value = try GraphIO.value(args, at: i, flag: flag)
        if let earlier {
            throw ScriptError.message("\(flag) given twice: '\(earlier)' and '\(value)'")
        }
        return value
    }

    private static func decodeJSON(data: Data) throws -> Request {
        let raw = try GraphIO.decodeJSON(JSONRequest.self, from: data)
        try rejectUnknownKeys(in: data)
        return Request(
            a: raw.a, b: raw.b, fromRef: raw.fromRef, toRef: raw.toRef,
            computeContacts: raw.computeContacts ?? false)
    }

    /// `Decodable` skips a key it does not know, which would drop a misspelled `fromRef`.
    private static func rejectUnknownKeys(in data: Data) throws {
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let unknown = (object ?? [:]).keys
            .filter { JSONRequest.CodingKeys(stringValue: $0) == nil }
            .sorted()
        guard unknown.isEmpty else {
            throw ScriptError.message(
                "Unknown key in request: '\(unknown.joined(separator: "', '"))'")
        }
    }
}
