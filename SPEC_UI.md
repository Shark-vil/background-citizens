# Background NPCs UI/UX specification

This standard applies to the current addon's player and administrator interfaces. **MUST** marks a requirement, **SHOULD** a default that needs a reason to depart from, and **MAY** an option. The named components below belong to the [settings menu](docs/systems/menu.md). Other surfaces, including the classic Spawn Menu panels, MUST respect their host's interaction conventions while following the same rules for clarity, access and verification.

## Place a setting

Start with the player's task. A beginner MUST be able to see what is active, what they can change and where to get help. Experienced users MUST have direct access to detailed settings without completing setup. Administrators MUST be able to distinguish personal changes from changes affecting the whole server.

| Sidebar group | Where a player starts |
| --- | --- |
| Getting started | Overview (`general`) shows state and routes to setup, population and help. Keep these routes after dismissing introductory content. |
| Gameplay | Population (`crowd`) owns density, population scale and ghosts. NPC types (`actors`) follows Population in the admin sidebar and owns individual limits and equipment. NPC behavior (`behavior`) owns modes and reactions. Spawning (`spawn`) owns appearance and relocation. Navigation (`navigation`) owns providers and map data. Modules & integrations (`modules`) owns optional systems and dependencies. |
| Settings | Performance (`performance`) links to workload controls. Sound & speech (`sound`) separates conversations from local audio. Personal settings (`client`) owns interface preferences. |
| Maintenance | Tools & diagnostics (`tools`) puts troubleshooting before administrator tests, advanced debugging and recovery. |
| Additional | Other works (`other_works`) stays visually secondary to the selected page. |

1. **MUST** check the existing binding, callers, scope and dependencies before adding a control. Give it one primary location. Use `page:Link` for related tasks when the destination is available. A shortcut that also edits a value MUST share its validation, permissions and live state.
2. **SHOULD** put common decisions first in a named `page:Section`. Add a page only for a distinct task that no existing section serves. Keep related module details one Configure action away. Preserve searchable child pages and direct routes.
3. **MUST** distinguish advanced tuning, experimental behavior and developer tools. Explain observable effects and known limitations. Use `page:Fold(id, title, help, function(body) … end)` for expandable content with a stable, unique ID. Keep useful summaries visible, such as an NPC type's enabled state and limit. Guard restricted headings as well as their contents.
4. **MUST** distinguish an unavailable administrator action from an overridden personal preference. Withhold unauthorized actions. Keep overridden preferences visible and locked, explain who controls them and refresh affected views, including setup, when ownership changes.

## Build a readable layout

- **MUST** reuse the scaled Roboto fonts in `cl_menu.lua`. The `BGN.Menu.` roles include `PageTitle` (24), `Section` (17 bold), `Body` (18), and `Nav`, `Value` and `Small` (16) before scaling. Use weight and space for hierarchy. Never shrink translated text to fit.
- **MUST** draw from the current `Menu.colors` palette. Use `bg`, `sidebar` and `surface` for layers, `text` and `muted` for copy, `on_accent` over `accent`, `nav_active` for selection, `track` and `knob` for controls, and `warn` and `danger` for consequences. Keep both themes restrained. Avoid decorative layers and motion that compete with the active task.
- **MUST** check normal, hovered, selected, focused and disabled states against their actual backgrounds in both themes. Pair color with text, shape or position. Lock reasons and essential instructions MUST remain readable. **SHOULD** target at least 4.5:1 for normal text and 3:1 for essential control boundaries and indicators.
- **SHOULD** align labels and descriptions on the left and controls on the right. Follow the builder's base row padding (16 horizontal, 14 vertical) and standard action size (32 high, at least 88 wide). **MUST** use `Menu.Scale()` for custom dimensions and measure translated text with the active font. Preserve `bgn_cl_ui_scale` as a multiplier displayed as a percentage.
- **MUST** reserve space for badges and scrollbars, wrap with `Menu.Wrap`, and stack controls below copy when space runs out. Reflow on resize, language and scale changes. Long content MUST scroll with every action reachable, including wizard navigation and dialog cancellation.

## Choose a control

The following interaction requirements are mandatory for the relevant component.

| Component | Required behavior |
| --- | --- |
| Button or icon | Use a verb naming the action. Reserve primary emphasis for the main decision and danger styling for destructive actions. Give icon buttons localized tooltips. Use a visible Configure label for module details. |
| Toggle | Bind one independent on/off state. Match the label to the actual polarity, including inverted ConVars. Show dependency status separately. An enabled integration or a local detection badge alone cannot establish server support. |
| Slider and numeric entry | Show units and explain special values at the control. Preserve bounds, `opts.decimals`, the separate typed maximum `opts.limit` and stored units per displayed unit (`opts.cvar_scale`). Test typing beyond the track and round trips through storage. Commit a drag on release. |
| Segmented choice | Use `page:Choice` for mutually exclusive values. Wrap whole options and retain visible selection. Keep independent gameplay modes separate. Show Custom when the applicable values match no preset. |
| Expandable section | Use the header itself for disclosure. An independent switch on the right MUST change only its setting. Clicking the rest of the header MUST only expand or collapse the group. Animate height in place, keep the header stable where scrolling allows and distinguish expanded cards with spacing, an accent and a directional indicator. Preserve expansion across rebuilds. Filtering must leave groups unchanged until the user follows a result. |
| Description or tooltip | Put scope, prerequisites, units and consequences beside the setting. Tooltips MAY add detail. Essential information must be available without hover. |
| Confirmation | Use the shared confirmation flow for destructive operations. Name the target, scope and what will be lost. Cancel and Escape must dismiss the active prompt without executing the action. |
| Feedback | Reflect current values and use existing notifications sparingly. A local edit or transmitted request is insufficient evidence of server acceptance. Avoid repeated notices during dragging or rebuilding. |

