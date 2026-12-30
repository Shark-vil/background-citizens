# Frequently asked questions

## How do I disable arrest?

Turn off **Arrest** in `bgn_menu modules` as an admin. [Steps and the wanted switch](tutorials/Change%20basic%20configuration.md#turn-off-arrest)

## How do I temporarily disable the addon?

Use **Overview → Enable the addon** to suspend ordinary automatic population. [What stops and how to resume](tutorials/Change%20basic%20configuration.md#pause-automatic-population)

## Can I change voices without affecting other players?

Yes. Use the client controls in **Sound & speech**. [Voice and conversation controls](tutorials/Change%20basic%20configuration.md#change-sound-without-changing-gameplay)

## Can I spawn an individual citizen?

Yes. Use **NPCs → Background NPCs** in Sandbox. [Spawn and undo](getting-started.md#spawn-one-actor-yourself)

## How do I make a new type of citizen?

Put a small actor definition in a separate addon. The [custom actor guide](tutorials/Creating-Custom-NPCs.md) includes a complete example.

## How do I restore defaults?

Use **Tools & diagnostics → Server · Reset** as an admin, or reset one setting from the reference. [Reset scope and recovery](tutorials/Change%20basic%20configuration.md#restore-default-settings)

## Why is the map empty?

Check the addon switch, at least one enabled type with a positive cap, and usable navigation. [Spawn checks](troubleshooting.md#no-actors-spawn)

## Why are there people in the distance I can't interact with? {#why-are-there-people-in-the-distance-i-cant-interact-with}

With experimental [ghost crowd](systems/ghost-crowd.md) enabled, some figures are visual crowd members. The server-managed mode can make a nearby ghost into a real actor when conditions allow.

## Why are cars absent?

Automatic driving uses [Decent Vehicle](systems/vehicles.md), compatible cars and map waypoints. Each driving type also needs a positive vehicle cap.

## How can I check for addon conflicts or slowdowns?

Compare the same map with fewer real actors, and reproduce in clean Sandbox before adding integrations back. [Performance checks](troubleshooting.md#low-fps-or-server-stutter)

## Does Classic select the old core?

The [Classic preset](getting-started.md#back-to-the-old-behavior) changes current Core settings. The [Legacy loader](migration.md#running-the-113-classic-core) selects the separate implementation at map start.
