# Knowledge Log

## 2026-12-13 (fix/157-measure-distance-refs)

* **Update**: `measure-distance` honoured only `point:` in `fromRef` / `toRef` and measured the whole BREP for anything else (OCCTSwiftScripts#157). It now measures `face[N]`, `edge[N]` and `vertex[N]` under the ids `query-topology` emits, and fails on any ref it cannot honour. Also now refused, each of which used to drop part of the request without a message: a `point:` ref with an unreadable or empty field (`point:1,2,3,zzz` measured from 1,2,3), a ref flag given twice, and an unknown key in a JSON request (`from_ref` measured the whole shape). A `nan` coordinate, which failed as `Distance computation failed`, now fails naming the ref. A caller that relied on a ref being ignored gets an error. The parser moved out of `RenderPreview.swift` into `Sources/occtkit/TopologyRef.swift` (outside the WASI exclude list), and `render-preview --highlight` uses it: same messages, and an index outside 32 bits, which the old lookup would have trapped on when converting, now warns like any other missing sub-shape (read from the code, not run).

## 2026-12-13 (fix/158-occtrunner-lock)

* **Update**: the deprecated `OCCTRunner` takes the `occtkit run` workspace lock over the same span
  (#158). The lock moved to an internal target, `RunLock`, that both depend on. `OCCTRunner` now
  drains the build's stderr before waiting on the build, so a build that writes more than a pipe
  holds there exits instead of hanging with the lock held. Details in
  [the architecture reference](references/occtkit-architecture.md).

## 2026-12-13 (fix/151-measure-distance-isparallel)

* **Update**: `measure-distance` wrote a literal `isParallel: false` for every pair (OCCTSwiftScripts#151). The key is now present only when each end is a single face on an analytic plane (`Face.isParallel(to:toleranceRadians:)` at 1e-4 rad, parallel or antiparallel) and absent for anything else, matching the Swift server in SecondMouseAU/OCCTMCP#309. A client that required the key must treat it as optional.

## 2026-12-13 (fix/154-run-workspace-lock)

* **Update**: `occtkit run` now queues (#154). Two overlapping runs shared one workspace with nothing
  locking it, so one could build and run the other's script and report success. It takes an exclusive
  `flock` on `runner-cache/workspace.lock` from the first workspace write until the `--output` copy,
  held through the script because runs also share the default output directory. Details in
  [the architecture reference](references/occtkit-architecture.md).

## 2026-12-07 (chore/repin-occtswift-4.0.1)

* **Update**: OCCTSwift moves from `4.0.0` to `4.0.1` ([OCCTSwift#3577](https://github.com/SecondMouseAU/OCCTSwift/issues/3577)). The kernel downloads of earlier OCCTSwift releases carried the build machine's path and were deleted, so a lockfile on one of them no longer resolves. No source change here: 4.0.1 has the same sources as 4.0.0 and a rebuilt kernel.

## 2026-11-28 (chore/wasm-simd-guard)

* **Update**: `occtkit` builds for `wasm32-unknown-wasip1` again (OCCTSwiftScripts#148, OCCTSwift#3291). It had not built since OCCTSwift 4.0.0-beta.6, which removed the WASI-only `simd` shim this repo relied on and defines no `simd_*` function. Each `import simd` in the files WASI compiles is now `#if canImport(simd)`, and `simd_length`, `simd_normalize`, `simd_dot`, `simd_min` and `simd_max` are written over the standard library's SIMD types in `Sources/occtkit/WASICompat.swift` and `Sources/DrawingComposer/SIMDCompat.swift` for a build with no `simd` module (the `simd_double4x4` shim was already there). A second break was independent of `simd`: `ManifestIO` wrote with `.atomic`, which WASI's Foundation marks unavailable (#144 added it in beta.4), so it now takes `ManifestIO.atomicWrite`, empty on WASI. Checked by running the built module under Node's `node:wasi` against a native `occtkit` on a block with a bore: `metrics`, `mesh`, `check-thickness`, `measure-distance`, `measure-deviation`, `query-topology`, `transform` and `drawing-export` agree to 1e-6 (the DXF byte for byte; `metrics`' two equal-moment principal axes differ in order, which is arbitrary), and `load-brep --emit-manifest` writes and merges a manifest. The other verbs were not compared.

## 2026-11-28 (chore/repin-occtswift-4.0.0)

* **Update**: Floors moved to the stable tags (OCCTSwiftScripts#148): `OCCTSwift` from an exact pin on `4.0.0-beta.6` to `from: "4.0.0"`, `OCCTSwiftInteraction` `3.0.0-beta.6 -> 3.0.0`, `OCCTSwiftMesh` `1.7.6-beta.4 -> 1.7.6` and `OCCTSwiftIO` `2.0.0-beta.4 -> 2.0.0`. A range with no pre-release bound never resolves a pre-release, and the kernel assets live on non-semver tags (`kernel-8.0.2-c1`), so the exact pin is no longer needed. Resolved from the published URLs the build succeeds and all 102 tests pass (99 in 13 suites, 3 in 1) with no expectation changed. Two OCCTSwift 4.0.0 behaviour changes reach `occtkit` users and no test pins them: `Shape.analyze` (`heal`, `graph-validate`) reports `gapCount` 0 and `isHealthy` true for a shape with unordered wires such as a box, where it reported 24 gaps (OCCTSwift#3086), and `pattern --kind circular` with a partial `--total-angle` puts its last copy at the angle (OCCTSwift#3356); the cookbook says so. Floors recorded in [the dependencies reference](references/dependencies.md).

## 2026-10-09 (feat/55-edge-convexity)

* **Update**: Finished #55. The issue asked for per-edge `convexity` and `dihedralAngle` in the graph
  exports. Commit d95999b ("closes #54, #55") delivered convexity on face *adjacency* in `graph-ml`
  (the gAAG form) and closed only #54, because GitHub needs a keyword per issue; #55 stayed open and
  unlabeled. This adds the per-edge half: `EdgeClassifier` maps `Shape.edgeConcavities()` onto graph
  edge indices by identity (`findNode`), reports convex, concave, smooth or unknown plus the interior
  dihedral angle in radians, and the JSON exporter (schema 1.1.0, keys absent without the source
  shape) and `graph-ml`'s `edges[]` carry it. Edges not between exactly two faces are `unknown`: the
  kernel labels a boundary edge "tangent", which would be wrong to repeat. The SQLite export is
  unchanged.

## 2026-10-07 (fix/deterministic-verb-capture)

* **Update**: Replaced the fd-1 redirection the verb tests used to capture JSON. One CI run on an
  otherwise green tree failed with "Garbage at end around line 271": Swift Testing prints its
  progress lines to the same descriptor from other threads, and the old `emitJSON` wrote the object
  and its newline as two writes, so a runner line could land inside a capture glued to the closing
  brace. `GraphIO` gains an optional task-local `jsonSink` (nil in production, output unchanged), and
  `emitJSON` now writes object and newline together. `VerbHarness` binds the sink, so a capture is
  private to its test. `CaptureIsolationTests` hammers fd 1 from another thread while capturing 300
  times: it fails the old harness 5 of 5 (the process crashes inside `NSFileHandle`) and passes the
  new one 5 of 5. Earlier fixes (a lock, line filtering by runner mark) treated the symptom; this
  removes the shared descriptor.

## 2026-10-07 (fix/129-reconstruct-nonsolid-warning)

* **Update**: Traced #129 to the kernel. OCCTSwift's `FeatureReconstructor.applyRevolve` revolves the
  closed wire, and `BRepPrimAPI_MakeRevol` on a wire yields a shell; a solid needs the planar face the
  wire bounds. The same code is on OCCTSwift `main`, and nothing tracked it, so it is filed as
  SecondMouseAU/OCCTSwift#3139 with the proposed fix. Here, `reconstruct` no longer reports success
  silently on a result with no solid: the response gains an additive `warnings` array (the field
  `boolean` and `heal` already use). #129 stays open until the kernel fix lands and the
  `withKnownIssue` marker comes off.

## 2026-10-07 (fix/128-graph-rebuild-root)

* **Update**: Fixed #128. `graph-compact` and `graph-dedup` threw on every input because
  `GraphIO.rebuildShape` rebuilt from `BRepGraph.rootNodes`, which are assembly Products and are empty
  for a graph built from a shape by design (OCCTSwift's `BRepGraph(shape:)` creates no Product). The
  issue's first reading, an upstream regression, was wrong; the OCCTSwift docs state the contract and
  point at `findNode(for:)` for the topology root. `rebuildShape(from:root:)` now takes the original
  shape and uses that, which still resolves after `compact()` and `deduplicate()`. The JSON and SQLite
  exporters keep reporting `rootNodes`, which is what that field means upstream, so their `roots` stay
  empty for shape-built graphs.

## 2026-10-07 (chore/occtswiftio-beta2)

* **Update**: Moved the OCCTSwiftIO floor from `2.0.0-beta.1` to `2.0.0-beta.2` and the lockfile pin from
  39abfc9 to 2eee626. Upstream re-pointed the published beta.1 tag, which broke SwiftPM's recorded
  fingerprint on machines that had resolved the first commit (OCCTSwiftIO#46); beta.2 is the same tree
  under a tag that has only ever pointed at one commit. The lockfile was produced in a clean clone with
  `swift package update occtswiftio`, so only that pin and `originHash` changed.

## 2026-10-07 (docs/ci-branch-protection-applied)

* **Update**: Merged #127, #130 and #131, then applied branch protection to `main` requiring `tests`,
  `build-all`, `lockfile`, `integration`, `verbs`, `code-style` and `policies`. Also fixed
  `run-identity-check.sh`, which failed once in CI on `rm: Directory not empty` because it waited for
  the killed run's leader but not its descendants; it now waits for the whole process group and fails
  loudly if the group never exits.

## 2026-10-07 (ci/regression-integration)

* **Update**: Hardened CI. Dropped the `paths:` filters on pull requests so required checks always
  report, added concurrency cancellation, nightly runs of `tests` and `integration`, a `build-all`
  job (the deprecated standalone targets were built by nothing), and a `lockfile` job. Replaced
  `recipes.yml` with a blocking `integration.yml`: its `continue-on-error: true` made the job report
  success even when a recipe failed, so its green history proved nothing; all 7 recipes pass, so
  promoting it is safe. Added `Scripts/serve-check.sh` for the `--serve` envelope contract, which
  lives in `Serve.swift` (moved out of `main.swift` by #126) and cannot be unit-tested in-process, and proved it fails under three
  injected defects. Added `.swift-format`'s `shouldGroupImports` key: swift-format 604 rejects the
  repo's config without it, and CI installs the latest release, so the next code-style run could
  have failed with no commit here. `main` still has no branch protection, so the gates are advisory
  until a rule requires them. See [CI gates](references/ci.md).

## 2026-10-07 (test/verb-coverage)

* **Update**: Added in-process test coverage for 28 of 29 verbs (`render-preview` is exempt, no Metal
  on CI), up from 5, through a shared `VerbHarness` and a `RegistryCoverageTests` guard that
  fails when a registered verb has no test. Every new test, and the pre-existing #111, #116, and
  #118 regression tests, was run against a deliberately broken subject per
  [prove-the-test-fails](policies/prove-the-test-fails.md). That surfaced two real bugs, now
  tracked and marked `withKnownIssue` so the suites go red when they are fixed: #128
  (`graph-compact`/`graph-dedup` fail on every input, `rootNodes` is empty) and #129 (`reconstruct`
  revolve returns a bare Shell). It also exposed two weak existing assertions in
  `AAGFaceIndexTests` (in-range checks that a leaked occurrence index still satisfied), now exact,
  and corrected the `hole` and `extrude` field names in `docs/reference/composition.md` and the
  reconstruction cookbook, which did not match the decoder.

## 2026-10-07 (chore/okf-0.2-prove-the-test-fails)

* **Update**: Migrated the bundle to OKF 0.2 with the `okf` CLI (`okf migrate --to 0.2 --write`,
  `okf sources --write`): `okf_version: "0.2"` in `okf/index.md` and `ecosystem.yml`, `timestamp`
  replaced by `generated: { by, at }` with `by` derived from git, and `okf-format.md`'s citation
  lifted into `sources`. No `verified` entries were added, since a migration checks nothing.
  `okf validate --strict` passes. Adopted the ecosystem-wide
  [prove-the-test-fails](policies/prove-the-test-fails.md) policy from OCCTSwift (now nine
  policies) and added a "Proven to fail" row to the PR template. Reduced `CLAUDE.md` from 141 long
  lines to the 0.2 router layout, moving the target and verb narrative to
  [`references/occtkit-architecture.md`](references/occtkit-architecture.md) and the dependency
  floor history to [`references/dependencies.md`](references/dependencies.md), unchanged apart
  from two em-dashes. Corrected `CLAUDE.md`'s stale "No tests exist".

## 2026-08-20 (fix/122-occtswiftinteraction-migration)

* **Update**: Migrated `occtkit`'s `OCCTSwiftTools` and `OCCTSwiftAIS` dependencies onto
  `OCCTSwiftInteraction` (#122), the package the two merged into alongside `OCCTSwiftCADKit`
  (SecondMouseAU/ecosystem#42/#43). SwiftPM enforces target-name uniqueness across the whole
  transitive graph before per-consumer product pruning, so any consumer needing both this repo
  and `OCCTSwiftInteraction` directly (OCCTMCP, for OCCTMCP#182) hit a hard resolution error, not
  a version conflict, until this repo repinned. Per `OCCTSwiftInteraction`'s `docs/MIGRATION.md`,
  this is a manifest-only change: replaced the two `occtDep` entries with one
  `occtDep("OCCTSwiftInteraction", from: "0.1.0")` and repointed both products' `package:` label;
  `import OCCTSwiftTools` / `import OCCTSwiftAIS` lines are unchanged since each stayed its own
  target inside the merged package. Regenerated `Package.resolved` from an isolated, sibling-free
  clone (per the lesson below), confirmed both a local sibling build and the sibling-free remote
  build compile, and confirmed `swift test` (12/12) and `Scripts/recipe-check.sh` (7/7) pass.
  Updated `CLAUDE.md`, `README.md`, `docs/guides/architecture.md`, and `okf/index.md` to describe
  the new package.

## 2026-08-19 (fix/stale-package-resolved-post-3.0.0)

* **Update**: Released OCCTSwiftScripts v1.6.2 (#118/#119) once the cohort (`OCCTSwiftTools`
  v1.6.4, `OCCTSwiftMesh` v1.7.5, `OCCTSwiftIO` v1.7.8, `OCCTSwiftAIS` v1.3.2) shipped
  OCCTSwift-3.0.0-compatible releases, but `main`'s `tests`/`verbs` CI stayed red with the exact
  break the release had already fixed. Root cause: `Package.resolved` was stale from before the
  2.0.0 bump (`occtswift` at `1.17.0`, `occtswiftais` at `1.3.1`), and SwiftPM's resolver kept the
  broken `1.3.1` pin because it still satisfied every *manifest-declared* range, even though its
  actual source doesn't compile against 3.0.0. Fixed in #120 by regenerating `Package.resolved`
  from an isolated `/tmp` copy with no local sibling checkouts nearby (forcing genuine remote
  resolution instead of this repo's usual path-dependency substitution), verified clean there via
  `swift package resolve` + `swift build --product occtkit`, then merged. `main`'s `tests`/
  `verbs`/`recipes` all green on the resulting HEAD.
* **Update**: Recorded the lesson in the 3.0.0 decision entry: "leave `Package.resolved`
  untouched while blocked" is correct only until the cohort actually catches up: refreshing it
  deliberately afterward (via a real, sibling-free resolution) is then a required follow-up step,
  not optional cleanup, since CI never gets a fresh-lockfile start on its own.

## 2026-08-19 (chore/118-occtswift-3.0.0)

* **Update**: Bumped the OCCTSwift floor to 3.0.0 (#118), a correctness/consolidation major (OCCT
  itself stays at 8.0.1). Two breaks: `Selector.SubShapeType.compsolid` -> `.compSolid` needed no
  source change (this repo already used the surviving `ShapeType.compSolid` spelling); six
  bounding-box accessors (`Shape.bounds`/`.size`/`.center`, `Wire.bounds`, `Edge.bounds`,
  `Face.bounds`) became `Optional` instead of fabricating `(0,0,0)-(0,0,0)` for a shape with no
  bounding box. Fixed every call site: `QueryTopology.swift`, `LoadBrep.swift`,
  `MeasureDeviation.swift`, `RenderPreview.swift`, and `Metrics.swift` now throw a named
  `ScriptError` on a `nil` bounding box; the two recipe edge-selector predicates
  (`01-mounting-bracket`, `03-pipe-flange`) return `false` on `nil` rather than fabricate a match.
  Added `Tests/OcctkitCommandTests/OptionalBoundsTests.swift`, constructing a genuinely void
  shape (two disjoint boxes' intersection) to regression-test the throw path directly.
  `swift build`/`swift test` (12/12) clean and all 7 recipe smoke tests match their reference
  `output.brep` exactly (`Δvol 0.00e+00`).
* **Creation**: Recorded the occtswift-3.0.0-floor-bump-blocked-on-cohort-releases decision: this
  repo's own bump is complete and verified, but OCCTSwiftTools/Mesh still cap `occtswift` below
  3.0.0 and OCCTSwiftAIS has 3 of its own unfixed `.bounds` sites, so even a local sibling build
  fails past that point (verified by a temporary, reverted local-only patch to AIS), a stricter
  blocker than the 2.0.0 bump, which only blocked remote/CI resolution.

## 2026-08-10 (chore/bump-occtswift-2.0.0)

* **Update**: Bumped the OCCTSwift floor to 2.0.0 (#111), a correctness major with 17 breaking
  changes. Fixed two real breaks found by auditing every OCCTSwift call site against the full
  break table, not just the issue's own first-pass grep: `ShapeAnalysisResult.selfIntersectionCount`
  removed (#763) forced `Heal.swift`/`GraphValidate.swift` onto the real, opt-in
  `hasSelfIntersection`/`selfIntersecting: Bool?` check; AAG building nodes from face
  occurrences rather than distinct faces (#642) silently broke the `face[N]` alignment
  `FeatureRecognize.swift`, `GraphSelect.swift`, and `GraphML.swift` each document for their own
  AAG-derived output, fixed by resolving through the new `AAGNode.distinctFaceIndex` bridge.
  Added `Tests/OcctkitCommandTests/AAGFaceIndexTests.swift`, a real regression suite against a
  split-box-compound fixture, verified to fail if the fix is reverted.
* **Creation**: Recorded the occtswift-2.0.0-floor-bump-blocked-on-cohort-releases decision:
  this repo's own bump is complete, but a fresh clone cannot resolve the dependency graph from
  remote until OCCTSwiftIO (and likely Tools/AIS/Mesh) ship a 2.0.0-compatible release.

## 2026-08-05 (fix/105-bracket-fillet)

* **Update**: Fixed recipe 01's inside-corner fillet, which had never applied (#105).
  `prism.concaveEdges()` returns the wrong two edges on this shape (top-cap boundary
  segments bounded by the 5 mm leg thickness), not the one true reentrant edge (bounded
  only by `legLength - thickness`, 45 mm). `filletRadius = 8` was infeasible for the wrong
  edges and a `?? prism` fallback hid the resulting `nil`. Now selects the true edge
  geometrically with `Shape.edges(where:)`; the same `filletRadius = 8` now applies,
  adding 549.38 mm3 (matches the analytic `r² · (1 - pi/4) · width` prediction exactly).
  Also fixed `recipes/06-fan-blade`'s `blade.union(hub) ?? blade`, the same pattern found
  dormant during the `??`-fallback audit #105 requested (the union has never actually
  failed; behaviour is unchanged).
* **Creation**: Recorded the concave-edge-classifier-can-select-wrong-edges decision.

## 2026-08-05

* **Update**: Fixed two cookbook recipes that emitted shells while documenting themselves as
  solids (#100). `03-pipe-flange` revolved a wire, `02-helical-spring` swept one. The flange's
  shell was also silently under-cutting its bolt circle: it removed only one third of the
  material it should have, so two thirds of each bolt hole was left unfinished. Hardened `Scripts/recipe-check.sh` to assert `solidCount`, and fixed a bug there that
  made every check it performed decorative.
* **Creation**: Recorded the wire-sweep-factories-are-not-symmetric decision.
* **Creation**: Recorded the errexit-is-suppressed-in-or-context decision.
* **Update**: Fixed recipe 03's chamfer, which had never applied (#103). `chamfered(distance:)`
  bundles all edges into one operation and a full revolve always contributes unblendable seam
  edges, so the call returned nil and a `??` fallback hid it. Now selects the OD and raised-face
  rim explicitly.
* **Creation**: Recorded the revolve-seams-cannot-be-chamfered decision.
* **Update**: Recorded that OCCTSwift#695, the concaveEdges/convexEdges reentrant-edge
  misclassification, will not be backported to 1.x. A backport was built and merged upstream
  (PR #700, tests green) then reverted for what it costs the 2.0.0 release branch. The geometric
  edge selection in recipe 01 is therefore permanent while this repo is on the 1.x line, not a
  stopgap awaiting a patch release.

## 2026-08-04

* **Update**: Deduplication pass for issue #82. Moved `readFile`, `decodeJSON`, `valueAfter`,
  `value`, `parseVec3` and `vec3` into `GraphIO`, removing 44 copied helper definitions across
  `Sources/occtkit/Commands/`. Single-sourced the verb inventory from `Registry.all` via a new
  `occtkit --verbs` flag, fixing a `make install` bug that silently omitted `graph-select`.
  The verb list appeared in ten places and five had gone stale; corrected them.
* **Creation**: Recorded the single-source-verb-inventory decision.
* **Update**: Fixed `occtkit run` failing in any checkout not named `OCCTSwiftScripts`
  (#98). The generated workspace manifest hardcoded the package identity, but SwiftPM derives a
  path dependency's identity from the directory basename. Added `Scripts/run-identity-check.sh`
  and wired it into the `verbs` workflow.
* **Creation**: Recorded the swiftpm-path-dependency-identity decision.
* **Update**: Consolidated the two knowledge bundles into one. `okf/` is now the single
  knowledge store. Migrated the open-source-boundary policy, the OCCTStudio commercial-app
  relationship, and the OKF format reference out of the older `docs/knowledge/` bundle, then
  removed it. Updated the OCCTStudio link to `SecondMouseAU/OCCTStudio` after the org migration.
* **Update**: `CLAUDE.md` now points at `okf/index.md` and lists the mandatory policies inline.
  It previously referenced only `docs/knowledge/`, so the four mandatory policies were not
  reachable from the always-loaded quick reference.

## 2026-07-26

* **Creation**: Recorded the search-before-building policy.

## 2026-07-24

* **Creation**: Recorded the writing-style policy (no em-dashes, banned hedge and sycophancy
  words).

## 2026-06-27

* **Creation**: Recorded the context-first documentation-lookup policy and the docs-current
  policy.

## 2026-06-22

* **Creation**: Added the OKF knowledge catalog (`ecosystem.yml` plus `okf/`).

## 2026-06-18

* **Creation**: Initialised the first knowledge bundle (at `docs/knowledge/`, since superseded
  by `okf/`).
* **Creation**: Recorded the open-source-boundary policy and the relationship to the downstream
  commercial app (OCCTStudio), which consumes the `reconstruct` feature-graph IR.
