# Background NPCs: entry point for AI contributors

These rules are mandatory for all contributors and AI agents working on this repository. Apply them proportionally to the task. The goal is maintainable, correct, human-readable software, not the smallest possible line count or the largest possible refactor.

## Project context and scope

Read the mandatory [documentation specification](SPEC_DOCS.md) and [documentation maintenance rules](docs/ai.md) ([по-русски](docs/ai.ru.md)) before changing documentation or public behavior. Start with [project architecture](docs/architecture.md) and [version history](docs/history.md). Consult the relevant subsystem documentation and actual implementation before making changes.

Before creating, modifying, or reorganizing any user interface, read and follow [SPEC_UI.md](SPEC_UI.md). All UI changes must meet its design, architecture, accessibility, localization, and testing requirements.

- Work only with the current version of the project. The Legacy core (`lua/background_npcs_legacy/`), the legacy STools (`lua/weapons/gmod_tool/stools/bgn_legacy_*.lua`) and the legacy entities (`lua/entities/bgn_legacy_*`) are obsolete: do not change or analyze them during normal work unless the user explicitly asks.
- Check the working tree before editing. Preserve unrelated work and keep changes within the user's task. Do not silently revert, overwrite or clean up unrelated changes.
- Prefer the smallest complete, maintainable solution. Do not introduce unrelated features, speculative fixes, broad redesigns or unnecessary abstractions. Record significant out-of-scope findings separately rather than silently expanding the task.
- Do not edit generated `site/` or launch in-game lab fixtures for a docs-only task.
- A requested local commit does not authorize a push or deployment. Do not create branches or commits unless requested or needed by an explicitly authorized workflow.

## Human-readable code (mandatory)

- Optimize source code for human comprehension and maintenance. Concise code is useful only when it remains clear. Do not minimize line count, token count or file count at the expense of readability.
- Prefer explicit, conventional GLua control flow, meaningful intermediate variables and descriptive domain-specific names. Avoid cryptic abbreviations, dense one-liners, nested conditional expressions, clever boolean tricks, compressed loops and chains that hide side effects. Preserve simple idiomatic expressions when they are genuinely readable.
- Give multi-step operations visible steps in execution order. Make success, failure and cleanup paths easy to follow. Use guard clauses where they simplify control flow without hiding important state changes.
- Follow the project's formatting and naming conventions. Use whitespace and logical grouping to separate distinct operations. Avoid unrelated formatting churn.
- A maintainer should be able to understand the purpose and effects of an operation without mentally executing a dense expression or asking an AI to explain it.

## Architecture and responsibility boundaries (mandatory)

- Follow existing project architecture and appropriate object-oriented principles: clear ownership, cohesion, encapsulation and separation of concerns. Do not force classes, inheritance, design patterns or SOLID abstractions where ordinary GLua functions or tables suffice.
- Keep files, modules, classes and functions focused on coherent responsibilities. Do not continuously append unrelated behavior to an existing large file merely because it is convenient. File length alone is not a reason to split a cohesive module.
- Place reusable, domain-independent algorithms and transformations in suitable existing utility/helper modules (for example, shuffling a table). Keep domain-specific decisions with their owning subsystem and keep small, single-use helpers local to that subsystem when this is clearer. Group related utilities by purpose, not by their callers. A helper module must not become a dumping ground.
- Before adding a function, helper or subsystem, search the relevant codebase for existing implementations, including differently named functions with equivalent behavior. Reuse an existing implementation when its contract fits; extend it only when doing so preserves its ownership and existing callers. Consolidate genuinely duplicated logic in the affected scope when safe. Do not duplicate an existing mechanism merely because it lives in another file, or merge superficially similar operations with different contracts. Do not create a generic abstraction solely for hypothetical reuse.
- Extract a named helper or split a module when it clarifies a distinct responsibility, a complex operation or meaningful reuse. Prefer a local helper or an existing cohesive module before creating a new file. Do not fragment straightforward code into trivial wrappers that force maintainers to jump between files.
- Avoid both monolithic files containing unrelated responsibilities and excessive fragmentation into tiny files, classes or services. A single-function file is acceptable only when it has a concrete architectural reason, such as a genuinely independent entry point, realm boundary or separately loadable component. Do not split files merely to meet an arbitrary line or function count. Keep related operations together and avoid unnecessary indirection, wrapper layers and class hierarchies.
- Treat OOP and SOLID as tools for maintainability, not goals in themselves. Apply them where they improve ownership, cohesion, encapsulation or dependency boundaries; do not mechanically apply every principle or pattern. When choosing between designs, favor the one a human can understand and change with fewer unnecessary dependencies and navigation steps.
- Keep dependencies explicit. Respect realm boundaries, load order and existing initialization contracts. Avoid unnecessary globals, hidden shared state, circular dependencies and undocumented coupling.
- Keep ownership of mutable state, entity references, timers, hooks, caches and cleanup explicit. Prefer a single authoritative implementation for each rule or state transition.