Explain immediate effects before the user acts. For example, Population and setup MUST warn that changing the global NPC limit can recalculate individual quotas. Closing setup does not undo applied changes.

## Keep search, help and localization connected

- **MUST** preserve Ctrl+F, readable page and section breadcrumbs, and keyboard navigation to results. Following a result MUST reveal the matching setting inside any closed group without activating it. Preserve Escape priority for prompts and search. New controls MUST have a visible keyboard focus state where keyboard input is supported.
- **MUST** keep labels, descriptions, ConVar names and folded content searchable through the existing builder and normalization. **SHOULD** add common English and Russian symptom aliases when players use different words, such as “stutter” and “фризы”.
- **MUST** keep the header **?** and offline `faq` accessible to every role. Preserve Back to the previous context. Add a question to the relevant topic in `cl_menu_help.lua` and its matching `bgn.menu.faq.<key>` and `.help` entries in both `bgn_help.properties` files. Link to an available page, otherwise retain the answer and explain who can act.
- **MUST** verify instructions against current code, commands and dependencies. Start with reversible checks, change one variable at a time and explain how to compare or restore the result. Label suspected conflicts as hypotheses. Opening help MUST never run a fix. Keep FAQ, menu paths and affected public guides synchronized under [SPEC_DOCS.md](SPEC_DOCS.md).
- **MUST** provide matching keys under `resource/localization/en/` and `resource/localization/ru/` for all built-in player-facing copy. Use existing phrase resolution and complete translatable phrases. Resolve built-in names again after switching language. Use the same term in setup, settings, search and help. **SHOULD** lead with gameplay effects and explain technical terms where they matter.

## Preserve implementation contracts

- **MUST** use the [page registration API](docs/reference/client.md#add-a-settings-page) and shared controls in `lua/background_npcs_core/ui/menu/`. Keep window, navigation and theme behavior in `cl_menu.lua`, reusable rows in `cl_menu_controls.lua` and page composition in `cl_menu_pages.lua` or the owning feature file. **MAY** extract a cohesive workflow when it has its own state or lifecycle.
- **MUST** preserve `bgNPC.Menu.AddPage`, `Menu.ShowPage`, existing IDs or compatible redirects, commands, ConVar names, defaults and saved formats. Read registered actor types, inherited configuration and extension pages dynamically. Preserve classic entry points and third-party builders.
- **MUST** use the existing client and server setting paths. Check availability for direct entry as well as navigation and search. `Menu.IsAdmin()` controls presentation. The server MUST independently authorize and validate every privileged request.
- **MUST** keep construction, visibility probes and search free of writes, command execution and unrelated network requests. Defer expensive content until needed. Builders opting into `skip_filtered` MUST tolerate omitted rows. Avoid registry scans, repeated text measurement and networking in paint callbacks. Clean up owned callbacks and guard delayed work against removed panels.

## Accept a UI change

For interface changes, contributors **MUST** use Universal Modder to exercise the affected workflows in running Garry's Mod. Apply these checks to affected surfaces and their shared callers. Documentation-only edits follow the documentation validation rules without launching the game.

1. **Inspect actual captures.** Cover English and Russian, light and dark themes, default and increased scale, including the maximum for layout changes. Test 1280 × 720 and 1920 × 1080, plus narrow windows and higher resolutions where supported. Record actual dimensions. Inspect long labels, badges, scroll limits, inputs and dialogs. Fix and retest any unintended overlap, clipping or unreachable content.
2. **Exercise navigation.** Open, resize or maximize where supported, restore, close and reopen. Check mouse and keyboard paths, collapsed search hits, FAQ links and return, cancel and persistence. For setup changes, check first start, manual reopening and dismissed introductory content in applicable modes.
3. **Check authority and state.** Test administrator and ordinary-player views, overrides and relevant missing or present dependencies. For permission changes verify actual acceptance and denial with a multiplayer server. `bgn_menu_as_player` checks presentation only. Isolate destructive tests from user data.
4. **Check regressions.** Exercise affected preset, numeric, classic and extension paths. Inspect the console for Lua errors and invalid panels. Add focused [regression tests](docs/systems/testing.md) for changed contracts and run applicable client and server suites.
5. **Record evidence.** Separate source checks, automated results and native observations. Identify blocked cases, reasons and remaining risk. Never mark an untested scenario as passed.

Use the [Xbox Accessibility Guidelines](https://learn.microsoft.com/en-us/xbox/accessibility/guidelines) and [Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/basic/) for readability and input reviews. Use Nielsen Norman Group's [usability heuristics](https://www.nngroup.com/articles/ten-usability-heuristics/) and [progressive disclosure](https://www.nngroup.com/articles/progressive-disclosure/) to review feedback, recovery and navigation depth.
