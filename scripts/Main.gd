extends Node2D
## Builds the current level (lanes, towers, base, UI) from Levels.gd and runs the wave loop.

const VIEW_W := 1152
const VIEW_H := 648
const BROWN := Color(0.72, 0.33, 0.1)
const TEXT_OUTLINE := Color(0.3, 0.12, 0.04)
const LANE_KEYS := [KEY_1, KEY_2, KEY_3]

## Faint dashed ring showing where the next scripted tower will appear.
class IntelMarker extends Node2D:
    var radius: float = 170.0
    var col: Color = Color.WHITE

    func _draw() -> void:
        var segs := 36
        for i in segs:
            if i % 2 == 0:
                var a0 := TAU * i / segs
                draw_arc(Vector2.ZERO, radius, a0, a0 + TAU / segs, 4, Color(col, 0.55), 2.0)
        draw_circle(Vector2.ZERO, 15.0, Color(0, 0, 0, 0.35))
        draw_arc(Vector2.ZERO, 15.0, 0.0, TAU, 24, Color(1, 0.85, 0.2, 0.9), 2.0)
        draw_string(ThemeDB.fallback_font, Vector2(-10, 7), "!", HORIZONTAL_ALIGNMENT_CENTER,
            20, 20, Color(1, 0.85, 0.2))


var lvl: Dictionary
var paths: Dictionary = {}          # lane -> Path2D
var lane_highlights: Dictionary = {} # lane -> Line2D
var lane_keys: Array = []
var current_lane: String = ""
var towers_root: Node2D
var spawner: WaveSpawner
var wave_active: bool = false
var cursing: bool = false           # waiting for the player to click a tower for Curse
var marker: IntelMarker

var gold_label: Label
var wave_label: Label
var queue_label: Label
var base_label: Label
var base_bar: ProgressBar
var send_button: Button
var clear_button: Button
var unit_buttons: Dictionary = {}
var upgrade_buttons: Dictionary = {}
var lane_buttons: Dictionary = {}
var spell_buttons: Dictionary = {}
var report_label: Label
var intel_label: Label
var spell_hint: Label
var overlay: ColorRect
var overlay_label: Label
var next_button: Button
var menu: ColorRect
var menu_back: Button
var menu_level_buttons: Array[Button] = []


func _ready() -> void:
    GameManager.start_level(GameManager.current_level)
    lvl = Levels.get_level(GameManager.current_level)
    lane_keys = lvl["lanes"].keys()

    _build_map()
    _build_towers()
    _build_ui()

    spawner = WaveSpawner.new()
    spawner.paths = paths
    add_child(spawner)
    spawner.queue_changed.connect(_refresh_ui)
    spawner.wave_started.connect(_on_wave_started)

    GameManager.gold_changed.connect(_refresh_ui)
    GameManager.wave_changed.connect(_refresh_ui)
    GameManager.upgrades_changed.connect(_refresh_ui)
    GameManager.base_hp_changed.connect(_on_base_hp_changed)
    GameManager.game_over.connect(_on_game_over)
    GameManager.wave_report.connect(_on_wave_report)
    GameManager.combo.connect(_on_combo)

    _select_lane(lane_keys[0])
    _on_base_hp_changed(GameManager.current_base_hp)
    _update_intel()
    _refresh_ui()
    if GameManager.show_menu:
        _open_menu(false)


func _process(_delta: float) -> void:
    _refresh_spells()
    if GameManager.is_game_over or not wave_active:
        return
    if not spawner.is_spawning and get_tree().get_nodes_in_group("units").is_empty():
        wave_active = false
        _set_cursing(false)
        for t in towers_root.get_children():
            (t as Tower).upgrade()  # towers get +LEVEL_BONUS damage after every wave
        GameManager.wave_cleared()
        if not GameManager.is_game_over:
            _apply_reinforcements(GameManager.waves_sent)
        _update_intel()
        _refresh_ui()


func _unhandled_input(event: InputEvent) -> void:
    if menu.visible or overlay.visible:
        return
    var k := event as InputEventKey
    if k and k.pressed and not k.echo:
        var i := LANE_KEYS.find(k.keycode)
        if i >= 0 and i < lane_keys.size():
            _select_lane(lane_keys[i])
        elif k.keycode == KEY_SPACE:
            _on_send_wave()
        elif k.keycode == KEY_ESCAPE:
            _set_cursing(false)
    var mb := event as InputEventMouseButton
    if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
        _set_cursing(false)


