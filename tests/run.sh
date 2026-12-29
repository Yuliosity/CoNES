#!/bin/sh
set -euo pipefail

ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
NESFAB=${NESFAB:-nesfab}
MESEN=${MESEN:-mesen}

cd "$ROOT"
"$NESFAB" -W --mlb cones.mlb cones.cfg

for test in \
    tests/map-generation.lua \
    tests/attributes.lua \
    tests/attributes-movement.lua \
    tests/redraw-order.lua \
    tests/cell-3-2.lua \
    tests/monsters.lua \
    tests/monster-names.lua \
    tests/monster-tiles.lua \
    tests/commands.lua \
    tests/consumed-commands.lua \
    tests/command-caching.lua \
    tests/input-buffering.lua \
    tests/hud-dirty.lua \
    tests/current-icon.lua \
    tests/character-selection.lua \
    tests/characters.lua \
    tests/books.lua \
    tests/curses.lua \
    tests/curse-exploration.lua \
    tests/hidden-revisit.lua \
    tests/curse-combat.lua \
    tests/curse-weakness.lua \
    tests/vendors.lua \
    tests/pools.lua \
    tests/orbs.lua \
    tests/equipment.lua \
    tests/explosions.lua \
    tests/battle.lua \
    tests/web.lua \
    tests/fireball.lua \
    tests/iq.lua \
    tests/escape.lua \
    tests/game-over.lua \
    tests/vblank.lua \
    tests/vblank-lamp.lua \
    tests/lamp-revisit.lua \
    tests/sprite-stability.lua
do
    "$MESEN" --testRunner --timeout=30 --noVideo --noAudio --noInput \
        --enableStdout --doNotSaveSettings --debug.scriptWindow.allowIoOsAccess=true "$ROOT/$test" "$ROOT/cones.nes" |
        grep -E '^(PASS|FAIL|RESULT|VISIBLE|LAMP)'
done
