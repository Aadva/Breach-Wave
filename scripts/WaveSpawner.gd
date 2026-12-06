class_name WaveSpawner
extends Node
## Lets the player queue units, then releases them one by one onto their lane.
## The queue can be filled at any time (also while a wave is on the map); Send Wave
## takes the whole queue as the next wave.

signal queue_changed
signal wave_started
signal wave_finished_spawning

var paths: Dictionary = {}                 # lane name -> Path2D
var spawn_queue: Array[Dictionary] = []    # {"type": String, "lane": String}, in spawn order
var is_spawning: bool = false
var spawn_delay: float = 0.3
var squad_delay: float = 0.12   # gap between members of one squad (Skeleton Horde)


func add_to_queue(unit_type: String, lane: String) -> bool:
    if not paths.has(lane):
        return false
    var cost: int = Unit.TYPES[unit_type]["cost"]
    if GameManager.spend_gold(cost):
        spawn_queue.append({"type": unit_type, "lane": lane})
        Sfx.play("buy")
        queue_changed.emit()
        return true
    return false


func clear_queue() -> void:
    for e in spawn_queue:
        GameManager.add_gold(Unit.TYPES[e["type"]]["cost"])  # full refund
    spawn_queue.clear()
    queue_changed.emit()


func start_wave() -> void:
    if is_spawning or spawn_queue.is_empty():
        return
    is_spawning = true
    var wave := spawn_queue.duplicate()
    spawn_queue.clear()
    GameManager.wave_sent()
    Sfx.play("send")
    wave_started.emit()
    queue_changed.emit()
    for e in wave:
        if GameManager.is_game_over:
            break
        var d: Dictionary = Unit.TYPES[e["type"]]
        var hp_mult := GameManager.hp_multiplier(e["type"])
        if d.has("squad"):
            for i in d["count"]:
                _spawn(d["squad"], e["lane"], hp_mult)
                await get_tree().create_timer(squad_delay).timeout
        else:
            _spawn(e["type"], e["lane"], hp_mult)
        await get_tree().create_timer(spawn_delay).timeout
    is_spawning = false
    wave_finished_spawning.emit()


func _spawn(unit_type: String, lane: String, hp_mult: float) -> void:
    var u := Unit.new()
    u.setup(unit_type, hp_mult)
    (paths[lane] as Path2D).add_child(u)