# ---------------------------------------------------------------- map
func _make_path_line(points: PackedVector2Array, w: float, col: Color) -> Line2D:
    var line := Line2D.new()
    line.points = points
    line.width = w
    line.default_color = col
    line.joint_mode = Line2D.LINE_JOINT_ROUND
    line.begin_cap_mode = Line2D.LINE_CAP_ROUND
    line.end_cap_mode = Line2D.LINE_CAP_ROUND
    return line


func _build_map() -> void:
    var bg := MapBackground.new()
    bg.theme = lvl["theme"]
    bg.lanes = lvl["lanes"].values()
    for d in lvl["towers"] + lvl["reinforcements"]:
        bg.avoid.append(d["pos"])
    add_child(bg)

    # Road: all outer edges first, then all inner fills, so lanes that join look like one road.
    var road_cols := MapBackground.road_colors(lvl["theme"])
    var road := Node2D.new()
    add_child(road)
    for pass_i in 2:
        for lane in lane_keys:
            var pts := PackedVector2Array(lvl["lanes"][lane])
            road.add_child(_make_path_line(pts, 46.0 if pass_i == 0 else 36.0, road_cols[pass_i]))
    # Selected lane glows
    for lane in lane_keys:
        var hl := _make_path_line(PackedVector2Array(lvl["lanes"][lane]), 14.0, Color(1, 1, 0.6, 0.35))
        hl.visible = false
        road.add_child(hl)
        lane_highlights[lane] = hl

    for lane in lane_keys:
        var path := Path2D.new()
        path.name = "Lane_" + lane
        var curve := Curve2D.new()
        for p in lvl["lanes"][lane]:
            curve.add_point(p)
        path.curve = curve
        add_child(path)
        paths[lane] = path

    # Lane name tags under the start of each lane
    for i in lane_keys.size():
        var lane: String = lane_keys[i]
        var start: Vector2 = lvl["lanes"][lane][0]
        var tag := _make_label("%s (%d)" % [Levels.LANE_NAMES[lane], i + 1], Vector2(6, start.y + 24), 14,
            Color.WHITE, Color.BLACK)
        add_child(tag)

    # Enemy base at the end of the path (drawn over units so they vanish into it)
    var castle := BaseCastle.new()
    castle.position = lvl["castle"]
    castle.z_index = 1
    add_child(castle)

    var bl: Vector2 = lvl["base_label"]
    base_label = _make_label("", bl, 12, Color.WHITE, Color.BLACK)
    add_child(base_label)
    base_bar = ProgressBar.new()
    base_bar.position = bl + Vector2(5, 22)
    base_bar.size = Vector2(70, 12)
    base_bar.show_percentage = false
    base_bar.add_theme_stylebox_override("background", _flat_style(Color(0.2, 0.2, 0.2), 2))
    base_bar.add_theme_stylebox_override("fill", _flat_style(Color(0.85, 0.1, 0.1), 2))
    add_child(base_bar)


func _build_towers() -> void:
    towers_root = Node2D.new()
    towers_root.name = "Towers"
    add_child(towers_root)
    for d in lvl["towers"]:
        _add_tower(d["type"], d["pos"], 1)
    marker = IntelMarker.new()
    marker.visible = false
    add_child(marker)


func _add_tower(type: String, pos: Vector2, level: int) -> void:
    var t := Tower.new()
    t.position = pos
    t.setup(type, level)
    t.clicked.connect(_on_tower_clicked)
    towers_root.add_child(t)


func _apply_reinforcements(after_wave: int) -> void:
    for r in lvl["reinforcements"]:
        if r["after_wave"] == after_wave:
            # New towers join at the same level as the towers already on the map.
            _add_tower(r["type"], r["pos"], after_wave + 1)
            Sfx.play("reinforce")
            report_label.text += "\nNew %s tower built %s!" % [Tower.TYPES[r["type"]]["name"], r["where"]]


func _next_reinforcement() -> Dictionary:
    var best: Dictionary = {}
    for r in lvl["reinforcements"]:
        if r["after_wave"] > GameManager.waves_sent and r["after_wave"] < GameManager.total_waves:
            if best.is_empty() or r["after_wave"] < best["after_wave"]:
                best = r
    return best


