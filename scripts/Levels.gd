class_name Levels
extends RefCounted
## Per-level data: map, towers, scripted reinforcements and rules.
## Main.gd builds the level from this; GameManager reads waves / base HP from it.
##
## Every level has several lanes. Each lane is a list of path points; lanes that join simply
## share their last points. Keep roads between y = 140 and y = 555 (UI above and below).

const LANE_NAMES := {"north": "North", "middle": "Middle", "south": "South"}


static func count() -> int:
    return all().size()


static func get_level(index: int) -> Dictionary:
    var list := all()
    return list[clamp(index, 0, list.size() - 1)]


static func all() -> Array[Dictionary]:
    return [
        # ------------------------------------------------------------ 1. Forest Outpost
        {
            "name": "Forest Outpost",
            "theme": "forest",
            "waves": 5,
            "base_hp": 30,
            "units": ["skeleton", "horde", "bat", "slime"],
            "upgrades": false,
            "hint": "Pick a lane, buy units, send the wave. Cast Rage while it walks!",
            "lanes": {
                # North: long and winding, lightly defended
                "north": [Vector2(-20, 175), Vector2(330, 175), Vector2(330, 265), Vector2(600, 265),
                    Vector2(600, 165), Vector2(880, 165), Vector2(880, 345), Vector2(1095, 345)],
                # South: short and straight, more towers
                "south": [Vector2(-20, 470), Vector2(700, 470), Vector2(700, 345), Vector2(1095, 345)],
            },
            "castle": Vector2(1095, 345),
            "base_label": Vector2(1040, 400),
            "towers": [
                {"type": "gunner", "pos": Vector2(470, 210)},   # North
                {"type": "gunner", "pos": Vector2(250, 530)},   # South
                {"type": "flak", "pos": Vector2(520, 530)},     # South
                {"type": "cannon", "pos": Vector2(790, 420)},   # where the lanes meet
                {"type": "flak", "pos": Vector2(980, 260)},     # near the base
            ],
            "reinforcements": [
                {"after_wave": 2, "type": "gunner", "pos": Vector2(640, 400), "where": "at the South bend"},
                {"after_wave": 4, "type": "flak", "pos": Vector2(1000, 440), "where": "near the base"},
            ],
        },
        # ------------------------------------------------------------ 2. Desert Fort
        {
            "name": "Desert Fort",
            "theme": "desert",
            "waves": 6,
            "base_hp": 45,
            "units": ["skeleton", "horde", "bat", "slime", "necromancer"],
            "upgrades": true,
            "hint": "New: Necromancers heal, Frost towers slow, Dark Shield spell.",
            "lanes": {
                # North: one long straight
                "north": [Vector2(-20, 180), Vector2(880, 180), Vector2(880, 345), Vector2(1095, 345)],
                # South: winding through the dunes, longer
                "south": [Vector2(-20, 520), Vector2(220, 520), Vector2(220, 400), Vector2(480, 400),
                    Vector2(480, 520), Vector2(740, 520), Vector2(740, 345), Vector2(1095, 345)],
            },
            "castle": Vector2(1095, 345),
            "base_label": Vector2(1040, 400),
            "towers": [
                {"type": "gunner", "pos": Vector2(350, 300)},   # west cluster
                {"type": "flak", "pos": Vector2(150, 330)},     # west cluster
                {"type": "cannon", "pos": Vector2(810, 270)},   # east cluster
                {"type": "gunner", "pos": Vector2(960, 430)},   # east cluster
                {"type": "frost", "pos": Vector2(640, 440)},    # east cluster
            ],
            "reinforcements": [
                {"after_wave": 2, "type": "frost", "pos": Vector2(450, 240), "where": "at the long straight"},
                {"after_wave": 4, "type": "cannon", "pos": Vector2(1000, 260), "where": "in front of the fort"},
            ],
        },
        # ------------------------------------------------------------ 3. Castle Gate
        {
            "name": "Castle Gate",
            "theme": "castle",
            "waves": 7,
            "base_hp": 60,
            "units": ["skeleton", "horde", "bat", "slime", "necromancer"],
            "upgrades": true,
            "hint": "Three lanes! New spell Curse: cast it, then click a tower.",
            "lanes": {
                "north": [Vector2(-20, 160), Vector2(400, 160), Vector2(400, 240), Vector2(660, 240),
                    Vector2(660, 160), Vector2(900, 160), Vector2(900, 345), Vector2(1095, 345)],
                # Middle: short and straight, heaviest defense
                "middle": [Vector2(-20, 345), Vector2(1095, 345)],
                "south": [Vector2(-20, 530), Vector2(350, 530), Vector2(350, 450), Vector2(650, 450),
                    Vector2(650, 530), Vector2(900, 530), Vector2(900, 345), Vector2(1095, 345)],
            },
            "castle": Vector2(1095, 345),
            "base_label": Vector2(1040, 400),
            "towers": [
                {"type": "gunner", "pos": Vector2(200, 250)},   # North / Middle
                {"type": "cannon", "pos": Vector2(560, 300)},   # North / Middle
                {"type": "frost", "pos": Vector2(250, 440)},    # Middle / South
                {"type": "gunner", "pos": Vector2(780, 430)},   # Middle / South
                {"type": "cannon", "pos": Vector2(120, 440)},   # Middle / South entry
                {"type": "flak", "pos": Vector2(1000, 250)},    # near the base
            ],
            "reinforcements": [
                {"after_wave": 2, "type": "flak", "pos": Vector2(780, 200), "where": "on the North lane"},
                {"after_wave": 4, "type": "gunner", "pos": Vector2(500, 500), "where": "on the South lane"},
                {"after_wave": 6, "type": "cannon", "pos": Vector2(990, 430), "where": "where the lanes join"},
            ],
        },
    ]
