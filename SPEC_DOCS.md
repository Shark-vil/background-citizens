# Background NPCs: documentation specification

**Status:** Mandatory repository standard for human contributors and AI agents.

This specification supplements [AGENTS.md](AGENTS.md) and defines how documentation is written, organized, verified, and maintained. Apply it proportionally to the task. Project-wide scope, safety, compatibility, testing, and Git rules in `AGENTS.md` remain mandatory. The existing contributor guides ([EN](docs/ai.md), [RU](docs/ru/ai.md)) should explain the project-specific workflow without duplicating or contradicting this standard. If requirements conflict, identify the conflict and resolve it within the authorized scope; do not silently discard a rule.

## 1. Purpose and scope

Documentation is part of the product, not an afterthought. It must help a person achieve a goal, understand a contract, or maintain a system without having to reverse-engineer the addon or ask an AI to explain the source code.

Prioritize, in this order:

1. Technical accuracy and explicit limitations.
2. Practical usefulness for the intended audience.
3. Clear presentation, navigation, and discoverability.
4. Consistency and long-term maintainability.

These rules apply to the VitePress documentation, tutorials, reference pages, README content, and contributor-facing documentation. Apply relevant rules to other maintained documentation surfaces as appropriate. Historical release notes are records, not current instructions; preserve their historical meaning.

Do not change runtime code to make it match inaccurate documentation during a documentation-only task. Report implementation defects separately. Work on the current project version; do not inspect or edit the obsolete Legacy implementation unless explicitly authorized. If a current user-facing feature exposes a legacy mode, document only the supported information verified from the permitted current implementation or clearly identified existing historical material. Never infer legacy behavior from current behavior.

## 2. Source of truth and technical accuracy

- Treat the actual implementation, its callers, registered settings, supported public contracts, and relevant tests as the primary evidence for current behavior. Existing documentation is a useful starting point, not proof.
- Trace configuration registration, defaults, overrides, synchronization, UI bindings, and feature gates where relevant. A setting name alone does not establish its effect.
- Verify commands, ConVars, menu labels and paths, arguments, defaults, return values, hooks, permissions, dependencies, file paths, and execution realms before publishing them.
- Check relevant engine or dependency contracts against installed code or authoritative documentation when necessary. Do not invent Garry's Mod APIs or unsupported addon capabilities.
- Distinguish implemented behavior from planned, experimental, deprecated, optional, historical, and unverified behavior. Do not present an assumption as a guarantee.
- Use precise terminology. Do not interchange NPCs, actors, citizens, entities, or other project-specific concepts unless the implementation actually treats them as equivalent.
- Describe meaningful limitations, side effects, fallback behavior, and configuration interactions where they affect the reader's task.
- If behavior cannot be established, omit unsupported claims or explicitly identify the uncertainty. Do not fill gaps with plausible-sounding details.

## 3. Audience and information architecture

Organize content by reader goals, not merely by the layout of the source tree. The following categories are an information architecture, not a requirement to create a separate directory or page for every item. Adapt them to the existing VitePress structure and real addon capabilities.

| Audience | Primary needs | Typical content |
| --- | --- | --- |
| Players and beginners | Install, configure, and use the addon | Getting started, feature settings, step-by-step tutorials, FAQ |
| Server administrators | Operate and diagnose the addon | Server settings, permissions, commands, performance, compatibility |
| Content creators and modders | Customize and extend the addon | NPC/actor creation, configuration examples, extension workflows |
| Developers and contributors | Understand contracts and maintain systems | API and hook references, architecture, lifecycle, testing, contribution guides |

Keep a clear entry point for each relevant audience. Introduce terminology and prerequisites before relying on them. Do not require ordinary players to read developer documentation or Lua source to perform basic configuration.

Use distinct content types for distinct purposes:

| Type | Purpose |
| --- | --- |
| Getting started / tutorial | Guide the reader through an achievable task |
| How-to guide / FAQ | Answer a concrete question and show how to perform an action |
| Reference | Provide precise, searchable contracts and supported values |
| Explanation / architecture | Explain why a system works the way it does and how its parts relate |
| Troubleshooting | Diagnose symptoms and recover from problems |

