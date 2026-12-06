extends Node
## Autoload singleton: current level, economy, base health, wave tracking, unit upgrades,
## saved unlocks and win/lose.

signal gold_changed(new_gold: int)
signal base_hp_changed(new_hp: int)
signal wave_changed(wave: int)
signal game_over(won: bool)
signal wave_report(income: int, reached: int, combo_souls: int)  # after a cleared wave pays out
signal upgrades_changed
signal combo(count: int, bonus: int)            # several units reached the base in quick succession
signal spells_changed

const SAVE_PATH := "user://breach_wave.cfg"

var starting_gold: int = 150
var base_max_hp: int = 20
var total_waves: int = 5
# Wave income = base + performance bonus, so sending tiny "stall" waves doesn't pay.
var wave_base_income: int = 40   # flat souls after each cleared wave
var reach_refund: float = 0.5    # share of a unit's cost refunded when it reaches the base
var damage_bonus: int = 5        # souls per point of base damage dealt
# Combo: units reaching the base within COMBO_WINDOW seconds of each other chain a combo;
# every unit after the first in a chain pays COMBO_BONUS extra souls.
const COMBO_WINDOW: float = 2.0
const COMBO_BONUS: int = 5

# Spells, cast during a wave. "level" = first level index where the spell is available.
const SPELLS := {
    "rage": {"name": "Rage", "cost": 20, "cooldown": 15.0, "duration": 3.0, "level": 0,
        "desc": "All your units move 50% faster for 3 s"},
    "shield": {"name": "Shield", "cost": 25, "cooldown": 20.0, "duration": 3.0, "level": 1,
        "desc": "Dark Shield: your units take 50% less damage for 3 s"},
    "curse": {"name": "Curse", "cost": 30, "cooldown": 20.0, "duration": 4.0, "level": 2,
        "desc": "Cast, then click a tower: it stops shooting for 4 s"},
}
const RAGE_SPEED: float = 1.5
const SHIELD_DAMAGE: float = 0.5

# Unit upgrades: +20% max HP per level, max 3 per unit type, reset every level.
const UPGRADE_COSTS: Array[int] = [30, 60, 90]
const UPGRADE_HP_BONUS: float = 0.2

var current_level: int = 0       # index into Levels.all()
var unlocked_levels: int = 1     # how many levels can be played (saved)
var show_menu: bool = true       # level select is shown on launch

var current_gold: int = 0
var current_base_hp: int = 0
var waves_sent: int = 0
var is_game_over: bool = false
var defeat_reason: String = ""
var upgrades: Dictionary = {}    # unit type -> upgrade count
var spell_cooldowns: Dictionary = {}  # spell id -> seconds left
var rage_time: float = 0.0
var shield_time: float = 0.0
var game_time: float = 0.0       # scaled seconds since level start

var _wave_earned: int = 0        # performance souls accumulated during the current wave
var _wave_reached: int = 0       # units that reached the base during the current wave
var _wave_combo: int = 0         # combo souls earned during the current wave
var _combo_count: int = 0
var _last_reach: float = -100.0


func _ready() -> void:
    _load_progress()
    reset_game()


func _process(delta: float) -> void:
    game_time += delta
    rage_time = maxf(0.0, rage_time - delta)
    shield_time = maxf(0.0, shield_time - delta)
    for id in spell_cooldowns:
        spell_cooldowns[id] = maxf(0.0, spell_cooldowns[id] - delta)


## Levels can be played when unlocked in the save, or always in debug builds (editor F5).
func is_level_unlocked(index: int) -> bool:
    return index < unlocked_levels or OS.is_debug_build()


## Loads the level's rules (waves, base HP) and resets everything for a fresh attempt.
func start_level(index: int) -> void:
    current_level = clamp(index, 0, Levels.count() - 1)
    var d := Levels.get_level(current_level)
    total_waves = d["waves"]
    base_max_hp = d["base_hp"]
    reset_game()


func reset_game() -> void:
    current_gold = starting_gold
    current_base_hp = base_max_hp
    waves_sent = 0
    is_game_over = false
    defeat_reason = ""
    upgrades.clear()
    spell_cooldowns.clear()
    rage_time = 0.0
    shield_time = 0.0
    game_time = 0.0
    _wave_earned = 0
    _wave_reached = 0
    _wave_combo = 0
    _combo_count = 0
    _last_reach = -100.0
    gold_changed.emit(current_gold)
    base_hp_changed.emit(current_base_hp)
    wave_changed.emit(waves_sent)
    upgrades_changed.emit()
    spells_changed.emit()


