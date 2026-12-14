class_name Tower
extends Node2D
## Defensive tower. Targets the unit in range that is closest to the base.

const TYPES := {
	"gunner": {"name": "Gunner", "range": 170.0, "damage": 16.25, "speed": 1.0,
		"air": false, "ground": true, "color": Color(0.85, 0.35, 0.35)},
	"cannon": {"name": "Cannon", "range": 185.0, "damage": 53.2, "speed": 0.5,
		"air": true, "ground": true, "color": Color(0.95, 0.6, 0.25)},
	"flak": {"name": "Flak", "range": 170.0, "damage": 11.25, "speed": 2.0,
		"air": true, "ground": false, "color": Color(0.35, 0.6, 0.95)},
	"frost": {"name": "Frost", "range": 150.0, "damage": 8.0, "speed": 1.0,
		"air": true, "ground": true, "color": Color(0.7, 0.95, 1.0),
		"slow": 0.4, "slow_time": 1.5},
}

## Damage bonus per level-up, linear: level N deals base * (1 + LEVEL_BONUS * (N - 1)).
const LEVEL_BONUS: float = 0.08

## Global difficulty knob: multiplies every tower's damage. 1.0 = normal, 1.2 = 20% harder.
const DIFFICULTY_MULT: float = 1.0

var tower_type: String = "gunner"
var tower_name: String = "Gunner"
var attack_range: float = 170.0
var base_damage: float = 10.0
var damage: float = 10.0
var attack_speed: float = 1.0   # attacks per second
var targets_air: bool = false
var targets_ground: bool = true
var color: Color = Color(0.85, 0.35, 0.35)   # ring colour shows tower type
var slow_amount: float = 0.0
var slow_duration: float = 0.0

var level: int = 1
var cooldown: float = 0.0
var flash_time: float = 0.0
var flash_target: Vector2 = Vector2.ZERO
var hover_area: Control
var cursed_time: float = 0.0     # > 0: tower is disabled by the Curse spell

signal clicked(tower: Tower)


func setup(type: String, start_level: int = 1) -> void:
	tower_type = type
	var d: Dictionary = TYPES[type]
	tower_name = d["name"]
	attack_range = d["range"]
	base_damage = d["damage"]
	attack_speed = d["speed"]
	targets_air = d["air"]
	targets_ground = d["ground"]
	color = d["color"]
	slow_amount = d.get("slow", 0.0)
	slow_duration = d.get("slow_time", 0.0)
	set_level(start_level)


func _ready() -> void:
	# Invisible Control on top of the tower: gives us the same hover tooltip as the unit buttons.
	hover_area = Control.new()
	hover_area.position = Vector2(-20, -20)
	hover_area.size = Vector2(40, 40)
	hover_area.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(hover_area)
	hover_area.gui_input.connect(_on_hover_input)
	_update_tooltip()
	queue_redraw()


func _process(delta: float) -> void:
	if flash_time > 0.0:
		flash_time -= delta
		if flash_time <= 0.0:
			queue_redraw()
	if cursed_time > 0.0:
		cursed_time -= delta
		if cursed_time <= 0.0:
			queue_redraw()
		return
	cooldown -= delta
	if cooldown > 0.0:
		return

	var target := find_target()
	if target:
		flash_target = target.global_position
		flash_time = 0.08
		cooldown = 1.0 / attack_speed
		queue_redraw()
		Sfx.play("shot_" + tower_type)
		if slow_amount > 0.0:
			target.apply_slow(slow_amount, slow_duration)
		target.take_damage(damage)


func find_target() -> Unit:
	var best: Unit = null
	var best_left: float = INF
	for node in get_tree().get_nodes_in_group("units"):
		var u := node as Unit
		if u == null or u.is_queued_for_deletion():
			continue
		if u.is_flying and not targets_air:
			continue
		if not u.is_flying and not targets_ground:
			continue
		if global_position.distance_to(u.global_position) > attack_range:
			continue
		var left := u.remaining_distance()
		if left < best_left:
			best_left = left
			best = u
	return best


func _on_hover_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		clicked.emit(self)


func curse(duration: float) -> void:
	cursed_time = duration
	flash_time = 0.0
	queue_redraw()


func set_level(new_level: int) -> void:
	level = max(1, new_level)
	damage = base_damage * DIFFICULTY_MULT * (1.0 + LEVEL_BONUS * (level - 1))
	_update_tooltip()
	queue_redraw()


func upgrade() -> void:
	set_level(level + 1)


func _targets_text() -> String:
	if targets_air and targets_ground:
		return "Ground + Air"
	if targets_air:
		return "Air only"
	return "Ground only"


func _update_tooltip() -> void:
	if hover_area == null:
		return
	var text := "%s | Lv %d | Damage %.1f | Attack speed %.1f/s | DPS %.1f | Range %d | %s" % [
		tower_name, level, damage, attack_speed, damage * attack_speed, attack_range, _targets_text()]
	if slow_amount > 0.0:
		text += " | Slows %d%% for %.1fs" % [roundi(slow_amount * 100.0), slow_duration]
	hover_area.tooltip_text = text


func _draw() -> void:
	var stone := Color(0.3, 0.3, 0.32)
	# Attack range: soft tinted area only (no outline ring)
	draw_circle(Vector2.ZERO, attack_range, Color(color, 0.12))
	# body
	draw_circle(Vector2.ZERO, 19.0, stone)
	draw_arc(Vector2.ZERO, 19.0, 0.0, TAU, 32, Color(0.12, 0.12, 0.14), 3.0)
	draw_arc(Vector2.ZERO, 11.0, 0.0, TAU, 32, color, 3.0)
	if slow_amount > 0.0:
		# snowflake
		for i in range(3):
			var a := PI / 3.0 * i
			var v := Vector2(cos(a), sin(a)) * 7.0
			draw_line(-v, v, color, 2.0)
	if cursed_time > 0.0:
		draw_circle(Vector2.ZERO, 22.0, Color(0.35, 0.05, 0.45, 0.6))
		draw_line(Vector2(-10, -10), Vector2(10, 10), Color(0.85, 0.5, 1.0), 3.0)
		draw_line(Vector2(-10, 10), Vector2(10, -10), Color(0.85, 0.5, 1.0), 3.0)
	draw_string(ThemeDB.fallback_font, Vector2(-15, 36), "Lv%d" % level,
		HORIZONTAL_ALIGNMENT_CENTER, 30, 12, Color(1, 1, 1, 0.9))
	if flash_time > 0.0:
		var shot_col := Color(0.7, 0.95, 1.0) if slow_amount > 0.0 else Color(1, 0.95, 0.4)
		draw_line(Vector2.ZERO, to_local(flash_target), shot_col, 2.0)