## Code comments and contracts (mandatory)

- Add or update concise comments for public APIs, non-trivial functions and methods, hooks, callbacks, and important blocks when their purpose, contract, side effects or constraints are not evident from the name, signature and local context. Apply this to code introduced or materially changed by the task, not indiscriminately to unrelated files.
- Explain what a complex operation accomplishes and why the implementation is arranged that way. Document inputs, return values, failure behavior, side effects, realm restrictions and lifetime assumptions where they are relevant and not obvious.
- For non-trivial hooks, explain the event handled, meaningful return-value semantics and any dependency on ordering or another addon. Explain delayed callbacks and asynchronous boundaries where entity removal or state changes affect correctness.
- Explain engine quirks, compatibility workarounds, invariants, deliberate performance tradeoffs and cache invalidation rules. Make surprising decisions understandable to a future maintainer.
- Use the repository's existing comment and annotation style. Keep comments close to the code they describe. Update or remove misleading comments when changing behavior.
- Do not narrate obvious assignments, loops, arithmetic, getters or self-explanatory calls. Do not generate boilerplate comment blocks, decorative banners or redundant descriptions merely to satisfy a comment requirement. A useful comment is more important than comment coverage.

## Correctness, compatibility and lifecycle

- Trace relevant definitions, callers, hooks and state transitions before changing behavior. Verify assumptions against the actual code and installed dependency contracts where available. Do not invent engine APIs, addon capabilities or test results.
- Preserve existing public APIs, hook return semantics, configuration defaults, permissions, stored data formats and documented compatibility unless the requested change or a confirmed defect requires otherwise. Explicitly document intentional changes.
- Respect GLua SERVER, CLIENT and SHARED execution and synchronization boundaries. Consider nil versus false, NULL and invalid entities, explicit configuration overrides and optional dependencies.
- For affected code, check failure, cancellation, retry, cleanup, entity removal, rebind, delayed execution and reload paths where applicable. Do not let stale references, timers, hooks or caches outlive their owners.
- Use `bgNPC.Assert` for programmer contracts and internal invariants where it fits the existing API. Provide actionable messages. Handle expected runtime failures through appropriate guards, existing logging or fallback paths; do not silently swallow meaningful errors.
- Fix defects at the responsible subsystem rather than masking symptoms with unrelated workarounds. Preserve external ownership and locks when interacting with other addons.

## Performance

- Consider runtime cost in code executed per tick, actor, player, spawn or render pass. Avoid repeated full scans, traces, allocations, configuration resolution, network updates and unnecessary work while a feature is inactive.
- Prefer demonstrably cheaper operations over speculative optimization. Do not sacrifice clarity for micro-optimizations without a concrete reason.
- Reuse existing scheduling and caching mechanisms where appropriate. Any new cache must have clear ownership, invalidation and lifetime rules, including removal and reload when relevant.
- Preserve responsiveness, fairness, timing and existing limits. Do not introduce unbounded work, polling, retries or growing data structures.
- For performance-sensitive changes, use comparable baseline and after-change measurements or reproducible operation counts where practical. Distinguish measured improvements from expected ones and state measurement limitations.

## Documentation maintenance (mandatory)

