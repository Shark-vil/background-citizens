# Conversations, fights and staring

Code: `lua/background_npcs_core/systems/dialogue/sv_conversation.lua`. Off with `bgn_disable_dialogues 1`.

## Conversations

An actor in a calm state may enter the `dialogue` state (its `at_random` weight). The server then checks `bgn_dialogue_chance` once per attempt (default 50%). Neither setting interrupts ongoing conversations.

If the check passes, the actor looks for free calm
actors within 400 units in sight and picks a script all of them fit (weighted by `chance`). They walk to
places around a point (8 s at most), face each other and say the lines one after another with gestures.
Text appears over the speaker's head, the voice plays on clients that have it on ([Voices](./voices.md)).
Anything that changes one participant's state (danger, damage) ends the conversation for all.

The plate hides when the camera cannot see the speaker's eyes. Routine population cleanup defers removal
and relocation until the line ends. Ambient lines last at least five seconds or the length of the recording, whichever is longer.

Each client checks the path from the listener to the speaker for walls, floors, doors and solid props.
A partly open path lowers the volume. Through a solid barrier, speech is faint up close and silent from
192 units away. The client updates the volume of playing lines as the listener moves or doors open.
If a line starts out of earshot, the listener can hear subsequent lines on approach.

The next line or final action starts when the selected recording ends. Male and female takes can make the
same scene run for different lengths. In multiplayer, the server uses the longest selected recording it can
read for each line so the scene stays in sync across languages. Local banks must be mounted on the server
for their recordings to count. Unvoiced lines stay on screen for a reading interval based on the subtitle.

SERVER suppresses random state phrases and ambient coughs for all participants while gathering, talking
or reacting to a player's interruption. These resume after the actor leaves the conversation;
scripted lines and the conversation's player reactions still play normally on CLIENT.

Scripts: `config/states/sh_conversations.lua`, phrases: `bgNPC.cfg.replics['conv_<id>']` in each language file.

```lua
table.insert(bgNPC.cfg.conversations, {
	id = 'my_talk',                        -- bgNPC.cfg.replics['conv_my_talk'] = { ... 3 phrases ... }
	roles = { 'police', { 'citizen', 'taxi_driver' } }, -- actor types, 2 or 3 participants
	lines = { { 1 }, { 2, 'scared' }, { 1, 'angry' } }, -- { speaker role, mood }: talk wave angry laugh scared
	final = 'flee',                        -- optional, see below
	chance = 10,                           -- relative weight, default 10
})
```

| final | What happens |
|---|---|
| *(none)* | they go back to their business; a player may interrupt |
| `fight` | roles 1 and 2 start a fist fight |
| `attack` | role 2 opens fire on role 1 (and role 1 fights back) |
| `flee` | with police in role 1, the suspect surrenders half the time and is pursued otherwise. Other pairs start a fist fight |
| `pursue` | role 1 attacks and role 2 immediately flees. Used when the thief distracts the officer and runs |
| `run_off` | role 1 runs off somewhere |

Once the pursuit starts, the regular [arrest rules](arrest.md) apply. An unarmed thief can still give up after an officer hits them.

The self-test `conversations.scripts` checks that every script has as many phrases as lines.

## Interrupting

A player within 250 units who looks at an ordinary conversation (no `final`) for 2 s interrupts it with a 50%
chance, once per conversation. At the end of the current line they turn to the player, and one of them
tells them off (`conv_interrupt`, `police_interrupt`, `gangster_interrupt`).

## Staring

A player within 350 units staring at someone standing still (`idle`, `random_gesture`):

| Staring | Reaction |
|---|---|
| 3 s | turns to the player and says something (`stare_1`) |
| 7 s | warns (`stare_2`) |
| 11 s | gangsters and thieves start a fist fight, civilians half the time (otherwise walk away); police only warn |

The police and gangster variants are `police_stare_*` and `gangster_stare_*`.

## Fist fights

The `brawl` state (group `assault`): no weapons, the hits change health directly, so they are not damage
events: nobody calls it a murder, nobody gets wanted, the police don't shoot. An NPC that drops to 35% health
gives up and runs; a player is beaten down to 15 HP, never killed (a player's own fist hits on the fighter land,
without the usual reaction). A police officer who sees a fight (arrest mode on) arrests both fighters one after
another; NPC fighters give up and wait (`arrest_surrender`). The fight ends after 45 s or at 800 units apart.