func _update_intel() -> void:
    var r := _next_reinforcement()
    if r.is_empty():
        intel_label.text = "Scouts report: no new towers expected."
        marker.visible = false
        return
    var tname: String = Tower.TYPES[r["type"]]["name"]
    var article := "an" if tname[0] in "AEIOU" else "a"
    var when := "after this wave" if r["after_wave"] == GameManager.waves_sent + 1 \
        else "after wave %d" % r["after_wave"]
    intel_label.text = "Scouts report: %s %s tower will be built %s %s." % [article, tname, r["where"], when]
    marker.position = r["pos"]
    marker.radius = Tower.TYPES[r["type"]]["range"]
    marker.col = Tower.TYPES[r["type"]]["color"]
    marker.visible = true
    marker.queue_redraw()


# ---------------------------------------------------------------- UI helpers
func _make_label(text: String, pos: Vector2, font_size: int,
        col: Color = Color.WHITE, outline: Color = Color(0, 0, 0, 0)) -> Label:
    var l := Label.new()
    l.text = text
    l.position = pos
    l.add_theme_font_size_override("font_size", font_size)
    l.add_theme_color_override("font_color", col)
    if outline.a > 0.0:
        l.add_theme_color_override("font_outline_color", outline)
        l.add_theme_constant_override("outline_size", 4)
    return l


func _flat_style(col: Color, radius: int = 3) -> StyleBoxFlat:
    var s := StyleBoxFlat.new()
    s.bg_color = col
    s.set_corner_radius_all(radius)
    return s


func _tile_style(col: Color) -> StyleBoxFlat:
    var s := _flat_style(col, 3)
    s.set_border_width_all(2)
    s.border_color = Color(0.12, 0.12, 0.12)
    return s


func _style_button(b: Button, col: Color) -> void:
    b.add_theme_stylebox_override("normal", _tile_style(col))
    b.add_theme_stylebox_override("hover", _tile_style(col.lightened(0.12)))
    b.add_theme_stylebox_override("pressed", _tile_style(col.darkened(0.25)))
    b.add_theme_stylebox_override("disabled", _tile_style(Color(0.25, 0.25, 0.26)))


func _make_button(text: String, pos: Vector2, size: Vector2, parent: Node) -> Button:
    var b := Button.new()
    b.text = text
    b.position = pos
    b.size = size
    parent.add_child(b)
    return b


