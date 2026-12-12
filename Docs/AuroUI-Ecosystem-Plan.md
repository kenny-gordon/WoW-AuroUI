# AuroUI ecosystem rebuild

> **Superseded for process and order** by [BuildPlan.md](BuildPlan.md). This
> file keeps the original goals, naming and licensing background. Where the two
> differ, follow BuildPlan.md.

## Goal and decisions

Build a new, modular WoW UI ecosystem based on lessons from EverSuit, not a bulk rename. Aim for EverSuit feature parity incrementally, selectively reusing proven implementation only where appropriate. The first supported and validated client is WoW: Forever; review other clients separately before claiming support. Start with fresh settings in `AuroEngineDB`, with no EverSuit data import or wire compatibility. EverSuit will be disabled locally; no special dual-suite runtime guard is required.

The user, as copyright holder, authorizes renaming and reuse of EverSuit code and requests an AuroUI-specific license. Preserve applicable third-party copyright and license notices, including LibBullz's MIT notice. The existing EverSuit license forbids renaming; do not silently carry that restriction into the new project or alter the existing project's license.

## Project layout and names

Use the requested `AuroUI` development folder under the current workspace:

```text
AuroUI\
  WoW-LibAuro\              separate library project and its tests
  WoW-AuroUI\               suite source, docs, tools and tests
    AuroEngine\             shared runtime and pinned embedded LibAuro
    AuroFrames\             independent installable addon
    ...                     remaining independent addon folders
```

These are source folders, not a directly installable `AddOns\AuroUI` hierarchy. Package the full suite as a ZIP with addon folders at archive root; each standalone module ZIP includes `AuroEngine` and the selected module. Preserve each module's ability to run with the engine without depending on another module.

**Modularity is a core product requirement:** AuroEngine must run on its own, and every module must work with AuroEngine whether installed alone, alongside any selected subset of other Auro modules, or as part of the complete suite. No module may require another module, its frames, saved state or geometry. Optional integrations must degrade cleanly when their counterpart is absent. Each module owns its own settings and positioning; defaults should work in both standalone and bundled layouts. Installing or removing a module must not break the others.

**Maintainable design is a core product requirement:** Avoid spaghetti code by defining clear ownership and narrow, documented contracts between the engine, library and modules. Keep dependencies explicit and one-directional; separate data, behavior and presentation where useful; keep event flows and state changes traceable; and report failures explicitly. Prefer small, cohesive components and existing shared helpers over duplicated logic, giant multipurpose files, hidden cross-module coupling or speculative abstraction. Review changes for these boundaries and test the behavior at integration points, not merely individual helpers.

`WoW-LibAuro` is a distinct source project; embed a pinned, verifiably identical release snapshot in `AuroEngine`, with an explicit update workflow and licenses. No remote creation or publication is implied by this plan. The current workspace `.gitignore` ignores unlisted top-level directories, including `AuroUI`; explicitly decide and document local source control for each new project rather than assuming the existing repository tracks either project or accidentally nesting repositories.

Names: `AuroEngine`, `/auro`, `AuroEngineDB`, and communication prefix `AUROUI`. Rename the separate library's LibStub identities to `AuroThrottle-1.0`, `AuroComm-1.0`, `AuroCodec-1.0`, `AuroEvents-1.0`, and `AuroClient-1.0`. Build the following modules: `AuroFrames`, `AuroPlates`, `AuroBars`, `AuroBags`, `AuroTips`, `AuroAlts`, `AuroGuild`, `AuroFishing`, `AuroMaps`, `AuroPanel`, `AuroChat`, `AuroClick`, and `AuroMeter`.

## Phased implementation

1. **Establish source and acceptance baseline**
   - Inventory EverSuit features, module options, saved data, commands, integration points, supported Forever behavior, tests, and current known gaps. Turn this into a traceable parity checklist and first-run/standalone acceptance cases, rather than assuming an addon-name mapping establishes parity.
   - Create the two project skeletons, ownership boundaries, contributor documentation, suite-specific license and correct retained third-party notices. Decide how each source project is tracked without modifying or replacing EverSuit. Pin the LibBullz source revision used as the basis.
   - Set initial TOC client metadata deliberately for Forever and define a versioning/release policy. Do not promise other clients or in-game certification based on TOC declarations.

