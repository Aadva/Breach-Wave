# Breach Wave (Godot 4)

2D reverse tower defense prototype. You build waves of monsters and send them down the road; fixed enemy towers try to stop them. Reduce the enemy base's HP to 0 within the level's waves to win. Full design: see the Game Design Document.

## Open it
1. Install Godot 4.7 or newer (standard build, not .NET).
2. Project Manager -> Import -> select `project.godot`.
3. Press F5 to run. The game starts on the level select screen.

## Controls
- Pick a lane (bottom panel or keys **1 / 2 / 3**), then click unit tiles to add them to the wave queue; the cost is paid at once. Each unit remembers its lane; queue order = spawn order (0.3 s apart).
- **Send Wave** (or Space) releases the queue (only when no wave is on the map). **Clear** refunds the whole queue.
- You can already queue units for the next wave while a wave is walking.
- **Skeleton Horde**: one click buys 5 small skeletons (30 HP each) that spawn as a tight group.
- **Spells** (bottom panel, only during a wave, cost souls + cooldown):
  - Rage (level 1+): all units +50% speed for 3 s - 20 souls, 15 s cooldown
  - Shield (level 2+): units take 50% less damage for 3 s - 25 souls, 20 s cooldown
  - Curse (level 3): click the spell, then a tower - it stops shooting for 4 s - 30 souls, 20 s cooldown (right-click / Esc cancels)
- From level 2: **+HP** buttons under the unit tiles buy +20% max HP for that unit type (30 / 60 / 90 souls, max 3, between waves, reset every level).
- Hover a tower to see its stats. The yellow "Scouts report" line and the dashed **!** ring show the next tower reinforcement.
- **Levels** opens level select. Unlocked levels are saved (`user://breach_wave.cfg`). In debug builds (F5 from the editor) all levels are open.

## Rules
- Souls: start 150 per level. Wave income = 40 + for each unit that reached the base: 50% of its cost + 5 per base damage. A killed unit refunds ~10% of its cost.
- Combo: units reaching the base within 2 s of each other chain a combo; every unit after the first pays +5 souls.
- After every wave all towers level up: +8% of base damage per level (linear). Scripted reinforcements add towers on set waves; new towers join at the current tower level.
- Victory: base HP 0. Defeat: last wave ended with the base alive, or soft defeat (no wave running, empty queue, too few souls for any unit).

## Levels
| # | Name | Lanes | Waves | Base HP | Units | New |
|---|------|-------|-------|---------|-------|-----|
| 1 | Forest Outpost | 2 | 5 | 30 | Skeleton, Horde, Bat, Slime | lanes, Rage |
| 2 | Desert Fort | 2 | 6 | 45 | + Necromancer | Frost tower, unit upgrades, Shield |
| 3 | Castle Gate | 3 | 7 | 60 | all | three lanes, Curse |

Balance knobs: `GameManager.gd` (souls, combo, spells), `Unit.TYPES`, `Tower.TYPES`, `Tower.DIFFICULTY_MULT` (global tower damage multiplier), `Levels.gd` (waves, base HP, maps).

## Layout
- `scripts/Levels.gd` - all level data: lanes, towers, reinforcements, waves, base HP, units, theme
- `scripts/GameManager.gd` - autoload: current level, souls, base HP, waves, unit upgrades, win/lose, save file
- `scripts/Sfx.gd` - autoload: placeholder sound effects synthesized in code (`Sfx.play("death")`)
- `scripts/Unit.gd` - PathFollow2D unit; stats in `Unit.TYPES`; Necromancer healing, Frost slow
- `scripts/Tower.gd` - tower stats in `Tower.TYPES`; targets the unit closest to the base
- `scripts/WaveSpawner.gd` - queue (type + lane) and spawning, squads
- `scripts/Main.gd` - builds the level from `Levels.gd`, UI, level select, wave loop, reinforcements
- `scripts/MapBackground.gd` - procedural forest / desert / castle backgrounds
- `scripts/UnitArt.gd`, `UnitIcon.gd`, `SoulIcon.gd`, `BaseCastle.gd` - drawing

## Not done yet
- Export presets for Windows / Linux builds (Project -> Export in the editor).
- Real sound files instead of the synthesized placeholders.
- Balancing pass. Changed from the GDD: start souls 150, wave income 40, base HP 30/45/60, lanes on every level, Skeleton Horde, combo bonus, spells - the GDD should be updated.