# ---------------------------------------------------------------- UI
func _build_ui() -> void:
    var ui := CanvasLayer.new()
    add_child(ui)
    var units: Array = lvl["units"]
    var has_upgrades: bool = lvl["upgrades"]

    # Unit bar (behind the currency badge)
    var bar_w := 80.0 + units.size() * 60.0
    var bar := ColorRect.new()
    bar.color = BROWN
    bar.position = Vector2(100, 16)
    bar.size = Vector2(bar_w, 102 if has_upgrades else 76)
    ui.add_child(bar)

    # Round currency badge
    var badge := Panel.new()
    badge.position = Vector2(6, 6)
    badge.size = Vector2(150, 150)
    var sb := _flat_style(Color(0.76, 0.34, 0.1), 75)
    sb.set_border_width_all(10)
    sb.border_color = Color(0.58, 0.25, 0.08)
    badge.add_theme_stylebox_override("panel", sb)
    ui.add_child(badge)

    gold_label = _make_label("0", Vector2(6, 24), 46, Color(0.1, 0.78, 0.72), Color(0.35, 0.15, 0.05))
    gold_label.size = Vector2(150, 60)
    gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    ui.add_child(gold_label)

    var soul := SoulIcon.new()
    soul.position = Vector2(53, 86)
    soul.size = Vector2(56, 62)
    ui.add_child(soul)

    # Unit buy tiles (icon, cost underneath, upgrade button below that)
    for i in units.size():
        var type: String = units[i]
        var d: Dictionary = Unit.TYPES[type]
        var x := 170.0 + i * 60.0
        var b := Button.new()
        b.position = Vector2(x, 22)
        b.size = Vector2(48, 48)
        _style_button(b, Color(0.3, 0.3, 0.32))
        b.pressed.connect(_on_buy.bind(type))
        ui.add_child(b)

        var icon := UnitIcon.new()
        icon.unit_type = type
        icon.art_radius = d["icon_radius"]
        icon.size = Vector2(48, 48)
        icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
        b.add_child(icon)
        unit_buttons[type] = b

        var cost := _make_label(str(d["cost"]), Vector2(x, 71), 14, Color.WHITE, TEXT_OUTLINE)
        cost.size = Vector2(48, 18)
        cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
        ui.add_child(cost)

        if has_upgrades:
            var up := _make_button("", Vector2(x - 4, 92), Vector2(56, 22), ui)
            up.add_theme_font_size_override("font_size", 11)
            up.pressed.connect(_on_upgrade.bind(type))
            upgrade_buttons[type] = up

    # Instruction text, scout intel and wave report at the top of the screen
    var top_x := 100.0 + bar_w + 16.0
    var top_w := VIEW_W - top_x - 12.0
    # Dark backdrop so the text stays readable on any map
    var top_bg := Panel.new()
    top_bg.position = Vector2(top_x - 6, 6)
    top_bg.size = Vector2(top_w + 12, 54)
    top_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    top_bg.add_theme_stylebox_override("panel", _flat_style(Color(0, 0, 0, 0.6), 6))
    ui.add_child(top_bg)
    var hint := _make_label(lvl["hint"], Vector2(top_x, 10), 16, Color.WHITE, Color(0.05, 0.1, 0.03))
    hint.size = Vector2(top_w, 26)
    hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    ui.add_child(hint)

    intel_label = _make_label("", Vector2(top_x, 36), 14, Color(1, 0.88, 0.35), Color(0.05, 0.1, 0.03))
    intel_label.size = Vector2(top_w, 22)
    intel_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    ui.add_child(intel_label)

    report_label = _make_label("", Vector2(top_x, 58), 20, Color(0.1, 0.78, 0.72), Color(0.05, 0.1, 0.03))
    report_label.size = Vector2(top_w, 56)
    report_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    report_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    report_label.modulate.a = 0.0
    ui.add_child(report_label)
    # Its own backdrop, drawn behind the text and fading together with it
    var report_bg := Panel.new()
    report_bg.position = Vector2(-6, 4)
    report_bg.size = Vector2(top_w + 12, 54)
    report_bg.show_behind_parent = true
    report_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    report_bg.add_theme_stylebox_override("panel", _flat_style(Color(0, 0, 0, 0.6), 6))
    report_label.add_child(report_bg)

    # Bottom control panel: Send / Clear | wave + queue | lanes | spells | Levels
    var bottom := ColorRect.new()
    bottom.color = BROWN
    bottom.position = Vector2(0, 578)
    ui.add_child(bottom)

    send_button = _make_button("Send Wave", Vector2(12, 590), Vector2(110, 46), ui)
    send_button.tooltip_text = "Send the queued units (Space)"
    send_button.pressed.connect(_on_send_wave)
    clear_button = _make_button("Clear", Vector2(128, 590), Vector2(64, 46), ui)
    clear_button.tooltip_text = "Empty the queue, full refund"
    clear_button.pressed.connect(func(): spawner.clear_queue())

    wave_label = _make_label("", Vector2(202, 582), 15, Color.WHITE, TEXT_OUTLINE)
    wave_label.size = Vector2(210, 22)
    wave_label.clip_text = true
    ui.add_child(wave_label)
    queue_label = _make_label("Queue: empty", Vector2(202, 604), 12, Color.WHITE, TEXT_OUTLINE)
    queue_label.size = Vector2(210, 40)
    queue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    queue_label.clip_text = true
    ui.add_child(queue_label)

    var px := 420.0
    # Explain what the lane buttons do: they set the lane for the units bought next
    var lanes_w := lane_keys.size() * 68.0 - 4.0
    var lane_info := _make_label("Lane for units you buy", Vector2(px, 556), 12, Color(1, 0.88, 0.35))
    lane_info.size = Vector2(lanes_w, 20)
    lane_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    lane_info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    lane_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var lane_info_bg := Panel.new()
    lane_info_bg.size = lane_info.size
    lane_info_bg.show_behind_parent = true
    lane_info_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
    lane_info_bg.add_theme_stylebox_override("panel", _flat_style(Color(0, 0, 0, 0.6), 4))
    lane_info.add_child(lane_info_bg)
    ui.add_child(lane_info)
    var group := ButtonGroup.new()
    for i in lane_keys.size():
        var lane: String = lane_keys[i]
        var lb := _make_button("%s\n(%d)" % [Levels.LANE_NAMES[lane], i + 1], Vector2(px, 586), Vector2(64, 52), ui)
        lb.add_theme_font_size_override("font_size", 13)
        lb.toggle_mode = true
        lb.button_group = group
        lb.tooltip_text = ("Units you buy from now on walk the %s lane (key %d).\n" +
            "Units already in the queue keep the lane they were bought for;\n" +
            "the letter in brackets in the queue shows it.") % [Levels.LANE_NAMES[lane], i + 1]
        _style_button(lb, Color(0.45, 0.22, 0.08))
        lb.add_theme_stylebox_override("pressed", _tile_style(Color(0.95, 0.75, 0.3)))
        lb.add_theme_color_override("font_pressed_color", Color(0.15, 0.08, 0.02))
        lb.add_theme_color_override("font_hover_pressed_color", Color(0.15, 0.08, 0.02))
        lb.pressed.connect(_select_lane.bind(lane))
        lane_buttons[lane] = lb
        px += 68.0
    px += 10.0

    for id in GameManager.SPELLS:
        if not GameManager.spell_available(id):
            continue
        var d: Dictionary = GameManager.SPELLS[id]
        var sbtn := _make_button("", Vector2(px, 586), Vector2(74, 52), ui)
        sbtn.add_theme_font_size_override("font_size", 13)
        _style_button(sbtn, Color(0.35, 0.15, 0.45))
        sbtn.tooltip_text = "%s - %d souls, cooldown %ds\n%s\nOnly during a wave." % [
            d["name"], d["cost"], d["cooldown"], d["desc"]]
        sbtn.pressed.connect(_on_spell.bind(id))
        spell_buttons[id] = sbtn
        px += 78.0
    px += 6.0

    var levels_button := _make_button("Levels", Vector2(px, 590), Vector2(68, 46), ui)
    levels_button.pressed.connect(_open_menu.bind(true))
    bottom.size = Vector2(px + 80.0, 70)

    spell_hint = _make_label("Curse: click a tower (right-click / Esc to cancel)", Vector2(12, 550), 16,
        Color(0.9, 0.6, 1.0), Color.BLACK)
    spell_hint.visible = false
    ui.add_child(spell_hint)

    _build_game_over(ui)
    _build_menu(ui)