func add_gold(amount: int) -> void:
    current_gold += amount
    gold_changed.emit(current_gold)


func spend_gold(amount: int) -> bool:
    if current_gold >= amount:
        current_gold -= amount
        gold_changed.emit(current_gold)
        return true
    return false


# ---------------------------------------------------------------- unit upgrades
func upgrade_level(unit_type: String) -> int:
    return upgrades.get(unit_type, 0)


## Cost of the next upgrade for this unit type, or -1 when it is maxed out.
func next_upgrade_cost(unit_type: String) -> int:
    var n := upgrade_level(unit_type)
    return UPGRADE_COSTS[n] if n < UPGRADE_COSTS.size() else -1


func buy_upgrade(unit_type: String) -> bool:
    var cost := next_upgrade_cost(unit_type)
    if cost < 0 or is_game_over or not spend_gold(cost):
        return false
    upgrades[unit_type] = upgrade_level(unit_type) + 1
    upgrades_changed.emit()
    return true


func hp_multiplier(unit_type: String) -> float:
    return 1.0 + UPGRADE_HP_BONUS * upgrade_level(unit_type)


# ---------------------------------------------------------------- spells
func spell_available(id: String) -> bool:
    return SPELLS[id]["level"] <= current_level


func spell_cooldown(id: String) -> float:
    return spell_cooldowns.get(id, 0.0)


## Pays for the spell and starts its cooldown. Rage / Shield take effect here;
## Curse is applied to the chosen tower by the caller.
func cast_spell(id: String) -> bool:
    var d: Dictionary = SPELLS[id]
    if is_game_over or not spell_available(id) or spell_cooldown(id) > 0.0:
        return false
    if not spend_gold(d["cost"]):
        return false
    spell_cooldowns[id] = d["cooldown"]
    match id:
        "rage":
            rage_time = d["duration"]
        "shield":
            shield_time = d["duration"]
    spells_changed.emit()
    return true


# ---------------------------------------------------------------- base / waves
func damage_base(amount: int) -> void:
    if is_game_over:
        return
    current_base_hp = max(0, current_base_hp - amount)
    base_hp_changed.emit(current_base_hp)
    if current_base_hp <= 0:
        _end(true)  # Player wins by reducing the base HP to 0


## Called by a unit that made it to the base: records its performance bonus, then deals damage.
func unit_reached_base(unit_cost: int, dmg: int) -> void:
    if is_game_over:
        return
    _wave_earned += int(unit_cost * reach_refund) + dmg * damage_bonus
    _wave_reached += 1
    if game_time - _last_reach <= COMBO_WINDOW:
        _combo_count += 1
        _wave_earned += COMBO_BONUS
        _wave_combo += COMBO_BONUS
        combo.emit(_combo_count, COMBO_BONUS)
    else:
        _combo_count = 1
    _last_reach = game_time
    damage_base(dmg)


func wave_sent() -> void:
    waves_sent += 1
    _wave_earned = 0
    _wave_reached = 0
    _wave_combo = 0
    wave_changed.emit(waves_sent)


func waves_left() -> int:
    return total_waves - waves_sent


## Called when a wave has finished and no units remain on the path.
func wave_cleared() -> void:
    if is_game_over:
        return
    if waves_sent >= total_waves:
        defeat_reason = "the base survived all waves."
        _end(false)  # Out of waves and the base still stands
    else:
        var income := wave_base_income + _wave_earned
        add_gold(income)
        wave_report.emit(income, _wave_reached, _wave_combo)
    _wave_earned = 0
    _wave_reached = 0
    _wave_combo = 0


## Soft defeat: no wave running, nothing queued and too few souls to buy any unit.
func check_stuck(cheapest_unit: int, queue_empty: bool, wave_running: bool) -> void:
    if is_game_over or wave_running or not queue_empty:
        return
    if waves_left() > 0 and current_gold < cheapest_unit:
        defeat_reason = "not enough souls to send another wave."
        _end(false)


func _end(won: bool) -> void:
    is_game_over = true
    if won and current_level + 1 < Levels.count() and unlocked_levels < current_level + 2:
        unlocked_levels = current_level + 2
        _save_progress()
    game_over.emit(won)


# ---------------------------------------------------------------- save
func _load_progress() -> void:
    var cfg := ConfigFile.new()
    if cfg.load(SAVE_PATH) == OK:
        unlocked_levels = clamp(int(cfg.get_value("progress", "unlocked_levels", 1)), 1, Levels.count())


func _save_progress() -> void:
    var cfg := ConfigFile.new()
    cfg.set_value("progress", "unlocked_levels", unlocked_levels)
    cfg.save(SAVE_PATH)
