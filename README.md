<p align="center"><a href="https://titan.tf"><img src=".github/banner.webp" alt="Zombie Mod: the last humans hold out against infected mercenaries" width="100%" /></a></p>

# Zombie Mod

Humans against zombies for Team Fortress 2, from [titan.tf](https://titan.tf). Everyone starts as a human and builds a defence. When the setup ends, a few players turn into alpha zombies. Every human they catch joins them. The humans win if one of them is still alive when the time runs out.

## How a round goes

1. **Setup.** Everyone is human. Buildings are cheap, quick and upgrade with a single hit.
2. **Alphas.** 1 to 4 random humans become alphas, depending on how many players there are. Their health grows with the number of humans.
3. **Infection.** The first zombie hit marks a human, who bleeds and takes more damage. The next hit infects. Healing takes the mark off. A backstab infects at once, and a human who dies comes back as a zombie.
4. **Time.** Each infection adds time and each killed zombie takes some off.
5. **Last human.** The only one left gets much more health, damage and speed.
6. **End.** The humans win when the time runs out. The zombies win when no human is left.

Now and then a dead zombie comes back as a [special one](#special-zombies).

It runs on any TF2 map: objectives, spawn rooms and gates are taken out of the way for the round. All nine classes work on both sides. Players who join late start as zombies. Bots play too, see [Bots](#bots). Players download nothing, because every sound comes with TF2.

## Install

You need a TF2 dedicated server with:

- [SourceMod](https://www.sourcemod.net/) 1.12 or newer
- the [TF2Attributes](https://github.com/FlaminSarge/tf2attributes) plugin

Then:

1. Download `zombie-mod.zip` from the [latest release](../../releases/latest).
2. Unzip it into the server's `tf/` folder. It adds:
   - `addons/sourcemod/plugins/zombiemod.smx`
   - `addons/sourcemod/configs/zombiemod.cfg`
   - `addons/sourcemod/gamedata/zombiemod.txt`
   - `addons/sourcemod/translations/zombiemod.phrases.txt`
3. Change the map or restart the server.

An update overwrites `configs/zombiemod.cfg`, so keep a copy of your changes. Nothing from titan.tf is needed.

## Settings

The first start writes these to `cfg/sourcemod/zombiemod.cfg`.

| Setting | Default | What it does |
| --- | --- | --- |
| `zm_enabled` | `1` | Turn Zombie Mod on or off. |
| `zm_min_players` | `2` | Players needed to start a round. Bots count. |
| `zm_setup_time` | `60` | Seconds the humans get to build before the zombies are let loose. |
| `zm_time_base` | `120` | Seconds every round has. |
| `zm_time_per_human` | `10` | Extra seconds for each human at the start. |
| `zm_time_per_win` | `12` | Extra seconds for each round the humans already won on this map. |
| `zm_time_max` | `600` | Longest round in seconds. |
| `zm_time_per_infection` | `5` | Seconds added to the round when a human is infected. |
| `zm_time_per_kill` | `1` | Seconds taken off the round when a zombie is killed. |
| `zm_heal_per_kill` | `20` | Health a human gets for killing a zombie. |
| `zm_mark` | `1` | 1: the first zombie hit marks a human and the second one infects. 0: the first hit infects. |
| `zm_mark_heal` | `0.75` | Part of the full health a marked human must heal to, to lose the mark. |
| `zm_respawn_time` | `5` | Seconds before a dead zombie comes back. |
| `zm_respawn_near` | `0.2` | Chance that a zombie comes back where humans were a while ago. Never for alphas. |
| `zm_respawn_near_bots` | `1.0` | The same chance for zombie bots, alphas too. With `zm_bots` they come back a short walk away, out of sight of every human. |
| `zm_bot_fighters` | `1` | Zombie bots only play classes that run at the humans (no Engineer, Medic, Sniper or Spy). |
| `zm_bots` | `1` | Human bots spread out over the classes, build and hold one place together, and zombie bots hunt them. 0: TF2's own bots. |
| `zm_bot_balance` | `1` | Zombie bots push harder while the humans have it easy and after a round they won, and less in the other case. They come back sooner and closer, and hits by bots and their sentries hurt them less. Hits by real players always count in full. Starts new on every map. |
| `zm_bot_engineers` | `3` | Most Engineers among the humans that bots fill up to. Never more than `zm_max_sentries`. |
| `zm_specials` | `1` | Some dead zombies come back as a [special one](#special-zombies), with an ability of its own. 0: never. |
| `zm_last_human` | `1` | Make the last human stronger. |
| `zm_outline` | `2` | Show humans through walls. 0: never, 1: the last human only, 2: every human who is not cloaked or disguised. |
| `zm_zombie_look` | `1` | Give zombies TF2's zombie skins with flesh and bones, and Halloween voices. |
| `zm_zombie_gibs` | `1` | Explosions break zombies apart. |
| `zm_zombie_heads` | `1` | Headshots take the head off a zombie. |
| `zm_alpha_scale` | `1.1` | Size of an alpha. |
| `zm_alpha_min_health` | `400` | Lowest full health of an alpha. It grows with the number of humans. |
| `zm_alpha_spawn` | `1` | Alphas start at the zombies' spawn. 0: nobody, they turn where they stand. 1: only bots. 2: everyone. |
| `zm_fast_build` | `1` | Buildings are cheap, quick and fully upgraded by a single hit during the setup. |
| `zm_max_sentries` | `3` | Sentry guns the humans can have at one time. 0: no limit. |
| `zm_self_damage` | `0` | Players hurt themselves with their own explosions. |
| `zm_taunt_kills` | `0` | Taunts can kill. |
| `zm_open_doors` | `1` | Open the doors and gates of the map for the whole round. |
| `zm_tips` | `60` | Seconds between two tips in the chat. 0: no tips. |

Classes, health, speed, stats, weapon swaps, the number of alphas, the special zombies and the sounds are in `addons/sourcemod/configs/zombiemod.cfg`. The plugin reads that file at every map start.

While the mode runs it turns team balance, scrambling, stalemates and dropped weapons off. The values from before come back when it stops.

## Special zombies

A dead zombie that is no alpha comes back as a special one now and then, for one life. Players choose between two kinds and a normal zombie, and get the first when they choose nothing. Right click uses the ability. Each kind has its own color and shape.

| Zombie | What it does | How to beat it |
| --- | --- | --- |
| **Bloater**, a Heavy with a huge body, yellow | Bursts when it dies or right clicks. Humans around it are slow for a moment and covered in slime: zombies heal on them, and zombie bots run at them first. | Kill it far away. It swells with a hiss before it bursts by itself. |
| **Leaper**, a Scout with big hands, blue | Leaps at a human and holds them down. After 3 seconds the human is marked. | Any hit by another human throws it off. Stay close to each other. |
| **Screamer**, a Medic with a big head, purple | Its scream makes zombies around it faster and calls the dead ones back at once. | Kill it first. |
| **Spitter**, a Pyro, orange | Spits in an arc. The ground burns for 6 seconds where it lands. | Leave the puddle. A Pyro's airblast sends the spit away and puts the puddle out, and nothing burns in water. |

How often they come, how many there can be and every number of theirs is in the part `specials` of `configs/zombiemod.cfg`. A `weight` of `0` turns one of them off, and `zm_specials 0` turns all of them off. Bots play them too, and human bots walk out of the fire.

## Bots

Bots walk on the map's navigation mesh (`maps/<map>.nav`). TF2 has one for most of its own maps. During the setup:

- **Classes.** Real players keep the class they play. The bots fill in the rest, an Engineer and a Medic first, then a mix without stacks.
- **A place to hold.** With real players around it is where most of them are, a quarter into the setup. Without them it is a spot with few ways in, near the human spawn and far from the zombies. It changes from round to round.
- **Buildings.** Bot Engineers build their sentries there, facing the way the zombies come, with dispensers and teleporters next to them.

When the zombies are let loose:

- **Humans stay together.** Every bot that fights has its own post in sight of the middle of the place. Heavies, Soldiers and Demomen stand where the zombies come in, Pyros next to the sentries and Snipers at the back. A marked bot goes to a dispenser. When two in five of them are gone and zombies stand in the place, the others fall back to another one together, and the last one keeps running. It shoots from there and never walks at a zombie that is close: it steps back while it shoots, and takes a post where it stands when zombies are in the way. It gets health or ammo when it runs low, and returns to its post. Medics and Engineers stay near. When most real players move somewhere else, the bots move with them.
- **Zombies hunt.** Zombie bots take the shortest way to the nearest human they can know about, not to Spies who are cloaked or disguised. One in three takes another way than the rest. They gather around the corner and attack together, instead of one by one. Alphas lead. Sentries close by are attacked first. Where a bot gets stuck, the others look for another way. A zombie bot with nobody to hunt keeps searching the map, so none of them stands around.
- **Both sides get a chance.** While the humans have it easy, and after a round they won, zombie bots come back sooner and closer, and hits by bots and their sentries hurt them less. Hits by real players always count in full. After one the zombies won, they wait longer, and some humans that turn into zombies start outside the group.

On a map without a navigation mesh bots cannot walk. They still spread out over the classes, and nothing breaks. The server log says which classes were picked, where the place is, what was built, how long the humans lasted, how many stayed at the place and how many bots stood still without a reason.

## Commands

| Command | Who | What it does |
| --- | --- | --- |
| `sm_zombiemod` | everyone | Explains the mode in chat. |
| `sm_zm_infect <player> [alpha]` | slay admins | Turns a human into a zombie or an alpha. |
| `sm_zm_special <player> <kind>` | slay admins | A zombie comes back as this special kind. |
| `sm_zm_time <seconds>` | admins | Adds time to the round. A minus takes it off. |
| `sm_zm_restart` | admins | Starts a new round. |
| `sm_zm_status` | admins | Shows the round and who is on which side. |

## For other plugins

[`scripting/include/zombiemod.inc`](scripting/include/zombiemod.inc) has natives to read the round, each player's role and special kind, and forwards for the setup, the alphas, infections, kills, special zombies and their abilities, the last human and the end of the round. Use them for rewards or stats, so this plugin can stay as it is.

## Build it yourself

Compile `scripting/zombiemod.sp` with `spcomp` from SourceMod 1.12, with `scripting/include` in the include path. Every push to `main` is built by GitHub Actions and published as a release.

## Credits

Everybody who helped is in [CONTRIBUTORS.md](CONTRIBUTORS.md).

- **Zombie Mod** by myst for [titan.tf](https://titan.tf). This repo is a rewrite of that plugin.
- **TF2Attributes** by FlaminSarge changes the stats of players. It is a plugin of its own and is not part of this repo.
- Team Fortress 2 and its sounds and skins belong to Valve. None of those files are in this repo.

## Licence

GPLv3, see [LICENSE](LICENSE).
