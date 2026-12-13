// MeasureDistanceRefTests.swift
// OcctkitCommandTests
//
// `measure-distance` refs (#157): `face[N]` / `edge[N]` / `vertex[N]` address what
// `query-topology` reports under that id, and a ref that cannot be honoured is an error.

import Foundation
import OCCTSwift
import ScriptHarness
import Testing
import simd

@testable import occtkit

@Suite("occtkit measure-distance refs", .serialized)
struct MeasureDistanceRefTests {

    /// The message `verb` throws, or nil if it did not throw.
    private func failure(_ verb: any Subcommand.Type, _ args: [String]) -> String? {
        do {
            _ = try VerbHarness.captureStdout { try verb.run(args: args) }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    // MARK: index space

    /// One entity kind of one shape.
    ///
    /// On the box, edges taken in another order (occurrence or BRepGraph) and vertices in
    /// BRepGraph order give other distances. Its faces, and its vertices walked face by face, come
    /// in the same order either way. The split box, whose cut face belongs to both halves,
    /// separates those.
    struct IndexCase: Sendable, CustomTestStringConvertible {
        let split: Bool
        let entity: String
        let count: Int

        var testDescription: String { "\(split ? "split box" : "box") \(entity)s" }

        static let all = [
            IndexCase(split: false, entity: "face", count: 6),
            IndexCase(split: false, entity: "edge", count: 12),
            IndexCase(split: false, entity: "vertex", count: 8),
            IndexCase(split: true, entity: "face", count: 11),
            IndexCase(split: true, entity: "edge", count: 20),
            IndexCase(split: true, entity: "vertex", count: 12),
        ]
    }

    /// The distance from `point` to the bounding box of a `query-topology` result.
    ///
    /// Every sub-shape of an axis-aligned box fills its bounding box, so this is the distance to
    /// the sub-shape itself, worked out without looking the sub-shape up.
    private func distance(from point: SIMD3<Double>, toBoundsOf result: [String: Any]) throws
        -> Double
    {
        let box = try #require(result["boundingBox"] as? [String: Any])
        let low = try #require(box["min"] as? [Double])
        let high = try #require(box["max"] as? [Double])
        let nearest = simd_clamp(
            point, SIMD3(low[0], low[1], low[2]), SIMD3(high[0], high[1], high[2]))
        return simd_distance(point, nearest)
    }

    @Test(
        "measure-distance measures the sub-shape query-topology reports under that id",
        arguments: IndexCase.all)
    func matchesQueryTopology(_ test: IndexCase) throws {
        let dir = try VerbHarness.makeTempDir("refs")
        defer { try? FileManager.default.removeItem(at: dir) }
        let shape =
            test.split
            ? try VerbHarness.splitBoxCompound() : try VerbHarness.box(10, 20, 40)
        let path = try VerbHarness.writeBREP(shape, named: "shape", in: dir)
        let probe = SIMD3(0.5, 1.7, 2.9)
        let point = "point:0.5,1.7,2.9"

        let topology = try VerbHarness.runJSON(
            QueryTopologyCommand.self, [path, "--entity", test.entity])
        let results = try #require(topology["results"] as? [[String: Any]])
        #expect(results.count == test.count)
        let expected = try results.map { try distance(from: probe, toBoundsOf: $0) }
        // A distance of its own for every id, so that no other sub-shape can pass for it.
        let sorted = expected.sorted()
        #expect(zip(sorted, sorted.dropFirst()).allSatisfy { $1 - $0 > 1e-3 }, "\(sorted)")

        for (result, distance) in zip(results, expected) {
            let id = try #require(result["id"] as? String)
            for refs in [(id, point), (point, id)] {
                let json = try VerbHarness.runJSON(
                    MeasureDistanceCommand.self,
                    [path, path, "--from-ref", refs.0, "--to-ref", refs.1])
                let measured = try VerbHarness.number(json, "minDistance")
                #expect(abs(measured - distance) < 1e-5, "\(refs): \(measured) != \(distance)")
            }
        }
    }

    // MARK: isParallel

    /// Two faces of a 10mm cube, named by their outward normals.
    struct FaceRefs: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let from: [Int]
        let to: [Int]
        let distance: Double
        let parallel: Bool

        static let all = [
            FaceRefs(
                testDescription: "opposite faces", from: [0, 0, 1], to: [0, 0, -1],
                distance: 10, parallel: true),
            FaceRefs(
                testDescription: "adjacent faces", from: [0, 0, 1], to: [1, 0, 0],
                distance: 0, parallel: false),
        ]
    }

    /// The id `query-topology` gives the one face of `path` whose normal is `normal`.
    private func faceID(of path: String, facing normal: [Int]) throws -> String {
        let json = try VerbHarness.runJSON(
            QueryTopologyCommand.self,
            [path, "--entity", "face", "--filter", #"{"normalDirection":\#(normal)}"#])
        let results = try #require(json["results"] as? [[String: Any]])
        try #require(results.count == 1)
        return try #require(results[0]["id"] as? String)
    }

    @Test(
        "measure-distance answers isParallel for two face refs on a box",
        arguments: FaceRefs.all, [false, true])
    func faceRefs(_ faces: FaceRefs, jsonForm: Bool) throws {
        let dir = try VerbHarness.makeTempDir("refs")
        defer { try? FileManager.default.removeItem(at: dir) }
        let cube = try VerbHarness.writeBREP(try VerbHarness.box(), named: "cube", in: dir)
        let from = try faceID(of: cube, facing: faces.from)
        let to = try faceID(of: cube, facing: faces.to)

        let args =
            jsonForm
            ? [
                try VerbHarness.writeJSON(
                    ["a": cube, "b": cube, "fromRef": from, "toRef": to],
                    named: "request.json", in: dir)
            ]
            : [cube, cube, "--from-ref", from, "--to-ref", to]
        let json = try VerbHarness.runJSON(MeasureDistanceCommand.self, args)

        #expect(abs(try VerbHarness.number(json, "minDistance") - faces.distance) < 1e-3)
        #expect(json["isParallel"] as? Bool == faces.parallel)
    }

    // Looked up in the other side's file, either id lands elsewhere and changes the answer.
    @Test("measure-distance looks each ref up in the BREP on its own side")
    func refsResolveAgainstOwnBREP() throws {
        let dir = try VerbHarness.makeTempDir("refs")
        defer { try? FileManager.default.removeItem(at: dir) }
        let near = try VerbHarness.writeBREP(try VerbHarness.box(), named: "near", in: dir)
        let small = try #require(
            try VerbHarness.box(4, 4, 4).translated(by: SIMD3(30, 0, 0)))
        let far = try VerbHarness.writeBREP(small, named: "far", in: dir)
        let from = try faceID(of: near, facing: [1, 0, 0])
        let to = try faceID(of: far, facing: [-1, 0, 0])

        let json = try VerbHarness.runJSON(
            MeasureDistanceCommand.self, [near, far, "--from-ref", from, "--to-ref", to])

        // From x = 5 on the 10mm cube to x = 28 on the 4mm cube centred at x = 30.
        #expect(abs(try VerbHarness.number(json, "minDistance") - 23) < 1e-3)
    }

    // MARK: refs that are not honoured

    /// A ref and the part of the message that says why it was refused.
    struct BadRef: Sendable, CustomTestStringConvertible {
        let ref: String
        let reason: String

        var testDescription: String { "'\(ref)'" }

        static let unrecognised = ["banana", "", "Point:1,2,3"]
            .map { BadRef(ref: $0, reason: "must look like") }
        static let unknownKind = ["wire[0]", "face [0]"]
            .map { BadRef(ref: $0, reason: "kind in") }
        static let unclosed = ["face[0", "face0]"]
            .map { BadRef(ref: $0, reason: "must look like") }
        static let badIndex = ["face[]", "face[one]", "face[0][1]"]
            .map { BadRef(ref: $0, reason: "index in") }
        static let badPoint = [
            "point:1,2", "point:1,2,3,4", "point:1,2,3,zzz", "point:1,,2,3", "point:nan,0,0",
        ].map { BadRef(ref: $0, reason: "three finite numbers") }
        // 4294967296 is 0 once narrowed to 32 bits, which must not name face[0].
        static let outOfRange = [
            "face[6]", "edge[12]", "vertex[8]", "face[-1]", "face[4294967296]",
        ].map { BadRef(ref: $0, reason: "is out of range") }

        static let all =
            unrecognised + unknownKind + unclosed + badIndex + badPoint + outOfRange
    }

    @Test(
        "measure-distance refuses a ref it cannot honour and names it",
        arguments: BadRef.all, ["from", "to"])
    func badRef(_ bad: BadRef, side: String) throws {
        let dir = try VerbHarness.makeTempDir("refs")
        defer { try? FileManager.default.removeItem(at: dir) }
        let cube = try VerbHarness.writeBREP(try VerbHarness.box(), named: "cube", in: dir)

        let message = try #require(
            failure(MeasureDistanceCommand.self, [cube, cube, "--\(side)-ref", bad.ref]),
            "'\(bad.ref)' was accepted")

        #expect(message.contains("\(side) ref"), "\(message)")
        #expect(message.contains("'\(bad.ref)'"), "\(message)")
        #expect(message.contains(bad.reason), "\(message)")
    }

    @Test(
        "measure-distance refuses a bad ref in a JSON request",
        arguments: [("fromRef", "face[6]"), ("toRef", "")])
    func badRefInJSON(key: String, ref: String) throws {
        let dir = try VerbHarness.makeTempDir("refs")
        defer { try? FileManager.default.removeItem(at: dir) }
        let cube = try VerbHarness.writeBREP(try VerbHarness.box(), named: "cube", in: dir)
        let request = try VerbHarness.writeJSON(
            ["a": cube, "b": cube, key: ref], named: "request.json", in: dir)

        let message = try #require(failure(MeasureDistanceCommand.self, [request]))

        #expect(message.contains("'\(ref)'"), "\(message)")
    }

    @Test(
        "measure-distance refuses a key the JSON request does not define",
        arguments: ["from_ref", "FromRef", "toref"])
    func unknownJSONKey(_ key: String) throws {
        let dir = try VerbHarness.makeTempDir("refs")
        defer { try? FileManager.default.removeItem(at: dir) }
        let cube = try VerbHarness.writeBREP(try VerbHarness.box(), named: "cube", in: dir)
        let request = try VerbHarness.writeJSON(
            ["a": cube, "b": cube, key: "face[0]"], named: "request.json", in: dir)

        let message = failure(MeasureDistanceCommand.self, [request])

        #expect(message == "Unknown key in request: '\(key)'")
    }

    @Test(
        "measure-distance refuses a ref flag given twice", arguments: ["--from-ref", "--to-ref"])
    func repeatedRefFlag(_ flag: String) throws {
        let dir = try VerbHarness.makeTempDir("refs")
        defer { try? FileManager.default.removeItem(at: dir) }
        let cube = try VerbHarness.writeBREP(try VerbHarness.box(), named: "cube", in: dir)

        let message = failure(
            MeasureDistanceCommand.self, [cube, cube, flag, "face[0]", flag, "face[1]"])

        #expect(message == "\(flag) given twice: 'face[0]' and 'face[1]'")
    }

    // MARK: the parser render-preview shares

    @Test(
        "render-preview --highlight keeps its messages for a bad token",
        arguments: [
            (
                "banana",
                "--highlight token 'banana' must look like 'face[N]', 'edge[N]', or 'vertex[N]'"
            ),
            ("face[x]", "--highlight: index in 'face[x]' must be an integer"),
            ("wire[0]", "--highlight: kind in 'wire[0]' must be face|edge|vertex (got 'wire')"),
        ])
    func highlightMessages(token: String, expected: String) throws {
        let dir = try VerbHarness.makeTempDir("refs")
        defer { try? FileManager.default.removeItem(at: dir) }
        let request = try VerbHarness.writeJSON(
            ["inputs": ["a.brep"], "outputPath": "a.png", "highlight": [token]],
            named: "request.json", in: dir)

        // Both fail while the request is parsed, before any file or Metal device is touched.
        let flags = ["a.brep", "--output", "a.png", "--highlight", token]
        #expect(failure(RenderPreviewCommand.self, flags) == expected)
        #expect(failure(RenderPreviewCommand.self, [request]) == expected)
    }
}
