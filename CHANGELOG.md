# Changelog

## Special zombies

- Now and then a dead zombie comes back with an ability of its own, for one life: the Bloater bursts, the Leaper holds a human down, the Screamer calls the dead ones back and the Spitter sets the ground on fire. Right click uses it.
- Players choose between two of them and a normal zombie while they are dead. Bots play them too.
- Each has its own color and shape, and a way to beat it. The [README](README.md#special-zombies) has a table.
- New setting: `zm_specials`, 0 for the mode as it was. All numbers are in the part `specials` of `configs/zombiemod.cfg`.
- New command: `sm_zm_special`. New natives and forwards: `ZM_GetSpecial`, `ZM_SetSpecial`, `ZM_OnSpecial` and `ZM_OnSpecialUsed`.

## Bots that move and shoot

- Zombie bots no longer stand still. One without a human to hunt, without a way or near a place where others got stuck walks on and looks for another way.
- Bots know which ledges are too high to jump. Before, they ran against them for as long as they lived, on nearly every community zombie map.
- Human bots hold their place and shoot. They never walk at a zombie that is close. They step back while they shoot, and a post on the other side of the zombies waits until the way is clear.
- A zombie bot that hangs somewhere for 6 seconds starts again near the humans, out of their sight.
- A human bot that hangs in a gap or on a ledge it cannot get off is put next to it, or back at its post.
- Engineers who hang on the way to their building spots are walked around what stops them, and a place where they built too little is chosen less often.
- The log says how many bots stood still for more than 10 seconds without a reason, and where.

## Picking another class

- A human who picks another class while the zombies are loose stays alive and gets the class at the next spawn. Before, the game killed them and they came back as a zombie.

## Zombie bodies

- Zombies have the flesh and bones that fill the holes in TF2's zombie skins, all year. Before, the game took them off outside Halloween and full moons.
- Dead zombies stay zombies: the body keeps its skin and flesh and falls the way the last hit pushed it.
- Headshots take the head off, and explosions break the body apart.
- New settings: `zm_zombie_gibs` and `zm_zombie_heads`.

## Bots that know the mode

- Human bots spread out over the classes around what real players play, with an Engineer and a Medic first.
- They choose a place to hold and their Engineers build there during the setup.
- In the round they hold that place together: everyone has a post, steps back from zombies and returns after getting health or ammo.
- They move along when most real players go somewhere else.
- Zombie bots hunt the nearest human along the navigation mesh, and one in three goes around the others.
- Zombie bots gather out of sight and attack in waves.
- Zombie bots come back a short walk from the humans, where nobody sees them, so the next wave is not a minute away. One that gets no closer for 15 seconds starts again there.
- Zombie bots push harder while the humans have it easy and ease off while many of them fall early. They also learn from who won the last round, so both sides get a chance on every map.
- Pushing harder also means that hits by bots and their sentries hurt zombie bots less. Hits by real players always count in full.
- Alphas lead every wave.
- Heavies, Soldiers and Demomen stand where the zombies come in, Pyros next to the sentries and Snipers at the back.
- When two in five human bots are gone and zombies stand in the place, the others fall back to another one together.
- A marked human bot goes to a dispenser to lose the mark.
- The last human keeps running when it is a bot.
- Bots go around places where one of them got stuck.
- On maps with a setup time of their own, such as `cp_dustbowl`, human bots shoot during the round. The game thought the setup never ended.
- Alphas that are bots start at the zombies' spawn, not in the middle of the humans.
- Bots no longer hold a room with a door so low that everyone has to crouch, when there is a better place.
- Engineers build on maps without control points too, which is most community zombie maps.
- New settings: `zm_bots`, `zm_bot_engineers` and `zm_alpha_spawn`.

## 1.0

The first open-source version of titan.tf's Zombie Mod, rewritten for today's Team Fortress 2.

- **Runs on its own.** It needs SourceMod and TF2Attributes, and no other plugin from titan.tf.
- **Settings.** Round times, marks, respawns, alphas and buildings are settings. Classes, stats, weapons and sounds are in a config file.
- **Nothing to download.** Every sound comes with TF2.
- **No work every frame.** The round runs on one timer that ticks once a second.
- **Joining late.** Players who join during a round start as zombies.
- **Bots** play both sides. Zombie bots only play classes that run at the humans.
- **Map changes and turning it off.** The game settings from before come back.
- **For other plugins.** Natives and forwards for the round, roles and infections.
