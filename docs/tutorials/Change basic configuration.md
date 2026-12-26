<a id="configuring-the-addon"></a>

# Configure the game

Use these settings in a running Core session. The server controls gameplay settings for everyone, so you need admin access to change them. Anyone can adjust local sound and interface options. See [how to open the console](../getting-started.md#use-the-console) if this is your first time entering commands.

## Turn off arrest

1. As an admin, run `bgn_menu modules` in your client console.
2. Switch **Arrest** off in **Modules & integrations**. **Configure** opens timing options. The switch is on the module row.
3. Check that the switch is off, or type `bgn_arrest_mode` by itself to read the value. The equivalent change is `bgn_arrest_mode 0`; use `bgn_arrest_mode 1` to re-enable it.

This applies during play. Police can still react to damage, hold enemies and pursue wanted suspects. To turn off the wanted system too, use the separate **Wanted** switch, `bgn_enable_wanted_mode 0`. Changing that switch clears current wanted records. [Arrest](../systems/arrest.md) · [Wanted](../systems/wanted.md)

## Pause automatic population

1. In `bgn_menu`, open **Overview** and turn off **Enable the addon**. The console equivalent is `bgn_enable 0`.
2. Ordinary automatic population and ghost spawning stop. The remover processes eligible actors over time. Manually placed actors and certain existing vehicles or scripted actors can remain, and some specialist systems have separate gates.
3. To resume, turn the switch on or run `bgn_enable 1`. Give the spawner time to refill the map.

For a session without the addon loaded, disable its Workshop entry in the main menu's **Addons** list and start a new game. On a dedicated server the host controls which addons load. [Installation](../getting-started.md)

## Change the crowd

1. Open `bgn_menu crowd` and choose **Low**, or run `bgn_crowd_density low` in your client console.
2. For an admin, this sets the population scale to 25 and the ghost caps to 0. The real population is managed by per-type caps, including fixed quotas. Visible actors may remain for a while.
3. Restore the stock **Medium** preset with `bgn_crowd_density medium`, or restore your previous values manually. Write down custom type quotas before changing density, since changing the population scale recomputes them.

Players without admin rights can change only their own ghost count, and only if the server does not control ghosts. A ghost is a lightweight crowd figure; its count and enable switch are separate. To change one population type, open **Population → NPC types** and adjust the card for that type. [Preset values](../systems/menu.md#crowd-density) · [Ghost modes](../systems/ghost-crowd.md)

## Change sound without changing gameplay

Open **Sound & speech** with `bgn_menu sound`. Turn off **NPC voices** to mute addon-managed voices on your computer (`bgn_cl_voices 0`). Use `bgn_cl_voices 1` to restore them. Ambient sound has its own switch. Admins can use the **Server** section's **No conversations** to stop new conversations for everyone; use `bgn_disable_dialogues 1` to enable that restriction and `bgn_disable_dialogues 0` to undo it.

To make conversations less frequent, lower **Conversation chance (%)** in the same section. By default, half of all attempts pass on average. Set it to 100% to skip this extra check. [Voices and languages](../systems/voices.md)

## Restore default settings

1. Record custom values you want to reuse. The reset changes settings for the whole server as well as some of your local settings.
2. As admin, open `bgn_menu tools` and choose **Server · Reset → Reset all settings**, then confirm. The client console command is `bgn_reset_cvars_to_factory_settings`.
3. The reset restores the shared default list and the configured per-type enabled state, population cap and vehicle cap. Separately registered preferences such as menu theme and UI language keep their values. Routes, spawn zones, addon scripts and spawned bodies are outside the reset's scope.
4. Check the relevant page afterward. For a single preference, use its default in the [settings reference](../reference/settings.md) instead. To undo a reset, reapply the values you recorded. If you need to see the result with freshly spawned bodies, reload the map.

See the [FAQ](../faq.md) for quick answers and [troubleshooting](../troubleshooting.md) for issues after a change.