- Follow [SPEC_DOCS.md](SPEC_DOCS.md) for documentation scope, audience, structure, presentation, technical accuracy, EN/RU parity, and validation. It is the authoritative detailed documentation standard and supplements the repository-wide rules in this file. Keep `docs/ai.md` and `docs/ai.ru.md` consistent with it when maintaining those guides; do not silently resolve conflicting requirements.
- Keep documentation accurate as part of the implementation, not as optional future work. Update affected documentation when public APIs, defaults, behavior, architecture, configuration, integrations, development workflows or meaningful internal contracts change.
- Review whether the task actually requires a documentation change. Do not rewrite unrelated pages, append repetitive summaries or create a new page for every implementation detail.
- Write for a human contributor opening a fresh public checkout. Document purpose, responsibilities, extension points, execution realms, important event flows, contracts and non-obvious constraints. Prefer small runnable GLua examples where examples add value.
- Explain how to use and maintain a system, not every line of its implementation. Use concise prose, tables or short examples when they communicate more effectively. Avoid exhaustive source-code paraphrases, redundant parameter descriptions and inflated documentation.
- Maintain one authoritative location for each contract and link to it from related pages. Update existing pages before creating new ones. Remove or correct obsolete material rather than accumulating contradictory documentation.
- Verify signatures, defaults, paths, realms, examples and behavior against the actual implementation and callers. Do not document speculative behavior as implemented or claim unverified compatibility as proven.
- Keep EN/RU pages aligned, preserve existing documentation URLs and keep MkDocs navigation consistent. Distinguish SERVER, CLIENT and SHARED usage by implementation and synchronization behavior. Preserve accurate historical release notes.
- Public documentation must rely on tracked repository files and ordinary project prerequisites. Do not expose private paths, local test dumps, temporary tools, credentials or extracted third-party contents.
- Validate affected documentation with `python -m mkdocs build --strict` and `git diff --check`. Check relevant links and anchors in both languages. Keep generated output outside tracked changes. Report any validation that cannot be run.

## Testing and verification

- When a task requires a unit test, put it in `lua/background_npcs_core/tests/` (file name prefixed by realm: `sh_`, `sv_`, `cl_`), never in production code.
- Add or update focused regression tests for meaningful bug fixes, changed behavior and important contracts where practical. Prefer existing test infrastructure. When feasible, reproduce the bug before fixing it and verify that the regression test distinguishes old and new behavior.
- Do not weaken assertions, disable tests or alter expected results merely to obtain a passing suite. Change fixtures or expectations only when justified by the intended contract.
- Run checks proportional to the change: relevant isolated suites, syntax checks, `git diff --check`, and native GMod checks such as `bgn_selftest` or `bgn_selftest_cl` when appropriate and available.
- Distinguish source inspection, stub tests, native game tests and unverified assumptions. Never claim successful execution of a check that was not run. Report failures, pre-existing defects, unavailable dependencies and remaining verification limits.

## Efficient execution and delivery

- Read enough context to make a correct change, then implement it. Avoid endless planning, repeated repository scans, speculative analysis and repeated verification without new evidence.
- Scale the process to the task. A small fix does not require a repository-wide audit, new architecture, new documentation pages or a formal report. A complex change requires enough investigation and testing to establish its contracts.
- If a check or dependency is unavailable, perform the remaining useful work and report the blocker. Do not invent results or spend unlimited time retrying an unchanged failing approach.
- Review the resulting diff for readability, scope, correctness, comments, documentation and tests. Stop once the requested work and proportionate verification are complete.
- In the final response, summarize the material changes, intentional behavior changes, checks actually run and unresolved limitations. Keep the report concise and useful; list unrelated findings separately when warranted.

## Skills

- **Ponytail**: use by default when writing, changing, refactoring or debugging code. Build the minimal sufficient implementation, reuse existing code, add no unnecessary architecture.
- **Universal Modder**: use when researching game engines, APIs or resource formats, building non-standard game mechanics, integrating mods or testing in game.
- **Both**: when a task needs game research and code, apply both skills.
- **Be selective**: skip Universal Modder stages a simple task does not need. Do not complicate a solution to follow a formal process.
- Interpret skill minimalism as minimizing unnecessary complexity and work, not minimizing source lines, comments, documentation or necessary responsibility boundaries. If a skill conflicts with the mandatory repository rules above, follow the repository rules within the user's authorized task.