func _build_game_over(ui: CanvasLayer) -> void:
    overlay = ColorRect.new()
    overlay.color = Color(0, 0, 0, 0.75)
    overlay.size = Vector2(VIEW_W, VIEW_H)
    overlay.visible = false
    ui.add_child(overlay)
    overlay_label = _make_label("", Vector2(0, 190), 36)
    overlay_label.size = Vector2(VIEW_W, 130)
    overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    overlay_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    overlay.add_child(overlay_label)
    var cx := VIEW_W / 2.0
    _make_button("Play Again", Vector2(cx - 250, 340), Vector2(160, 50), overlay).pressed.connect(_on_restart)
    next_button = _make_button("Next Level", Vector2(cx - 80, 340), Vector2(160, 50), overlay)
    next_button.pressed.connect(func(): _load_level(GameManager.current_level + 1))
    _make_button("Levels", Vector2(cx + 90, 340), Vector2(160, 50), overlay).pressed.connect(_open_menu.bind(false))


func _build_menu(ui: CanvasLayer) -> void:
    menu = ColorRect.new()
    menu.color = Color(0.05, 0.06, 0.05, 0.92)
    menu.size = Vector2(VIEW_W, VIEW_H)
    menu.visible = false
    ui.add_child(menu)
    var title := _make_label("BREACH WAVE", Vector2(0, 90), 56, Color(0.1, 0.78, 0.72), TEXT_OUTLINE)
    title.size = Vector2(VIEW_W, 70)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    menu.add_child(title)
    var sub := _make_label("Choose a level", Vector2(0, 170), 22)
    sub.size = Vector2(VIEW_W, 30)
    sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    menu.add_child(sub)
    for i in Levels.count():
        var b := _make_button("", Vector2(VIEW_W / 2.0 - 240, 220 + i * 66), Vector2(480, 54), menu)
        b.add_theme_font_size_override("font_size", 18)
        _style_button(b, BROWN)
        b.pressed.connect(_load_level.bind(i))
        menu_level_buttons.append(b)
    menu_back = _make_button("Back", Vector2(VIEW_W / 2.0 - 60, 440), Vector2(120, 40), menu)
    menu_back.pressed.connect(func(): menu.visible = false)


