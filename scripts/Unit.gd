class_name Unit
extends PathFollow2D
## A unit walking along its lane (Path2D) toward the enemy base.

const TYPES := {
    # "reward" = souls when the unit dies (~10% of cost); reaching the base pays more (see GameManager)
    "skeleton": {"name": "Skeleton", "cost": 10, "hp": 60.0, "speed": 150.0,
        "flying": false, "reward": 1, "base_damage": 1, "radius": 9.0, "icon_radius": 15.0,
        "desc": "Cheap and fast, good for swarming"},
    # Squad: buying it spawns "count" units of type "spawn" in a tight group.
    "horde": {"name": "Skeleton Horde", "cost": 40, "squad": "minion", "count": 5, "icon_radius": 9.0,
        "desc": "5 small skeletons (30 HP each), a swarm towers can't kill fast enough"},
    "minion": {"name": "Small Skeleton", "cost": 8, "hp": 30.0, "speed": 150.0,
        "flying": false, "reward": 1, "base_damage": 1, "radius": 7.0, "icon_radius": 10.0,
        "desc": "Part of a Skeleton Horde"},
    "bat": {"name": "Bat", "cost": 20, "hp": 80.0, "speed": 120.0,
        "flying": true, "reward": 2, "base_damage": 2, "radius": 10.0, "icon_radius": 12.0,
        "desc": "Flying: ignored by ground-only towers"},
    "slime": {"name": "Slime", "cost": 45, "hp": 350.0, "speed": 80.0,
        "flying": false, "reward": 4, "base_damage": 3, "radius": 14.0, "icon_radius": 13.0,
        "desc": "Slow tank, absorbs fire in front of the wave"},
    "necromancer": {"name": "Necromancer", "cost": 35, "hp": 90.0, "speed": 100.0,
        "flying": false, "reward": 3, "base_damage": 1, "radius": 11.0, "icon_radius": 14.0,
        "heal_rate": 10.0, "heal_radius": 80.0,
        "desc": "Heals ground and air allies within 80 px for 10 HP/s"},
}

var unit_type: String = "skeleton"
var unit_name: String = "Skeleton"
var max_hp: float = 60.0
var current_hp: float = 60.0
var speed: float = 150.0
var is_flying: bool = false
var cost: int = 10
var gold_reward: int = 1
var base_damage: int = 1
var radius: float = 9.0
var heal_rate: float = 0.0
var heal_radius: float = 0.0

var slow_amount: float = 0.0     # 0.4 = 40% slower
var slow_time: float = 0.0       # seconds of slow left

var _done: bool = false
var _path_length: float = 0.0
var _fx_state: int = 0           # bit 1 = rage, bit 2 = shield; redraw when it changes


func setup(type: String, hp_mult: float = 1.0) -> void:
    unit_type = type
    var d: Dictionary = TYPES[type]
    unit_name = d["name"]
    max_hp = d["hp"] * hp_mult
    speed = d["speed"]
    is_flying = d["flying"]
    cost = d["cost"]
    gold_reward = d["reward"]
    base_damage = d["base_damage"]
    radius = d["radius"]
    heal_rate = d.get("heal_rate", 0.0)
    heal_radius = d.get("heal_radius", 0.0)
    current_hp = max_hp


func _ready() -> void:
    loop = false
    rotates = false
    add_to_group("units")
    var p := get_parent() as Path2D
    if p and p.curve:
        _path_length = p.curve.get_baked_length()
    queue_redraw()


## Distance still to walk before reaching the base; towers target the smallest value.
## Works across lanes of different length, unlike raw progress.
func remaining_distance() -> float:
    return _path_length - progress


func _process(delta: float) -> void:
    if _done:
        return
    var fx := (1 if GameManager.rage_time > 0.0 else 0) | (2 if GameManager.shield_time > 0.0 else 0)
    if fx != _fx_state:
        _fx_state = fx
        queue_redraw()
    var spd := speed
    if fx & 1:
        spd *= GameManager.RAGE_SPEED
    if slow_time > 0.0:
        slow_time -= delta
        spd *= 1.0 - slow_amount
        if slow_time <= 0.0:
            slow_amount = 0.0
            queue_redraw()
    progress += spd * delta
    if heal_rate > 0.0:
        _heal_allies(delta)
    if progress_ratio >= 1.0:
        reach_base()


func _heal_allies(delta: float) -> void:
    for node in get_tree().get_nodes_in_group("units"):
        var u := node as Unit
        if u == null or u == self or u._done:
            continue
        if global_position.distance_to(u.global_position) <= heal_radius:
            u.heal(heal_rate * delta)


func heal(amount: float) -> void:
    if _done or current_hp >= max_hp:
        return
    current_hp = min(max_hp, current_hp + amount)
    queue_redraw()


func apply_slow(amount: float, duration: float) -> void:
    if _done:
        return
    slow_amount = max(slow_amount, amount)
    slow_time = max(slow_time, duration)
    queue_redraw()


func take_damage(amount: float) -> void:
    if _done:
        return
    if GameManager.shield_time > 0.0:
        amount *= GameManager.SHIELD_DAMAGE
    current_hp -= amount
    queue_redraw()
    if current_hp <= 0.0:
        die()


func die() -> void:
    if _done:
        return
    _done = true
    remove_from_group("units")
    GameManager.add_gold(gold_reward)
    Sfx.play("death")
    queue_free()


func reach_base() -> void:
    if _done:
        return
    _done = true
    remove_from_group("units")
    Sfx.play("base_hit")
    GameManager.unit_reached_base(cost, base_damage)
    queue_free()


func _draw() -> void:
    if heal_rate > 0.0:
        draw_circle(Vector2.ZERO, heal_radius, Color(0.4, 1.0, 0.5, 0.07))
        draw_arc(Vector2.ZERO, heal_radius, 0.0, TAU, 40, Color(0.4, 1.0, 0.5, 0.25), 1.0)
    if _fx_state & 1:
        draw_circle(Vector2.ZERO, radius + 5.0, Color(1.0, 0.35, 0.1, 0.35))
    UnitArt.paint(self, unit_type, radius)
    if _fx_state & 2:
        draw_arc(Vector2.ZERO, radius + 4.0, 0.0, TAU, 24, Color(0.75, 0.4, 1.0, 0.9), 2.5)
    if slow_time > 0.0:
        draw_arc(Vector2.ZERO, radius + 3.0, 0.0, TAU, 24, Color(0.6, 0.9, 1.0, 0.9), 2.0)
    var w := 28.0 if radius > 8.0 else 18.0
    var ratio: float = clamp(current_hp / max_hp, 0.0, 1.0)
    var y := -radius - 12.0
    if unit_type == "bat":
        y -= 6.0
    draw_rect(Rect2(-w / 2.0, y, w, 4.0), Color(0.35, 0.05, 0.05))
    draw_rect(Rect2(-w / 2.0, y, w * ratio, 4.0), Color(0.2, 0.9, 0.2))
