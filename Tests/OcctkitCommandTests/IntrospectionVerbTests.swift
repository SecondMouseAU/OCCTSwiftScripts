// IntrospectionVerbTests.swift
// OcctkitCommandTests
//
// Coverage for the read-only introspection verbs: `metrics`, `query-topology`,
// `measure-distance`. Fixtures have analytically known answers (a 10mm cube), so a verb that
// reports a plausible but wrong number fails.

import Foundation
import OCCTSwift
import ScriptHarness
import Testing
import simd

@testable import occtkit

@Suite("occtkit introspection verbs", .serialized)
struct IntrospectionVerbTests {

    private func cubePath(in dir: URL) throws -> String {
        try VerbHarness.writeBREP(try VerbHarness.box(), named: "cube", in: dir)
    }

    // MARK: metrics

    @Test("metrics reports a 10mm cube's volume, area, bounds and one solid")
    func cubeMetrics() throws {
        let dir = try VerbHarness.makeTempDir("metrics")
        defer { try? FileManager.default.removeItem(at: dir) }

        let json = try VerbHarness.runJSON(MetricsCommand.self, [try cubePath(in: dir)])

        #expect(abs(try VerbHarness.number(json, "volume") - 1000) < 1e-3)
        #expect(abs(try VerbHarness.number(json, "surfaceArea") - 600) < 1e-3)
        #expect(try VerbHarness.number(json, "solidCount") == 1)
        let box = try #require(json["boundingBox"] as? [String: Any])
        let max = try #require(box["max"] as? [Double])
        #expect(max.allSatisfy { abs($0 - 5) < 1e-3 })
    }

    @Test("metrics --metrics volume emits only the requested key")
    func metricsSubset() throws {
        let dir = try VerbHarness.makeTempDir("metrics")
        defer { try? FileManager.default.removeItem(at: dir) }

        let json = try VerbHarness.runJSON(
            MetricsCommand.self, [try cubePath(in: dir), "--metrics", "volume"])

        #expect(json["volume"] != nil)
        #expect(json["surfaceArea"] == nil)
        #expect(json["solidCount"] == nil)
    }

    @Test("metrics solidCount counts every solid in a compound (#100)")
    func solidCountOfCompound() throws {
        let dir = try VerbHarness.makeTempDir("metrics")
        defer { try? FileManager.default.removeItem(at: dir) }
        let path = try VerbHarness.writeBREP(
            try VerbHarness.splitBoxCompound(), named: "split", in: dir)

        let json = try VerbHarness.runJSON(MetricsCommand.self, [path, "--metrics", "solidCount"])

        #expect(try VerbHarness.number(json, "solidCount") == 2)
    }

    @Test("metrics solidCount counts solids, not shells, on a hollow solid")
    func solidCountOfHollowSolid() throws {
        let dir = try VerbHarness.makeTempDir("metrics")
        defer { try? FileManager.default.removeItem(at: dir) }
        // One solid bounded by two shells (outer skin and inner cavity). A shell count would say 2.
        let hollow = try #require(try VerbHarness.box().subtracting(try VerbHarness.box(4, 4, 4)))
        let path = try VerbHarness.writeBREP(hollow, named: "hollow", in: dir)

        let json = try VerbHarness.runJSON(
            MetricsCommand.self, [path, "--metrics", "solidCount,volume"])

        #expect(try VerbHarness.number(json, "solidCount") == 1)
        #expect(abs(try VerbHarness.number(json, "volume") - 936) < 1e-2)
    }