A page may combine related types when that is clearer. Do not fragment a coherent subject into tiny pages or produce enormous catch-all pages. Keep one authoritative location for shared technical facts and link to it instead of copying entire sections.

## 4. Writing and presentation

### 4.1 Show, don't just tell

Prefer a verified example, a small configuration snippet, a step-by-step procedure, a useful table, or a simple diagram when it communicates the subject better than prose. Explain what the example does, where to use it, and what result to expect. Examples are instructional content, not decoration.

Use the [official Facepunch Garry's Mod wiki](https://wiki.facepunch.com/gmod/) as a presentation reference for approachable navigation, structured reference pages, and example-driven explanations. Adapt useful ideas to the project's own documentation system. Do not copy third-party page contents, assets, or branding without authorization.

### 4.2 Formatting rules

| Element | Use it for | Avoid |
| --- | --- | --- |
| Headings | Logical sections with descriptive, searchable titles | Skipped levels, vague titles, excessive nesting |
| Paragraphs | Focused explanations and context | Uninterrupted walls of text, repeated introductions |
| Numbered lists | Ordered procedures with one meaningful action per step | Mixing unrelated tasks into a single sequence |
| Bulleted lists | Requirements, alternatives, short grouped facts | Turning every sentence into a bullet |
| Tables | Comparable options, parameters, defaults, commands, troubleshooting | Wide tables full of long paragraphs or nested procedures |
| Fenced code blocks | Copyable commands, GLua, and configuration examples | Unlabeled placeholders, massive source dumps, invalid syntax |
| Inline code | Identifiers, commands, paths, literal values | Formatting ordinary prose as code |
| Notes, tips, and warnings | Important constraints, shortcuts, and consequences | Decorative callouts or marking every statement as important |
| Diagrams and screenshots | Complex relationships, state flows, or UI steps that benefit from visuals | Redundant, speculative, inaccessible, or stale visuals |

Use a clear page title and a short opening that explains the page's purpose. Keep paragraphs focused and place meaningful visual breaks between distinct ideas. Put important answers and common actions before background details. Use descriptive link text rather than "click here".

Prefer clear, direct language. Define project-specific terminology on first use or link to its definition. Avoid marketing prose, filler, repetitive summaries, excessive emphasis, unnecessary emojis, and generic AI-generated introductions. Concise is good; cryptic is not.

Use syntax highlighting where supported. Use Markdown constructs and extensions supported by the actual VitePress configuration and theme. Inspect the configuration before introducing admonitions, tabs, collapsible blocks, Mermaid, custom HTML, or other specialized syntax. Use a plain Markdown alternative if support is unavailable. Do not change the documentation stack or add dependencies merely for cosmetic effects without authorization.

Visual material must have a concrete teaching purpose, meaningful alternative text or equivalent explanation, and a maintained repository-relative reference. Use only authorized assets; never publish private local paths, credentials, or unrelated personal information. Do not fabricate screenshots or diagrams of behavior that has not been established.

## 5. Tutorials and FAQ

Write user-facing guides around actual goals, using searchable titles that reflect the reader's language. Examples of questions to investigate include disabling arrest mode, temporarily disabling the addon, configuring individual features, creating custom NPCs/actors/citizens, restoring settings, and resolving spawning issues. These are candidate topics, not claims that particular mechanisms exist.

A useful tutorial contains, as applicable:

1. Goal and expected result.
2. Prerequisites, required addons, permissions, and relevant mode or realm.
3. Exact ordered actions, including verified menu paths or console commands.
4. A minimal working example when useful.
5. How to recognize success.
6. Common mistakes, relevant limitations, and recovery steps.
7. How to undo or reset changes, when a supported method exists.
8. Links to the authoritative reference and related tasks.

For beginners, explain how and where to enter commands or edit configuration. Distinguish the client console, server console, configuration files, and Lua execution environments. Prefer supported UI instructions for ordinary players when appropriate; provide verified command-line alternatives when useful. Explain persistence and restart/map-reload requirements if they matter.

FAQ answers should lead with the direct answer and provide the minimum actionable steps. Link to a full tutorial for multi-step tasks instead of duplicating it. Do not document imaginary menu paths, settings, reset methods, or commands to complete a template. If a requested action is unsupported, state that clearly and describe only verified alternatives.

## 6. Technical reference requirements

Include the relevant fields below, not empty boilerplate. Group related entries into readable tables or focused sections. Use the exact spelling and case of public identifiers.

| Reference item | Information to verify and document where applicable |
| --- | --- |
| Console command | Name, syntax, arguments, purpose, realm, permissions, effects, usage example |
| ConVar or configuration option | Exact key, purpose, type, actual default, allowed values/range, realm and replication, persistence, overrides, dependencies, when changes take effect |
| Public GLua API | Signature, purpose, realm, parameter types and optionality, return values, failure behavior, side effects, example |
| Hook or event | Name, trigger, realm, argument contract, return semantics, ordering and cancellation behavior, example |
| Data/configuration format | Path or registration mechanism, schema, required and optional fields, defaults, validation, compatible example |
| Extension point | Ownership, registration and load order, lifecycle, compatibility boundaries, minimal integration example |

Do not label internal implementation details as stable public APIs. Clearly distinguish `SERVER`, `CLIENT`, and `SHARED` based on actual execution and synchronization behavior. Document different defaults or effects when they depend on context, rather than inventing a universal value. Explain important distinctions such as absent values, explicit `false`, invalid entities, or special return values where they affect a contract.

### Examples

- Prefer small, complete, realistic examples that a reader can adapt or execute in the stated environment.
- Include required setup, execution location, meaningful inputs, and expected effects. Explicitly identify values the reader must replace.
- Avoid irrelevant scaffolding, unsafe defaults, deprecated interfaces, fabricated output, or examples that accidentally depend on private development fixtures.
- Check GLua examples against actual signatures, realm restrictions, lifecycle, and available dependencies. For persistent or state-changing commands, explain their consequences and reversal when relevant.
- Use a tracked `.lua` file for a complete example shared between locales. Import it in both pages with VitePress's `<<<` syntax so readers see the file used for verification.
- Distinguish a runnable example from illustrative pseudocode. Never claim an example was executed unless it was actually run.

## 7. Architecture and developer documentation

Explain systems at the level a maintainer needs to make correct changes. Cover responsibilities and boundaries, important entry points and dependencies, initialization and cleanup, state ownership, event flows, execution realms, and relevant invariants. Document important performance and compatibility constraints and why non-obvious design decisions exist.

Use diagrams or short flow descriptions when they simplify a complex interaction. Keep diagrams tied to the actual implementation and label significant transitions, not speculative architecture. Link to stable repository-relative source paths when useful; avoid brittle line-number references as the sole navigation mechanism.

Do not turn architecture documentation into a file-by-file or line-by-line paraphrase of source code. Document non-obvious contracts and relationships; leave implementation minutiae in the code and its comments. Keep public reference information in its authoritative location.

## 8. Troubleshooting and compatibility

Organize troubleshooting by observable symptoms. Explain likely verified causes, checks the reader can perform, safe corrective steps, and how to confirm recovery. Distinguish confirmed behavior from hypotheses and give known limitations their proper scope.

For compatibility or performance claims, identify relevant addon versions, dependencies, configurations, or measurement conditions where they matter. Do not promise compatibility with arbitrary addon combinations or claim performance improvements without supporting evidence. Avoid destructive reset instructions as a first step; identify affected data and safer alternatives where applicable.

## 9. Navigation, localization, and publishing

- Preserve existing public URLs and stable page anchors where practical. If pages move, update affected links and navigation, and use the project's existing redirect mechanism if supported. Report unavoidable breaking documentation links.
- Keep VitePress navigation synchronized with the actual page structure. Ensure intended public pages are discoverable from relevant entry points; avoid orphan pages, dead links, and duplicate navigation entries.
- Link related tutorials, reference pages, and explanations in both directions when useful. Use page-level or section-level links rather than repeating full contracts.
- Keep English and Russian documentation aligned in technical meaning, coverage, examples, warnings, and navigation. Use matching relative paths under `docs/` and `docs/ru/`. Translate naturally and keep literal commands, identifiers and filenames. Use the actual localized UI labels when verified and distinguish untranslated labels from their explanations.
- Update both language variants in the same change when applicable. Verify language-switch links and anchors. Do not silently leave one language outdated; report any unavoidable parity gap.
- Public documentation must work from a normal public checkout and ordinary project prerequisites. Do not depend on untracked examples, local absolute paths, private tools, credentials, or extracted third-party content.
- Treat `docs/.vitepress/dist/` as generated output. Never edit or commit it as source. Keep temporary previews, local reference directories, and audit artifacts outside published or committed documentation unless explicitly requested and appropriate.

## 10. Maintenance workflow

### For ordinary code changes

Assess documentation impact before finishing the implementation. Update affected documentation in the same logical change when public behavior, defaults, APIs, hooks, configuration, integrations, architecture, development workflows, or meaningful internal contracts change. Update the authoritative reference and any affected tutorials, examples, FAQ answers, and translated pages. Remove or correct obsolete instructions rather than appending contradictory notes.

Do not create documentation churn for implementation-only changes that do not affect a reader or documented contract. Do not create a new page for every helper, bug fix, or refactoring decision. Update existing pages first when they are the natural home for the information.

### For substantial documentation work

1. Read repository instructions, VitePress configuration, navigation, and affected documentation.
2. Audit the relevant implementation and map documentation gaps, inaccuracies, and reader needs.
3. Plan a coherent structure and preserve existing useful content and URLs where practical.
4. Rewrite in focused, reviewable batches, maintaining English/Russian parity.
5. Validate technical claims, examples, links, navigation, and rendered presentation.
6. Resolve findings and report remaining limitations.

For a repository-wide overhaul or similarly complex task, use an independent read-only subagent reviewer when available and authorized by the task or environment. Have it verify implementation claims and review documentation from a beginner's perspective; separate technical and usability reviews when justified. The primary agent owns the final edits, checks findings against evidence, and prevents concurrent conflicting writes. A subagent review is not a substitute for validation. If unavailable, perform a separate review pass and disclose the limitation when relevant. Routine small edits do not require subagents, a formal audit, or a standalone report.

Follow the Git rules in `AGENTS.md`. Create focused milestone commits only when authorized. Do not commit unrelated changes, generated output, or reference-only material. Do not push or deploy without explicit authorization.

## 11. Validation and completion criteria

For affected documentation, install pinned dependencies with `npm ci` and run the checks from the repository root.

```shell
npm run docs:build
python tools/check_docs_links.py
git diff --check
```

Inspect the staged diff as well (`git diff --cached --check` when staging changes). Keep generated output outside tracked changes. If an existing failure or missing dependency prevents validation, report the exact blocker and complete the remaining feasible checks; do not weaken the configuration to hide failures.

A documentation change is complete when the applicable checks below have been satisfied or explicitly reported as unverified:

- [ ] Claims, commands, defaults, signatures, realms, permissions, and examples match the implementation.
- [ ] The intended reader can identify the answer or follow the procedure without undocumented prerequisites.
- [ ] Formatting supports scanning and understanding; examples and visuals add meaningful value.
- [ ] Existing authoritative content is updated; contradictions, unnecessary duplication, and obsolete instructions are removed.
- [ ] Relevant EN/RU pages, links, anchors, and VitePress navigation are consistent.
- [ ] The build and diff checks pass, or their actual limitations are reported.
- [ ] Changed pages are reviewed in rendered form when feasible, especially after formatting or navigation changes; check readable tables, code blocks, and callouts.
- [ ] No unrelated edits, private material, generated output, or unauthorized runtime changes are included.

Report the material documentation changes, verification actually performed, and unresolved limitations. Distinguish source inspection, static validation, rendered review, and native Garry's Mod testing. Do not launch in-game lab fixtures for a docs-only task or claim native execution that did not occur. If native testing is necessary but not authorized, identify it as unverified rather than expanding the task.

The standard is not measured by page count, number of examples, or amount of formatting. It is measured by whether accurate information is easy to find, understand, use, and maintain.