func _refresh_ui(_arg = null) -> void:
    if spawner == null or send_button == null:
        return
    gold_label.text = str(GameManager.current_gold)
    wave_label.text = "Wave %d / %d  -  %s" % [GameManager.waves_sent, GameManager.total_waves, lvl["name"]]

    var over := GameManager.is_game_over
    var cheapest := 1 << 30
    for type in unit_buttons:
        var d: Dictionary = Unit.TYPES[type]
        var cost: int = d["cost"]
        cheapest = mini(cheapest, cost)
        var b: Button = unit_buttons[type]
        b.disabled = over or GameManager.current_gold < cost
        (b.get_child(0) as Control).modulate.a = 0.35 if b.disabled else 1.0
        b.tooltip_text = _unit_tooltip(type)

    for type in upgrade_buttons:
        var up: Button = upgrade_buttons[type]
        var n := GameManager.upgrade_level(type)
        var ucost := GameManager.next_upgrade_cost(type)
        up.text = "MAX" if ucost < 0 else "+HP %d" % ucost
        up.disabled = over or wave_active or ucost < 0 or GameManager.current_gold < ucost
        up.tooltip_text = "%s upgrades: %d / %d (+%d%% max HP)%s" % [
            Unit.TYPES[type]["name"], n, GameManager.UPGRADE_COSTS.size(),
            roundi(GameManager.UPGRADE_HP_BONUS * 100.0 * n),
            "" if ucost < 0 else "\nBuy: +20%% max HP for %d souls (between waves)" % ucost]

    queue_label.text = "Queue: " + _queue_text()
    send_button.disabled = over or wave_active or spawner.spawn_queue.is_empty()
    clear_button.disabled = over or spawner.spawn_queue.is_empty()
    _refresh_spells()

    GameManager.check_stuck(cheapest, spawner.spawn_queue.is_empty(), wave_active or spawner.is_spawning)


func _unit_tooltip(type: String) -> String:
    var d: Dictionary = Unit.TYPES[type]
    var mult := GameManager.hp_multiplier(type)
    var desc: String = ("\n" + d["desc"]) if d.has("desc") else ""
    if d.has("squad"):
        var m: Dictionary = Unit.TYPES[d["squad"]]
        return "%s | %d souls | %dx (HP %d, Speed %d, Base dmg %d)%s" % [
            d["name"], d["cost"], d["count"], roundi(m["hp"] * mult), m["speed"], m["base_damage"], desc]
    return "%s | %d souls | HP %d | Speed %d | Base dmg %d%s" % [
        d["name"], d["cost"], roundi(d["hp"] * mult), d["speed"], d["base_damage"], desc]


func _refresh_spells() -> void:
    for id in spell_buttons:
        var b: Button = spell_buttons[id]
        var d: Dictionary = GameManager.SPELLS[id]
        var cd := GameManager.spell_cooldown(id)
        b.text = "%s\n%s" % [d["name"], ("%ds" % ceili(cd)) if cd > 0.0 else "%d souls" % d["cost"]]
        b.disabled = GameManager.is_game_over or not wave_active or cd > 0.0 \
            or GameManager.current_gold < d["cost"]


## Queue in spawn order, consecutive identical entries grouped: "2x Slime (N), 3x Skeleton (S)".
func _queue_text() -> String:
    var q := spawner.spawn_queue
    if q.is_empty():
        return "empty"
    var parts: PackedStringArray = []
    var i := 0
    while i < q.size():
        var j := i
        while j < q.size() and q[j]["type"] == q[i]["type"] and q[j]["lane"] == q[i]["lane"]:
            j += 1
        parts.append("%dx %s (%s)" % [j - i, Unit.TYPES[q[i]["type"]]["name"],
            Levels.LANE_NAMES[q[i]["lane"]].substr(0, 1)])
        i = j
    if parts.size() > 4:
        var more := parts.size() - 4
        parts = parts.slice(0, 4)
        parts.append("+%d more" % more)
    return ", ".join(parts)


func _on_base_hp_changed(hp: int) -> void:
    if base_bar:
        base_bar.max_value = GameManager.base_max_hp
        base_bar.value = hp
        base_label.text = "Base HP %d / %d" % [hp, GameManager.base_max_hp]