    @Test("metrics fails on a missing file")
    func metricsMissingFile() {
        #expect(throws: (any Error).self) {
            try VerbHarness.run(MetricsCommand.self, ["/nonexistent/none.brep"])
        }
    }

    // MARK: query-topology

    private func topology(_ entity: String, _ extra: [String] = []) throws -> [String: Any] {
        let dir = try VerbHarness.makeTempDir("topology")
        defer { try? FileManager.default.removeItem(at: dir) }
        return try VerbHarness.runJSON(
            QueryTopologyCommand.self, [try cubePath(in: dir), "--entity", entity] + extra)
    }

    @Test("query-topology counts a cube's 6 faces, 12 edges and 8 vertices")
    func cubeEntityCounts() throws {
        #expect(try VerbHarness.number(try topology("face"), "total") == 6)
        #expect(try VerbHarness.number(try topology("edge"), "total") == 12)
        #expect(try VerbHarness.number(try topology("vertex"), "total") == 8)
    }

    @Test("query-topology --limit truncates the results but reports the full total")
    func limitTruncates() throws {
        let json = try topology("face", ["--limit", "2"])
        #expect((json["results"] as? [Any])?.count == 2)
        #expect(try VerbHarness.number(json, "total") == 6)
        #expect(json["truncated"] as? Bool == true)
    }

    @Test("query-topology normalDirection filter selects exactly the +z face")
    func normalFilter() throws {
        let json = try topology(
            "face", ["--filter", #"{"normalDirection":[0,0,1],"normalTolerance":0.1}"#])
        let results = try #require(json["results"] as? [[String: Any]])
        #expect(results.count == 1)
        let normal = try #require(results.first?["normal"] as? [Double])
        #expect(abs(normal[2] - 1) < 1e-6)
    }

    @Test("query-topology minArea filter above a face's area selects nothing")
    func areaFilterExcludes() throws {
        let json = try topology("face", ["--filter", #"{"minArea":101}"#])
        #expect((json["results"] as? [Any])?.isEmpty == true)
    }

    // MARK: measure-distance

    private func twoCubes(gap: Double, in dir: URL) throws -> (String, String) {
        let a = try VerbHarness.writeBREP(try VerbHarness.box(), named: "a", in: dir)
        let moved = try #require(try VerbHarness.box().translated(by: SIMD3(10 + gap, 0, 0)))
        return (a, try VerbHarness.writeBREP(moved, named: "b", in: dir))
    }

    @Test("measure-distance between cubes 20mm apart reports 20")
    func separatedCubes() throws {
        let dir = try VerbHarness.makeTempDir("distance")
        defer { try? FileManager.default.removeItem(at: dir) }
        let (a, b) = try twoCubes(gap: 20, in: dir)

        let json = try VerbHarness.runJSON(MeasureDistanceCommand.self, [a, b])

        #expect(abs(try VerbHarness.number(json, "minDistance") - 20) < 1e-3)
        // Contacts are opt-in: without --compute-contacts the list must be empty.
        #expect((json["contacts"] as? [Any])?.isEmpty ?? true)
    }

    @Test("measure-distance --compute-contacts lists contact points at that distance")
    func contactsAtMinimum() throws {
        let dir = try VerbHarness.makeTempDir("distance")
        defer { try? FileManager.default.removeItem(at: dir) }
        let (a, b) = try twoCubes(gap: 20, in: dir)

        let json = try VerbHarness.runJSON(
            MeasureDistanceCommand.self, [a, b, "--compute-contacts"])

        let contacts = try #require(json["contacts"] as? [[String: Any]])
        #expect(!contacts.isEmpty)
        for contact in contacts {
            #expect(abs(try VerbHarness.number(contact, "distance") - 20) < 1e-3)
        }
    }

    @Test("measure-distance from a point ref measures from that point to the other shape")
    func pointRef() throws {
        let dir = try VerbHarness.makeTempDir("distance")
        defer { try? FileManager.default.removeItem(at: dir) }
        let (a, b) = try twoCubes(gap: 20, in: dir)

        // `b` spans x in [25,35]; the point is 13mm short of its -x face.
        let json = try VerbHarness.runJSON(
            MeasureDistanceCommand.self, [a, b, "--from-ref", "point:12,0,0"])

        #expect(abs(try VerbHarness.number(json, "minDistance") - 13) < 1e-3)
    }

    // MARK: measure-distance isParallel (#151)

    /// The face of `shape` whose normal points along `direction`, as a shape of its own.
    private func faceShape(of shape: Shape, facing direction: SIMD3<Double>) throws -> Shape {
        let face = try #require(
            shape.faces().first { face in
                guard let normal = face.normal else { return false }
                return simd_dot(simd_normalize(normal), direction) > 1 - 1e-9
            }, "no face points along \(direction)")
        return try #require(Shape.fromFace(face))
    }

    private func writeFace(
        of shape: Shape, facing direction: SIMD3<Double>, named name: String, in dir: URL
    ) throws -> String {
        try VerbHarness.writeBREP(try faceShape(of: shape, facing: direction), named: name, in: dir)
    }

    /// A face of a 10mm cube against a face of a copy of that cube moved by `offset`.
    struct FacePair: Sendable, CustomTestStringConvertible {
        let testDescription: String
        let from: SIMD3<Double>
        let to: SIMD3<Double>
        let offset: SIMD3<Double>
        let distance: Double
        let parallel: Bool

        static let all = [
            FacePair(
                testDescription: "opposite faces, normals antiparallel",
                from: SIMD3(0, 0, -1), to: SIMD3(0, 0, 1), offset: .zero,
                distance: 10, parallel: true),
            FacePair(
                testDescription: "same normal, 20mm apart",
                from: SIMD3(0, 0, 1), to: SIMD3(0, 0, 1), offset: SIMD3(0, 0, 20),
                distance: 20, parallel: true),
            FacePair(
                testDescription: "coplanar",
                from: SIMD3(0, 0, 1), to: SIMD3(0, 0, 1), offset: SIMD3(30, 0, 0),
                distance: 20, parallel: true),
            FacePair(
                testDescription: "perpendicular",
                from: SIMD3(0, 0, 1), to: SIMD3(1, 0, 0), offset: .zero,
                distance: 0, parallel: false),
        ]
    }

    @Test("measure-distance answers isParallel for two planar box faces", arguments: FacePair.all)
    func planarFaces(_ pair: FacePair) throws {
        let dir = try VerbHarness.makeTempDir("parallel")
        defer { try? FileManager.default.removeItem(at: dir) }
        let cube = try VerbHarness.box()
        let moved = try #require(cube.translated(by: pair.offset))
        let a = try writeFace(of: cube, facing: pair.from, named: "a", in: dir)
        let b = try writeFace(of: moved, facing: pair.to, named: "b", in: dir)

        let json = try VerbHarness.runJSON(MeasureDistanceCommand.self, [a, b])

        #expect(abs(try VerbHarness.number(json, "minDistance") - pair.distance) < 1e-3)
        #expect(json["isParallel"] as? Bool == pair.parallel)
    }

    @Test(
        "measure-distance counts planar faces within 1e-4 rad as parallel",
        arguments: [(0.999e-4, true), (1.001e-4, false)])
    func parallelTolerance(tilt: Double, parallel: Bool) throws {
        let dir = try VerbHarness.makeTempDir("parallel")
        defer { try? FileManager.default.removeItem(at: dir) }
        let cube = try VerbHarness.box()
        let tilted = try #require(
            cube.rotated(axis: SIMD3(1, 0, 0), angle: tilt)?.translated(by: SIMD3(0, 0, 30)))
        let a = try writeFace(of: cube, facing: SIMD3(0, 0, 1), named: "a", in: dir)
        let b = try writeFace(
            of: tilted, facing: SIMD3(0, -sin(tilt), cos(tilt)), named: "b", in: dir)

        let json = try VerbHarness.runJSON(MeasureDistanceCommand.self, [a, b])

        #expect(json["isParallel"] as? Bool == parallel)
    }

    /// Pairs for which parallelism is not defined.
    enum UndefinedPair: String, CaseIterable, Sendable {
        case faceAndCylinderSide, cylinderSideAndFace, twoCylinderSides
        case twoCubes, cubeAndCylinder, faceAndCube, faceAndEdge, faceAndPoint
        case faceAndOneFaceCompound, faceAndOneFaceShell, faceAndBSplineFlatFace
    }

    @Test(
        "measure-distance leaves isParallel out where it is not defined",
        arguments: UndefinedPair.allCases)
    func parallelismUndefined(_ pair: UndefinedPair) throws {
        let dir = try VerbHarness.makeTempDir("parallel")
        defer { try? FileManager.default.removeItem(at: dir) }
        let cube = try VerbHarness.box()
        let cylinder = try #require(
            Shape.cylinder(radius: 5, height: 10)?.translated(by: SIMD3(30, 0, 0)))
        let curved = try #require(cylinder.faces().first { $0.surfaceType == .cylinder })
        let side = try VerbHarness.writeBREP(
            try #require(Shape.fromFace(curved)), named: "side", in: dir)
        let face = try writeFace(of: cube, facing: SIMD3(0, 0, 1), named: "face", in: dir)
        let cubeBody = try VerbHarness.writeBREP(cube, named: "cube", in: dir)
        let cylinderBody = try VerbHarness.writeBREP(cylinder, named: "cylinder", in: dir)
        let farCube = try VerbHarness.writeBREP(
            try #require(cube.translated(by: SIMD3(30, 0, 0))), named: "farCube", in: dir)
        let edge = try VerbHarness.writeBREP(
            try #require(cube.subShapes(ofType: .edge).first), named: "edge", in: dir)

        // The same flat face again, wrapped in a container or refit as a B-spline.
        let top = try faceShape(of: cube, facing: SIMD3(0, 0, 1))
        let wrapped = try #require(Shape.compound([top]))
        let sewn = try #require(Shape.shellFromFaces([top]))
        let refit = try #require(top.convertedToNURBS())
        try #require(wrapped.shapeType == .compound)
        try #require(sewn.shapeType == .shell)
        try #require(Face(refit)?.surfaceType == .bsplineSurface)
        let compound = try VerbHarness.writeBREP(wrapped, named: "compound", in: dir)
        let shell = try VerbHarness.writeBREP(sewn, named: "shell", in: dir)
        let spline = try VerbHarness.writeBREP(refit, named: "spline", in: dir)

        let args: [String]
        switch pair {
        case .faceAndCylinderSide: args = [face, side]
        case .cylinderSideAndFace: args = [side, face]
        case .twoCylinderSides: args = [side, side]
        case .twoCubes: args = [cubeBody, farCube]
        case .cubeAndCylinder: args = [cubeBody, cylinderBody]
        case .faceAndCube: args = [face, farCube]
        case .faceAndEdge: args = [face, edge]
        case .faceAndPoint: args = [face, face, "--to-ref", "point:0,0,30"]
        case .faceAndOneFaceCompound: args = [face, compound]
        case .faceAndOneFaceShell: args = [face, shell]
        case .faceAndBSplineFlatFace: args = [face, spline]
        }
        let json = try VerbHarness.runJSON(MeasureDistanceCommand.self, args)

        #expect(json["minDistance"] is NSNumber, "the measurement still comes back")
        #expect(!json.keys.contains("isParallel"), "\(json)")
    }
}