2. **Build and validate LibAuro**
   - Derive the independent library project from `WoW-LibBullz`, retaining its dependency order, functionality, MIT notices, test assets, and credit. Rename its public library registrations, internal references, standalone addon metadata, examples, documentation, package metadata and tests consistently; avoid changing unrelated third-party libraries such as LibStub.
   - Verify names, shared-instance behavior, safe concurrent embedding, communication limits, authorization, errors, throttling, client feature detection and library tests. Record and address any behavior differences introduced by the new identities. Provide a pinned, repeatable embed into AuroEngine.
   - LibBullz documentation says its libraries have mock tests but no in-game client validation; make real Forever validation an explicit release gate rather than treating mocks as proof.

3. **Implement AuroEngine vertical slice**
   - Design a small, documented module API and lifecycle with explicit responsibilities and dependency direction; implement safe startup, combat-aware protected setup, failure reporting, independent module registration and `/auro`. Keep module-owned UI and layout positions independent of other module frames.
   - Implement fresh `AuroEngineDB` profiles and necessary settings, layout/movers, appearance/media and shared primitives as vertical slices needed by modules. Do not import or modify EverSuit data. Preserve gameplay information and accessible Blizzard functionality.
   - Integrate LibAuro through its documented APIs rather than assuming `LibEverComm` is drop-in compatible. Register a single `AUROUI` AuroComm endpoint and route typed messages centrally, with explicit protocol versions, per-message authorization and bounds, clear failure handling, and safe lifecycle cleanup. Use library version support where appropriate; keep guild sharing opt-in and validate peers. Assess AuroEvents prefix ownership before adding any event bus; do not register the same prefix twice. EverSuit's E2 and BullzComm's W1 formats do not interoperate, so there is no implicit cross-suite sharing.

4. **Rebuild modules in dependency-aware increments**
   - Start with a representative end-to-end module and engine capabilities it needs; then deliver the remaining named modules in coherent batches. Use the parity checklist to select ordering, surface choices and record intentional differences before removing or redesigning existing features. Organize each module around cohesive responsibilities and review interactions for hidden coupling or tangled event flow.
   - Preserve module independence, per-module settings, combat/taint safety and Blizzard gameplay information. Build `AuroClick` around the engine's frame registration rather than taking ownership of unit frames; keep `AuroFrames` responsible for its own frames. Implement secure fishing actions and guild sync only when their required engine/library contracts are ready.
   - Verify each module alone with AuroEngine, in representative partial combinations, and in the suite; address interoperability among Auro modules without introducing direct module-to-module dependencies. Check optional integrations with their counterpart both present and absent.

5. **Tests, packaging and documentation**
   - Establish focused offline tests for library identities and embed order, fresh database persistence, lifecycle and combat deferral, `/auro`, communication authorization/routing/error paths, and each delivered module's actual behavior. Adapt reusable EverSuit mock scenarios as appropriate, while retaining provenance and testing behavior rather than renamed constants.
   - Test engine-only, each engine-plus-one-module configuration, representative small combinations, and the full suite, including adding or removing modules across reloads. Cover first run and reload, default geometry, secure/combat paths, and user-facing flows. Verify new SavedVariables, globals, frame names, slash aliases, callbacks and prefixes do not unintentionally collide with EverSuit or other addons, even though simultaneous operation is not promised.
   - Create deterministic suite and per-module packages; validate TOC references, dependencies, licenses, version consistency, the pinned library snapshot, and archive-root layout. Include all required addons and no dev or source-control files. Document installation, disabling EverSuit, no data/protocol migration, configuration, library update procedure, and supported-client limitations.
   - Run the complete relevant offline suites and package checks, then perform and record real Forever smoke tests for startup, reload/persistence, module standalone behavior, settings, combat/secure actions, and communication between two clients. Document untested functionality and blockers; release readiness requires the stated in-game checks.

## Notes and checkpoints

- Preserve EverSuit and its existing releases; neither overwrite its source nor change its saved variables.
- The existing suite has separate version and guild prefixes; the chosen `AUROUI` endpoint requires deliberate typed routing, not a search-and-replace. Library prefix registration is exclusive within an instance.
- Current EverFishing has extra client-specific manifests; those are reference material only until broader client support is reviewed.
- Detailed UI defaults, visual identity, prioritization and any parity exceptions should be agreed during the relevant phase rather than invented in advance.

## Tracked todos

1. Inventory source behavior and define parity acceptance.
2. Establish independent project structure, licensing and release policy.
3. Build, rename and validate LibAuro with reproducible embedding.
4. Implement and verify the AuroEngine vertical slice.
5. Rebuild and validate all named modules in increments.
6. Complete packaging, documentation, offline regression and real-client release validation.
