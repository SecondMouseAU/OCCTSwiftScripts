---
type: reference
title: Targets and verb architecture
resource: https://github.com/SecondMouseAU/OCCTSwiftScripts
tags: [reference, architecture, occtkit, verbs]
description: Targets, per-verb design notes, the --serve protocol, the output pipeline, and the occtkit run workspace.
generated: { by: claude-code/sonnet-5, at: 2026-10-07 }
sources:
  - id: occtswiftscripts-82
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/82
    title: Codebase + docs duplication review and refactor (placeholder)
    author: human:gsdali
    last_modified: 2026-08-04
    usage_count: 1
  - id: occtswiftscripts-3
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/3
    title: "Reconstruct script: FeatureSpec JSON → BREP via OCCTSwift.FeatureReconstructor"
    author: human:gsdali
    last_modified: 2026-04-22
    usage_count: 1
  - id: occtswiftscripts-13
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/13
    title: "occtkit reconstruct: optional inputBrep for chained composition (compose-sheet-metal → cuts)"
    author: human:gsdali
    last_modified: 2026-04-25
    usage_count: 1
  - id: occtswiftscripts-23
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/23
    title: "Add assembly/XCAF verbs: inspect-assembly, set-metadata"
    author: human:gsdali
    last_modified: 2026-04-29
    usage_count: 1
  - id: occtswift-93
    resource: https://github.com/SecondMouseAU/OCCTSwift/issues/93
    title: "Expose AssemblyNode.labelId publicly + add Document.node(at:) lookup (driver: OCCTSwiftScripts#23 inspect-assembly)"
    author: human:gsdali
    last_modified: 2026-04-29
    usage_count: 1
  - id: occtswiftscripts-24
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/24
    title: Add render-preview verb (depends on OCCTSwiftViewport OffscreenRenderer)
    author: human:gsdali
    last_modified: 2026-04-29
    usage_count: 1
  - id: occtswiftscripts-22
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/22
    title: "Add mesh verbs: mesh, simplify-mesh"
    author: human:gsdali
    last_modified: 2026-04-29
    usage_count: 1
  - id: occtswift-92
    resource: https://github.com/SecondMouseAU/OCCTSwift/issues/92
    title: "Mesh simplification / decimation API (driver: OCCTSwiftScripts#22 simplify-mesh)"
    author: human:gsdali
    last_modified: 2026-04-29
    usage_count: 1
  - id: occtswiftscripts-21
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/21
    title: "Add engineering analysis verbs: check-thickness, analyze-clearance, heal"
    author: human:gsdali
    last_modified: 2026-04-29
    usage_count: 1
  - id: occtswiftscripts-19
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/19
    title: "Add I/O verbs: load-brep, import (multi-format)"
    author: human:gsdali
    last_modified: 2026-04-29
    usage_count: 1
  - id: occtswiftscripts-18
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/18
    title: "Add introspection JSON verbs: metrics, query-topology, measure-distance (+ JSON output for graph-validate, feature-recognize)"
    author: human:gsdali
    last_modified: 2026-04-29
    usage_count: 1
  - id: occtswiftscripts-100
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/100
    title: recipe 03 revolves a wire, so the flange is a shell rather than a solid
    author: human:gsdali
    last_modified: 2026-08-04
    usage_count: 2
  - id: occtswiftscripts-20
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/20
    title: "Add construction verbs: transform, boolean, pattern"
    author: human:gsdali
    last_modified: 2026-04-29
    usage_count: 1
  - id: occtswift-86
    resource: https://github.com/SecondMouseAU/OCCTSwift/issues/86
    title: "SheetMetal.Builder: step-aware bends (asymmetric flange seam widths)"
    author: human:gsdali
    last_modified: 2026-04-25
    usage_count: 1
  - id: occtswiftscripts-10
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/10
    title: occtkit support for sheet-metal composition (blocked on OCCTSwift#85)
    author: human:gsdali
    last_modified: 2026-04-25
    usage_count: 1
  - id: occtswiftscripts-5
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/5
    title: `occtkit --serve` lacks success-case response framing, blocks external JSONL clients
    author: human:gsdali
    last_modified: 2026-04-22
    usage_count: 1
  - id: occtswiftscripts-98
    resource: https://github.com/SecondMouseAU/OCCTSwiftScripts/issues/98
    title: occtkit run fails in any checkout not named 'OCCTSwiftScripts' (hardcoded package identity)
    author: human:gsdali
    last_modified: 2026-08-04
    usage_count: 1
usage_window: { from: 2026-06-22, to: 2026-10-07 }
---

# Targets and verb architecture

Moved verbatim out of `CLAUDE.md` when the repo adopted the OKF 0.2 router layout. The per-verb
reference is [`docs/reference/occtkit-verbs.md`](../../docs/reference/occtkit-verbs.md); `occtkit --verbs` is authoritative for the verb list.

**Targets** (see `Package.swift`):

- **ScriptHarness** (library product): `ScriptContext` accumulates geometry, writes BREP files immediately on `add()`, then writes `manifest.json` on `emit()`. Also exposed as an SPM library product so external projects can `import ScriptHarness`. Includes `BREPGraphJSONExporter`, `BREPGraphSQLiteExporter`, and `GraphIO` (shared helpers used by every `occtkit` command and every standalone target, all throwing on failure so the `--serve` loop can recover). `GraphIO`'s surface, grouped by MARK section: **argv** (`argument(at:in:usage:)`, `value(_:at:flag:)`, `valueAfter(_:at:args:)`, `parseVec3(_:name:)`), **BREP I/O** (`loadBREP`, `writeBREP`), **Graph** (`buildGraph`, `rebuildShape`), **Input** (`vec3(_:name:)`, `readFile(_:)`, `decodeJSON(_:from:)`), **Output** (`emitJSON`). Reach for these before writing a new parse or decode helper in a verb; the request-reading and JSON-decoding members were added in the #82 dedup pass, replacing 44 copied definitions.
- **Script** (executable): `Sources/Script/main.swift`, the user-editable iteration scratchpad. Imports `ScriptHarness` and `OCCTSwift` directly.
- **DrawingComposer** (library product): `Sources/DrawingComposer/` (`Composer.swift`, `Spec.swift`, `MultiViewLayout.swift`). The multi-view ISO drawing orchestrator, exposed as a library so downstream consumers can call `Composer.render(spec:shape:)` directly without going through the CLI envelope. The `drawing-export` verb is a thin JSON-decoding wrapper around it.
- **occtkit** (executable product): multi-call umbrella binary. Dispatches by `argv[0]` basename (busybox-style symlinks installed by the Makefile) or by first positional arg (`occtkit graph-validate ...`). Each verb lives in `Sources/occtkit/Commands/<Verb>.swift` conforming to the `Subcommand` protocol in `Sources/occtkit/Subcommand.swift`. Verbs: `run` (script-host, replaces standalone OCCTRunner), `graph-validate`, `graph-compact`, `graph-dedup`, `graph-query`, `graph-ml`, `graph-select`, `feature-recognize`, `dxf-export`, `drawing-export`, `reconstruct`, `compose-sheet-metal`, `transform`, `boolean`, `pattern`, `metrics`, `query-topology`, `measure-distance`, `measure-deviation`, `load-brep`, `import`, `check-thickness`, `analyze-clearance`, `heal`, `mesh`, `simplify-mesh`, `render-preview`, `inspect-assembly`, `set-metadata`. **This is the recommended surface going forward.** `occtkit --verbs` prints the authoritative list (backed by `Registry.all`, and what the Makefile installs); the per-verb reference is `docs/reference/occtkit-verbs.md`.

**`drawing-export`** is the multi-view ISO technical drawing orchestrator. Its support code lives in `Sources/DrawingComposer/` (`Composer.swift`, `Spec.swift`, `MultiViewLayout.swift`) and is exported as the `DrawingComposer` library product. The verb consumes a JSON spec and produces a single DXF R12 sheet by composing OCCTSwift v0.147+ primitives: `Sheet.render` (ISO 5457 border + ISO 7200 title block + ISO 5456-2 projection symbol), `Drawing.project` per view, `Drawing.bounds` for autoscale, `Drawing.transformed` + `DXFWriter.collectFromDrawing` for placement, `Shape.section2DView` (auto-hatched per ISO 128-50), `Drawing.addCuttingPlaneLine` (ISO 128-40), `Drawing.addAutoCentrelines` + `addAutoCentermarks`, `Drawing.addCosmeticThreadSide` (ISO 6410), `DrawingAnnotation.surfaceFinish` (ISO 1302), `DrawingAnnotation.featureControlFrame` (ISO 1101 GD&T), `Drawing.detailView`, and `DrawingScale.preferred` (ISO 5455 snapping). The previously-DIY'd Sheet/PaperSize/SectionExtraction/ViewPlacer files were removed in rc.6 once their upstream equivalents landed.

**`reconstruct`** is the JSON `[FeatureSpec]` → BREP verb. Wraps `FeatureReconstructor.buildJSON(_:inputBody:)` (OCCTSwift v0.147+; `inputBody:` added v0.152; `boolean` JSON decoder branch added v0.152.1). Request schema `{outputDir, outputName?, inputBrep?, features:[<entries>]}` where each entry has a `kind` discriminator (`revolve`/`extrude`/`hole`/`thread`/`fillet`/`chamfer`/`boolean`) and snake_case fields per OCCTSwift's private `FeatureEntry` decoder. When `inputBrep` is supplied, the kernel seeds `BuildContext.current` with it and registers it under `@input` in `namedShapes`: `hole`/`fillet`/`chamfer` cut/finish the input directly; additive features (`extrude`/`revolve`) get unioned onto it via `absorbAdditive`; explicit `{"kind":"boolean","op":"subtract","left":"@input","right":<id>}` entries express non-circular pocket cuts. Unknown `kind` strings with an `id` now surface as `unsupported` skips. Closes #3 and #13.

**`inspect-assembly` / `set-metadata`** are the OCCTMCP-driven XCAF verbs (closes #23). Both rely on OCCTSwift v0.156.1+'s public `AssemblyNode.labelId` + `Document.node(at:)` lookup (added by OCCTSwift#93). `inspect-assembly` walks `Document.rootNodes` → `AssemblyNode.children` and emits a JSON tree with stable `label_<int64>` IDs, names, transforms, colors, and assembly/reference flags. Inputs: `.step` / `.stp` / `.xbf` (OCAF binary); `.brep` produces a degenerate single-node response since BREPs carry no XCAF metadata. `--depth N` limits recursion. `set-metadata` writes a new `.xbf` with title-block metadata at document scope (`title` / `drawnBy` / `material` / `weight` / `revision` / `partNumber` as canonical `TDataStd_NamedData` keys on the document's main label) or per-component metadata at component scope (resolved by `--component-id <int64>` via `Document.node(at:)`). `--custom-attr key=value` (repeatable) writes arbitrary named-string attrs.

**`render-preview` AIS overlays (Phase 2)**: `--show-axes` overlays an `OCCTSwiftAIS.Trihedron` (sized to half the union bbox diagonal). Position via `--axes-position origin|center|outside|x,y,z`; default is **`outside`** (anchored 20% of the diagonal beyond the bbox-min corner so all three arrows extend into the part region and stay visible regardless of where the part sits in world space, which fixes the original Phase 2 quirk where arrows hid inside parts spanning the origin). `--show-workplane xy|yz|xz` overlays an `OCCTSwiftAIS.WorkPlane` (sized 1.2× the diagonal, semi-transparent blue by default). `--highlight face[N],edge[M],vertex[K]` extracts sub-shapes from the **first** input BREP via `Shape.subShape(type:index:)` and renders them as separate ViewportBodies with an orange highlight colour (override via `--highlight-color #hex`). The face/edge/vertex IDs use the same `face[N]` / `edge[N]` / `vertex[N]` scheme that `query-topology` emits, so the two verbs cross-reference cleanly. `--highlight` is scoped to the first input only (multi-BREP scenes that want to highlight in body N should render that body solo). `--annotate-dimensions` (the fourth Phase 2 candidate) is **not implemented**. `OCCTSwiftAIS.LinearDimension` / `AngularDimension` / `RadialDimension` render via `MeasurementOverlay`, a SwiftUI Canvas inside `MetalViewportView` that isn't reachable from `OffscreenRenderer`. Filed upstream as **OCCTSwiftViewport#26** (request: `OffscreenRenderOptions.measurements` + a CGContext post-pass on the rendered image). The verb-side wiring is one parse step + array-passthrough once that lands.

**`render-preview`** is the OCCTMCP-driven headless PNG render verb (closes #24). Wraps OCCTSwiftViewport's `OffscreenRenderer` (added in OCCTSwiftViewport#18). Input: one or more BREP paths or a `--manifest`; output: a PNG at `--output`. Camera presets `iso|front|back|top|bottom|left|right` (compute view from union bounding box) or explicit `--camera-position` / `--camera-target` / `--camera-up`. `--display-mode shaded|wireframe|shaded-with-edges|flat|xray|rendered`, `--background light|dark|transparent|#hex`, `--width` / `--height` (default 800×600). The verb hops to the main actor via `MainActor.assumeIsolated` to drive the `OffscreenRenderer` because the umbrella dispatcher is `@MainActor` but the `Subcommand.run(args:)` requirement is nonisolated. The OCCTSwiftViewport dep **was** revision-pinned to a `main` commit while OffscreenRenderer had no release tag (the latest was v0.49.0 from 2026-03-16, pre-OffscreenRenderer). That is resolved: `Package.swift` now pins `from: "1.0.4"`. Kept here as the standing reason this repo avoids revision pins, since one propagates an unstable dependency to every downstream consumer.

**`mesh` / `simplify-mesh`** are the OCCTMCP-driven mesh verbs (closes #22). `mesh` wraps `Shape.mesh(parameters: MeshParameters)` (which drives `BRepMesh_IncrementalMesh`); reports `triangleCount` / `vertexCount` plus quality metrics (`minAspectRatio` / `meanAspectRatio` / `degenerateTriangles` / `nonManifoldEdges`). Returns triangle data inline (`{ "geometry": { "vertices": [...], "indices": [...] } }`) by default; if `--output <path.stl|.obj>` is supplied OR triangle count exceeds `inlineTriangleThreshold` (100K), writes the mesh to disk via `Exporter.writeSTL` / `writeOBJ` and sets `geometry: null` + `outputPath: "..."`. `simplify-mesh` wraps OCCTSwiftMesh's `Mesh.simplified(_:)` (QEM decimation backed by vendored meshoptimizer); requires exactly one of `--target-triangle-count` / `--target-reduction`, supports `--max-hausdorff-distance` cap and `--preserve-boundary` / `--preserve-topology` flags. Writes the decimated mesh to `--output` (.stl or .obj) via a small Mesh-direct ASCII writer (OCCTSwift's `writeSTL` / `writeOBJ` take `Shape`, not `Mesh`). Reports `qualityDelta.meanAspectRatioDelta` + `qualityDelta.hausdorffDistance` (in input mesh units). Mesh-domain algorithms were ruled out-of-scope for OCCTSwift core in OCCTSwift#92 and moved to OCCTSwiftMesh: same LGPL boundary, vendored meshoptimizer license chain documented in the verb header.

**`check-thickness` / `analyze-clearance` / `heal`** are the OCCTMCP-driven engineering-analysis verbs (closes #21). `check-thickness` is algorithmic: UV-grid samples each face via `Face.uvBounds` + `Face.point(atU:v:)` + `Face.normal(atU:v:)`, casts inward rays via `Shape.intersectLine(origin:direction:)`, and reports min/max/mean thickness + a `thinRegions` list filtered by `--min-acceptable`. `--sampling-density coarse|medium|fine` tunes the per-face grid (4×4 / 8×8 / 16×16). `analyze-clearance` is a thin wrapper over `Shape.allDistanceSolutions(to:)` for pairwise min distance / contacts; when bodies intersect (min distance = 0) it also reports `interferenceVolume` from `Shape.intersection(_:)`. `--min-clearance d` adds a `belowMinClearance: bool` field per pair. `heal` wraps `ShapeFixer` (precision-tunable single-pass heal) and reports before/after `Shape.analyze()` snapshots so the caller can confirm the heal actually changed something. Per-fix `--fix-*` flags are accepted today for forward compat with the issue spec but currently coalesce into `ShapeFixer`'s precision tuning; granular per-fix gating waits on an upstream OCCTSwift API.

**`load-brep` / `import`** are the OCCTMCP-driven I/O verbs (closes #19). Both write a `ScriptManifest` (matching `ScriptContext.emit()`'s schema) into `--emit-manifest <dir>` so OCCTSwiftViewport's `ScriptWatcher` picks the bodies up. `load-brep` is the one-line "load + emit" (no script compile); response carries `bodyId` + topology stats + bounding box. `import` does multi-format dispatch: STEP / IGES / STL / OBJ for v1 (the OCCT-native formats; glTF / FBX / 3DS deferred, since they're not OCCT formats and would need upstream loaders). `--preserve-assembly` is STEP-only and walks `Document.rootNodes` → `AssemblyNode` tree, writing one BREP per leaf node and populating the response's `assembly` field with names / transforms / colors. `--heal-on-import` is accepted today but currently a no-op with a warning; real behaviour arrives with the `heal` verb in #21.

**`metrics` / `query-topology` / `measure-distance`** are the OCCTMCP-driven introspection verbs (closes #18). Pure read; input BREP(s) → JSON envelope on stdout, no file output. `metrics` wraps `Shape.volumeInertia` (volume + center-of-mass + principal moments/axes) + `Shape.surfaceArea` + `Shape.bounds` + `Shape.subShapeCount(ofType: .solid)` (`solidCount`); `--metrics` flag selects a subset (default all). `solidCount` exists because `shapeType` alone is misleading: a compound wrapping one solid is healthy, while a bare shell reports a plausible positive volume. Assert `solidCount >= 1`, not `shapeType == "solid"` (#100). `query-topology` iterates `Shape.faces()` / `.edges()` / `.vertices()` and emits stable IDs (`face[N]` / `edge[N]` / `vertex[N]`) with surface/curve type classification, area/length, bounding box, and (face only) the unit normal at the UV midpoint; supports filter keys `surfaceType` / `curveType` / `minArea` / `maxArea` / `minLength` / `maxLength` / `normalDirection` + `normalTolerance`. `measure-distance` wraps `Shape.allDistanceSolutions(to:)` for shape-shape distance + optional contact list; its refs are `point:x,y,z` and `face[N]` / `edge[N]` / `vertex[N]` in `query-topology`'s index space, parsed by `Sources/occtkit/TopologyRef.swift`, which `render-preview --highlight` shares, and a ref it cannot honour is an error (#157). The same release also extends `graph-validate` with a `healthRecord` field (small-edge / free-edge / self-intersection counts via `Shape.analyze()`) and adds a unified `features:[]` array to `feature-recognize`'s response (alongside the existing `pockets`/`holes` arrays for backward compat).

**`transform` / `boolean` / `pattern`** are the OCCTMCP-driven construction verbs (closes #20). All three are pure functions: input BREP(s) → output BREP file(s) + JSON envelope on stdout, no scene/manifest involvement. Each accepts both flag form (matches the issue spec) and JSON form (stdin or file path) for `--serve` consumers; auto-detected by whether `--kind`/`--op`/`--output` flags are present. `transform` wraps `Shape.translated`/`.rotated`/`.scaled` (uniform only; non-uniform `--scale x,y,z` rejected); Euler XYZ decomposes into three sequential axis-angle rotations. `boolean` dispatches on `--op`, wraps `Shape.union`/`.subtracting`/`.intersection`/`.split`; split's array result is wrapped in `Shape.compound` so the verb always emits a single output BREP. `pattern` wraps `Shape.mirrored` / `.linearPattern` / `.circularPattern`; the linear/circular compound result is decomposed via `subShapes(ofType: input.shapeType)` and written as `pattern_N.brep` files (one per instance).

**`compose-sheet-metal`** is the JSON sheet-metal spec → BREP verb. Wraps `SheetMetal.Builder(thickness:).build(flanges:bends:)` (OCCTSwift v0.151+; v0.153 made bends step-aware via OCCTSwift#86). Request schema `{outputDir, outputName?, thickness, flanges:[{id, profile, origin, uAxis, vAxis?, normal}], bends?:[{from, to, radius}]}`. Kept separate from `reconstruct` because `SheetMetal` lives in its own upstream namespace; the split also reserves room for the planned reverse direction (bent BRep → flat cutting pattern). `SheetMetal.BuildError` is `CustomStringConvertible`, so the verb surfaces the upstream error description verbatim. The v0.151 `BuildError.filletFailed` warning on stepped seams (narrow tab on wider base, U-channel, Z-bracket) was resolved in v0.153: the builder now splits the wider flange at the seam intersection before extruding. New v0.153 errors `seamsDoNotOverlap` / `nonRectangularStepFlange` cover the residual edge cases. Closes #10.
- **Standalone targets (DEPRECATED, preserved for downstream compatibility)**: `OCCTRunner`, `GraphValidate`, `GraphCompact`, `GraphDedup`, `GraphQuery`, `GraphML`, `FeatureRecognize`. Each `main.swift` prints a deprecation notice to stderr on startup. They are **not** all output-identical to their umbrella equivalents: standalone `GraphValidate` emits `{isValid, errorCount, warningCount}` via `GraphIO.ValidationReport`, whereas `occtkit graph-validate` also emits a `healthRecord` object. Treat the umbrella verb as the current contract. They will be removed in a future release; consumers should migrate to the umbrella subcommands.

**`--serve` mode**: any occtkit subcommand accepts `--serve` to read JSONL requests on stdin (`{"args": [...]}` per line) and write JSONL **envelopes** on stdout, one envelope per request, success or failure: `{"ok": bool, "exit": int, "stdout": str, "stderr": str, "error": str?}`. The subcommand's own stdout/stderr (and any inherited child-process output, e.g. `swift build` invoked by `run`) are captured into the envelope's `stdout`/`stderr` fields via per-request FD redirection to temp files, so they do *not* leak to occtkit's own stdout. EOF on stdin → exit 0. Implemented generically in `Sources/occtkit/main.swift` so every verb supports it identically. Closes #5.

**Output pipeline (Script / `occtkit run`)**: `ScriptContext.add()` writes each body as a `.brep` file → optional graph JSON/SQLite via `addGraphsForAllShapes()` → optional combined `output.step` → `manifest.json` last. Manifest-last write order means a partial failure leaves the previous frame visible in the viewport rather than a half-written manifest.

**Output location**: iCloud Drive (`~/Library/Mobile Documents/com~apple~CloudDocs/OCCTSwiftScripts/output/`) if available, otherwise `~/.occtswift-scripts/output/`. `OCCTSWIFT_OUTPUT_DIR` overrides it. `ScriptContext` creates it and never empties it (#143).

**`occtkit run` workspace** (`Sources/occtkit/Commands/Run.swift`): cached SPM workspace at `~/.occtswift-scripts/runner-cache/workspace/`. Resolves the ScriptHarness dep in this order: (1) `$OCCTKIT_SCRIPTS_PATH` if set, (2) auto-detected from the running binary's `argv[0]` (works for `swift run occtkit ...`), (3) fallback to remote `SecondMouseAU/OCCTSwiftScripts` `from: "1.0.0"`. **The checkout directory may be named anything**: for the two path-based branches SwiftPM derives the dependency's identity from the directory basename, not from the `name:` in its manifest, so `Run.swift` computes the declaration and the identity from one value. Hardcoding that identity previously broke `occtkit run` in forks, second checkouts, git worktrees, and any `OCCTKIT_SCRIPTS_PATH` pointing at a differently-named directory (#98). `Scripts/run-identity-check.sh` guards it.

**`occtkit run` lock** (`Sources/RunLock/RunWorkspaceLock.swift`, #154, #158): an exclusive `flock` on `runner-cache/workspace.lock`, held from before `ensureWorkspace` until the `--output` copy is done, so `run --serve` takes it per request. The deprecated `OCCTRunner` target shares the workspace and takes the same lock over the same span; its `exit()` calls release it, because the kernel drops a `flock` when the process ends. The code is its own internal target, `RunLock`, with no dependencies (not part of `ScriptHarness`, which would link OCCTSwift into `OCCTRunner`), and it is not in the WASI target list. Building under the lock and running a private copy of the binary after releasing it was declined: overlapping scripts would still write `body-N.brep` and `manifest.json` into one default output directory, and `--output` copies that directory whole. The descriptor is close-on-exec. The holder writes its process ID into the file, and a run that finds one of its own ancestors there proceeds instead of deadlocking against it (a script that starts a run). No environment variable is involved: SwiftPM keys its manifest cache on the environment, so a per-run value handed to `swift run` would miss the cache every time. The script is read before the run queues. The file sits outside `workspace/`, and is not OCCTMCP's `occtmcp-run.lock`, which OCCTMCP holds while `occtkit` runs. `OCCTRunner` still reads the build's stderr through a pipe, so it drains the pipe before waiting on the build: otherwise a build that writes more than 64 KiB there would hang while holding the lock (#116). What goes to stderr depends on the build system: script compile errors do under Swift 6.4's, and manifest errors do under either. Unlike `occtkit run`, its `--output` copy reads the default output directory even when `OCCTSWIFT_OUTPUT_DIR` points the script elsewhere. `Tests/OcctkitCommandTests/RunWorkspaceLockTests*.swift` overlap real processes in a throwaway home (`CFFIXED_USER_HOME`; Foundation ignores `$HOME`).
