# CoNES

A NES port of [Castle of No Escape](https://store.steampowered.com/app/635060/Castle_of_no_Escape/) using [NESFab](https://pubby.games/nesfab). Gameplay rules are being ported from the official [ConE1 GameMaker sources](https://github.com/Xitilon/castle-of-no-escape-1-and-2-free/tree/main/ConE1), with graphics and the packed map-cell format based on the original [unfinished NES port](https://github.com/Xitilon/castle-of-no-escape-1-and-2-free/tree/main/ConE1NES%20beta%202021).

## Screenshots

| Character selection | Exploring the castle | Monster combat |
| --- | --- | --- |
| ![Character selection screen](docs/screenshots/selection.png) | ![Exploring the castle](docs/screenshots/exploring.png) | ![Monster combat](docs/screenshots/combat.png) |

## Build

```sh
nesfab cones.cfg
```

This produces `cones.nes`, an NROM ROM.

## Source layout

- `src/main.fab`: startup, NMI handler, and shared game state
- `src/selection.fab`: character selection screen and transition into gameplay
- `src/map.fab`: castle generation, coordinates, visibility, and map redraw requests
- `src/exploration.fab`: room entry, commands, automatic cell effects, and flares
- `src/actions.fab`: inventory, curses, stats, and interactive room actions
- `src/combat.fab`: monster data and turn-based battles
- `src/input.fab`: current-cell activation and controller input
- `src/render.fab`: nametable, attribute, HUD, and sprite rendering
- `src/text.fab`: user-facing strings, text tables, and message/command rendering
- `src/cells.fab`: packed-cell definitions and lookup tables
- `lib/`: generic NES hardware and RNG helpers, taken from the NESFab standard library
- `assets/`: graphics, nametable, and audio assets

## Tests

```sh
tests/run.sh
```

The runner builds `cones.nes` and `cones.mlb`, then runs the Mesen Lua tests sequentially. Both `nesfab` and `mesen` must be available in `PATH`. Tests resolve RAM addresses from labels rather than hard-coded addresses. Override `NESFAB` or `MESEN` only if you need a custom command.

Shared label, glyph, text, HUD, and assertion helpers live in `tests/helpers.lua`. The runner enables Mesen's I/O permission so each test can load this helper from its own directory.

## Controls

| Input | Action |
| --- | --- |
| D-pad | Move between cells; edges wrap around. Leave battle while moving |
| A | Choose the Champion, use stairs, open chests, read books, drink from pools, trade, fight, or restart after game over |
| B | Choose the Bandit, spend a flare, open/cancel the spell menu in battle, or leave a shop |
| Select on the character screen | Choose the Shamaness |
| Left/Right in the spell menu | Cycle Web, Fireball, or IQ |
| Select + A | Debug: toggle visibility of the whole floor |
| Select + Up/Down | Debug: change floor |
| Select + Left/Right | Debug: cycle character types |

Gold, flares, artefacts, and the lamp are collected on entry. Warps and sinkholes trigger automatically. The lamp reveals orthogonally adjacent cells as you explore. At vendors, use the D-pad to choose a stat potion, A to buy, and B to leave.

## Implemented

- Procedural 6×6×6 castle generation based on `ConE1/objects/o_map/Create_0.gml`
- Up to two linked stair pairs per floor, seven unique artefacts, a lamp, and final-boss placement
- Safe starting position in an empty cell on floor 1
- Incremental floor and cell rendering during vblank
- One-shot input buffering while rendering is busy
- Gold, flare, artefact, and lamp pickups
- Eight-bit artefact/lamp inventory with right-panel icons
- Chest opening and four-level weapon/armour equipment sprites
- Chest explosions dealing 1-3 strength damage, matching the original
- Books with stat increases, useless poetry, and curse messages
- Cursed chests/books, artefact protection, and curse cleansing
- Blindness/Forgetfulness map effects and flare suppression
- Lethargy, Bad Luck, and Bookstuck combat effects
- Weakness strength drain every 20 moves
- Vendor shops selling STR/INT/DEX potions
- Reusable pools with six stat-changing outcomes
- Reusable crystal orbs that cost strength and locate uncollected artefacts
- Existing two-digit gold and flare HUD counters, capped at 99
- Stair traversal, random warps, sinkholes, and flare/lamp illumination
- Three-line English room/action messages, including numbered pickups
- Context-sensitive command labels for the current cell
- Current-cell icon with map restoration and isolated palette updates
- Cell-specific map palettes with cached attribute updates
- Turn-based monster and boss battles with player/enemy stat HUD
- Battle retreat with an enemy counterattack, matching the original damage formula
- Web spell with INT cost, per-monster duration, counterattack suppression, and sprite overlay
- Fireball with INT cost and the original post-cost damage formula
- IQ spell with the original INT-versus-monster-IQ success and failure rules
- Character selection screen with three stat blocks and character metasprites
- Central game-over mode with a clean A-button restart
- Accurate GML monster names and all 16 CHR monster variants

## Map-generation compatibility

The default generation policy preserves the original GameMaker placement edge cases rather than repairing them:

- Each stair pair allows 201 probes, matching the original `tries > 200` check, and is skipped if no shared empty cell is found.
- Orb, pool, warp, and sinkhole placements make one random empty-cell probe each. A crowded floor can therefore have fewer than the requested number, including none.
- Each vendor placement allows 100 probes with no fallback, matching `map_set_if_empty_guaranteed`; despite that helper's name, placement can still fail.

Consequently, valid castles can lack optional rooms or stair pairs. These cases are retained for fidelity and documented for a possible future optional robust-generation setting, rather than being silently fixed.

The port's unique-item/final-boss placement and safe-start fallback remain intentional differences from the original implementation.

## Still to port

- Title/intro/end screens, music, and sound effects
