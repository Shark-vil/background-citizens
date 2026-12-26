# Voices

NPC phrases are voiced: citizens (calm, fear, the 911 call after the operator answers; a
male and a female take), the police (combat shouts, arrest orders, detention, squad formation calls, siege and hostage-negotiation radio calls, a downed or lost target, wounded
falling back, officer down, luggage warnings, reporting and writing down a body, confiscating a car), gangsters (carjacking) and every conversation line. English and Russian; the police speak through a radio filter.

One nearby witness can thank a player for [help in a fight](wanted.md), at most once per player every ten seconds. The `*_thanks` lines use Qwen voices for police, civilians, medics, thieves, gang members and lone bandits.

## Who plays what

The setting is per player (client only). The server never plays a voice clip: it only tells every client
who says which line, and each client plays it in its own language, or not at all.
Conversations pause for a random 0.4–1 second when the speaker changes.

| Cvar (client) | Default | Meaning |
|---|---|---|
| `bgn_cl_voices` | `1` | `1` voiced, `0` silent; the same conversation clips in both actor modes |
| `bgn_cl_voice_language` | `auto` | language of the NPC phrases and voices: `auto` (the game language), `english`, `russian` |

Open **Sound & speech** (`bgn_menu sound`). The server's `bgn_module_replics_language` still forces one phrase language
for everyone when it is not `auto`.

The police combat shouts (`police_combat`, `police_contact`) fire on every hit and every entry into combat, so
`Actor:Voice` lets one of them through per officer every 20 s (`COMBAT_VOICE_COOLDOWN` in
`actor/components/sh_speech.lua`). Other lines (arrest, officer down, body report) have no cooldown.

Text over the head (`actor/cl_actor_text_say.lua`): a dark plate with the speaker's name in the team color
(police blue, medics green, bandits orange, zombies yellow-green, others grey), an accent bar and the line
wrapped by words. It rises and fades in, fades out at the end and from 600 to 800 units away.

## Lines

The local editor's in-game text field changes the overhead subtitle for the selected language. Saving writes
`config/replics/language/subtitles.lua` under the addon core. Both voice variants share the subtitle. The synthesis
field can override the speech text. While it is empty, both engines use the in-game text. Subtitle changes
load when scripts or the map reload.

Phrases live in `lua/background_npcs_core/config/replics/language/sh_<language>.lua`
(`bgNPC.cfg.replics[id]`). A clip is

```
sound/background_npcs/vo/<language>/<id>/<index>[_f].ogg
```

Lines 7 and 8 of `fear` use the built-in male or female HL2 scream in both languages. They need no OGG files.

`index` is the phrase's place in its table, `_f` the female take (picked by the model's file name: female /
woman / women first, then male / man / men). So the voice-only tables (`police_*`, `gangster_*`, `stare_*`,
`brawl_*`, `call_911`) and conversation tables (`conv_*`) must have the same number of lines, in the same order, in every
language.

```lua
-- text over the head + voice (the index must exist in the English table, the server's)
actor:SayReplic('fear', 3)
-- voice only: each client picks a line; the event sound is a fallback if the clip is missing
actor:Voice('police_arrest_order', 'npc/metropolice/vo/getdown.wav')
-- event sound only (also muted by bgn_cl_voices 0)
actor:Voice(nil, 'npc/metropolice/vo/defender.wav')
```

## Generating clips

`tools/make_voices.py` (optional authoring tool in the source checkout) reads the language files and `config/states/sh_conversations.lua`
and voices only new or changed lines (`tools/voices_state.json`); clips of removed lines are deleted.
In a conversation every participant keeps one voice. The script uses XTTS and dxRevive from an external
MLP G5 authoring environment. See the [local editor README](https://github.com/Shark-vil/background-citizens/tree/dev/tools/local-voice) for its environment and dependencies.

Mono Ogg Vorbis, 44.1 kHz, about 20 KB a clip.

For local Qwen and XTTS editing, run `tools/local-voice/Edit voices.bat`. A voice profile sets the engine,
Qwen seed and prompt, or XTTS voice for all of a character's lines in a scene or a set of variants.
To restart the editor, close its server window before launching it again on the same port.
Each line can have an English Qwen delivery cue for the selected language and voice variant.
In dialogues, Qwen synthesizes each character's lines in one take. Delivery cues refer to the corresponding
paragraphs in that take. Qwen synthesizes each standalone variant separately and uses that variant's own prompt.
The editor can audition a scene from the selected line to the end in speaking order, using current recordings for
any new clips still in progress.
In Variants, you can play the selected line or listen to the available variants from the selection to the end of the list.
Use **Build selected line** to install a single variant, or **Build variants** to install the set.
The cut editor lets you adjust the boundaries of a Qwen take and audition only the selected ranges.
Use **Select for removal** to mark a section on the waveform or enter its start and end times.
**Remove selection** closes the gap and moves the clip boundaries with it. Saving keeps these edits
with the take and preserves the source WAV.
Automatic Qwen cuts trim silence at each fragment's edges. The Cut button prepares and opens a take if needed.
When a scene job needs manual cuts, the editor opens the affected character's take. Use the named buttons
in the scene to open other takes that still need cuts. Listen to the full take, then match the numbered
regions to the lines. Raw audio and exported clips are cached for
both engines, so changing a cut or audio effect can reuse synthesized speech. The synthesis text is editable
independently of the subtitle. The editor keeps the active tab, filters and selected line or scene in the URL
so reloading returns to the same selection. Generated police audio uses the Metrocop filter by default. Choose a filter
in the profile, folder, group or line settings. The Engines tab opens the selected character's engine. The XTTS
section sets the voice and profile filter. The Qwen section sets the prompts and the default dxRevive Pro preset
and strength. The cut editor compares the same saved take with and without dxRevive Pro. For final installation,
Metrocop processes the continuous take before cutting it into clips. The radio click and static are added to each
finished clip at their own level after speech normalization. See `tools/local-voice/README.md` in the repository for setup.

Enable forced synthesis for the next preview or build to regenerate speech from the selected settings.
The editor shows clip progress and plays a completion, warning or error sound. Qwen exports use the cut
boundaries and preserve the recorded pace and pitch unless an audio effect is selected. Export older clips
again from the saved takes to replace earlier speed or pitch adjustments.

**Build scene** saves OGG files under `tools/local-voice/banks/editor/`. The editor reads missing entries
from the selected engine's bank or the original clips. Local banks are excluded from Git and Workshop builds.
Garry's Mod does not load the banks under `tools/`. Subtitle exports go in
`lua/background_npcs_core/config/replics/language/subtitles.lua` and can be tracked.