# ---------------------------------------------------------------- actions
func _select_lane(lane: String) -> void:
    current_lane = lane
    for l in lane_buttons:
        (lane_buttons[l] as Button).set_pressed_no_signal(l == lane)
    for l in lane_highlights:
        (lane_highlights[l] as Line2D).visible = l == lane


func _on_buy(type: String) -> void:
    if GameManager.is_game_over:
        return
    spawner.add_to_queue(type, current_lane)


func _on_upgrade(type: String) -> void:
    if wave_active:
        return
    if GameManager.buy_upgrade(type):
        Sfx.play("upgrade")


func _on_spell(id: String) -> void:
    if not wave_active or GameManager.is_game_over:
        return
    if id == "curse":
        _set_cursing(not cursing)
        return
    if GameManager.cast_spell(id):
        Sfx.play("spell")


func _set_cursing(on: bool) -> void:
    cursing = on
    if spell_hint:
        spell_hint.visible = on
    Input.set_default_cursor_shape(Input.CURSOR_CROSS if on else Input.CURSOR_ARROW)


func _on_tower_clicked(tower: Tower) -> void:
    if not cursing or not wave_active:
        return
    _set_cursing(false)
    if GameManager.cast_spell("curse"):
        tower.curse(GameManager.SPELLS["curse"]["duration"])
        Sfx.play("spell")


func _on_send_wave() -> void:
    if GameManager.is_game_over or wave_active:
        return
    spawner.start_wave()


func _on_wave_started() -> void:
    wave_active = true
    _refresh_ui()


func _on_wave_report(income: int, reached: int, combo_souls: int) -> void:
    report_label.text = "+%d souls (%d reached base%s)" % [
        income, reached, ", combo +%d" % combo_souls if combo_souls > 0 else ""]
    report_label.modulate.a = 1.0
    var tw := create_tween()
    tw.tween_interval(2.5)
    tw.tween_property(report_label, "modulate:a", 0.0, 1.0)


func _on_combo(count: int, bonus: int) -> void:
    Sfx.play("combo")
    var l := _make_label("Combo x%d!  +%d" % [count, bonus], lvl["castle"] + Vector2(-70, -80), 18,
        Color(1, 0.85, 0.2), Color.BLACK)
    l.size = Vector2(140, 24)
    l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    l.z_index = 5
    add_child(l)
    var tw := create_tween()
    tw.set_parallel(true)
    tw.tween_property(l, "position:y", l.position.y - 30.0, 0.9)
    tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.3)
    tw.chain().tween_callback(l.queue_free)


func _on_game_over(won: bool) -> void:
    _set_cursing(false)
    overlay.visible = true
    var has_next := GameManager.current_level + 1 < Levels.count()
    if won:
        Sfx.play("victory")
        if has_next:
            overlay_label.text = "VICTORY! %s has fallen.\nUnlocked: %s" % [
                lvl["name"], Levels.get_level(GameManager.current_level + 1)["name"]]
        else:
            overlay_label.text = "VICTORY! %s has fallen.\nAll outposts destroyed - you cleared Breach Wave!" % lvl["name"]
    else:
        Sfx.play("defeat")
        overlay_label.text = "DEFEAT - " + GameManager.defeat_reason
    next_button.visible = won and has_next
    marker.visible = false
    _refresh_ui()


func _open_menu(can_go_back: bool) -> void:
    _set_cursing(false)
    for i in menu_level_buttons.size():
        var d := Levels.get_level(i)
        var b := menu_level_buttons[i]
        b.disabled = not GameManager.is_level_unlocked(i)
        if b.disabled:
            b.text = "%d. %s   -   locked (win level %d)" % [i + 1, d["name"], i]
        else:
            b.text = "%d. %s   -   %d waves, %d lanes, base %d HP%s" % [
                i + 1, d["name"], d["waves"], d["lanes"].size(), d["base_hp"],
                "  [debug]" if i >= GameManager.unlocked_levels else ""]
    menu_back.visible = can_go_back
    menu.visible = true


func _load_level(index: int) -> void:
    _set_cursing(false)
    GameManager.current_level = index
    GameManager.show_menu = false
    get_tree().reload_current_scene()


func _on_restart() -> void:
    _load_level(GameManager.current_level)
