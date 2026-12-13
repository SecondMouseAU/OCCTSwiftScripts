// TopologyRef: the `face[N]` / `edge[N]` / `vertex[N]` sub-entity reference shared by
// `measure-distance` and `render-preview --highlight`.
//
// `N` is the id `query-topology` emits: a position in `Shape.faces()` / `.edges()` /
// `.vertices()`, the enumeration `Shape.subShape(type:index:)` reads. `graph-select`'s `edge[M]` /
// `vertex[K]` are BRepGraph indices, a different space.

import OCCTSwift
import ScriptHarness

struct TopologyRef {
    enum Kind: String {
        case face, edge, vertex

        var shapeType: ShapeType {
            switch self {
            case .face: return .face
            case .edge: return .edge
            case .vertex: return .vertex
            }
        }
    }

    let kind: Kind
    let index: Int

    var label: String { "\(kind.rawValue)[\(index)]" }

    /// Parses a kind and a bracketed index; ``subShape(of:)`` checks the index range.
    ///
    /// - Parameters:
    ///   - token: The ref as the caller wrote it, such as `face[0]`.
    ///   - option: Where the token came from, which opens the error message.
    ///   - forms: What the caller accepts, listed when the token has no `[...]`.
    /// - Throws: `ScriptError.message`, quoting the token, when it is not a ref.
    init(
        parsing token: String, option: String,
        forms: String = "'face[N]', 'edge[N]', or 'vertex[N]'"
    ) throws {
        guard let openBracket = token.firstIndex(of: "["),
            token.hasSuffix("]")
        else {
            throw ScriptError.message("\(option) token '\(token)' must look like \(forms)")
        }
        let kindStr = String(token[token.startIndex..<openBracket]).lowercased()
        let idxStr = String(
            token[token.index(after: openBracket)..<token.index(before: token.endIndex)])
        guard let idx = Int(idxStr) else {
            throw ScriptError.message("\(option): index in '\(token)' must be an integer")
        }
        guard let parsedKind = Kind(rawValue: kindStr) else {
            throw ScriptError.message(
                "\(option): kind in '\(token)' must be face|edge|vertex (got '\(kindStr)')")
        }
        kind = parsedKind
        index = idx
    }

    /// The referenced sub-shape of `shape`, or nil if it has no such index.
    func subShape(of shape: Shape) -> Shape? {
        // `Shape.subShape(type:index:)` converts to Int32, which traps outside that range.
        guard Int32(exactly: index) != nil else { return nil }
        return shape.subShape(type: kind.shapeType, index: index)
    }
}
