class_name MapBackground
extends Node2D
## Procedural map background per theme (fixed seed so it never changes).
## Decorations (trees, rocks, ...) keep clear of the lanes.

const W := 1152.0
const H := 648.0

var theme: String = "forest"
var lanes: Array = []   # Array of point lists, used to keep decorations off the road
var avoid: Array = []   # Tower spots (incl. future reinforcements) kept free of decorations


static func road_colors(t: String) -> Array[Color]:
    match t:
        "desert":
            return [Color(0.5, 0.33, 0.17), Color(0.74, 0.55, 0.33)]
        "castle":
            return [Color(0.3, 0.3, 0.32), Color(0.58, 0.57, 0.55)]
    return [Color(0.52, 0.38, 0.24), Color(0.85, 0.68, 0.47)]


func _draw() -> void:
    var rng := RandomNumberGenerator.new()
    rng.seed = 12345
    match theme:
        "desert":
            _desert(rng)
        "castle":
            _castle(rng)
        _:
            _forest(rng)


func _near_road(p: Vector2, margin: float) -> bool:
    for a in avoid:
        if p.distance_to(a) < margin + 10.0:
            return true
    for pts in lanes:
        for i in range(pts.size() - 1):
            var q := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
            if p.distance_to(q) < margin:
                return true
    return false


func _forest(rng: RandomNumberGenerator) -> void:
    draw_rect(Rect2(0, 0, W, H), Color(0.36, 0.63, 0.27))
    for i in range(700):
        var p := Vector2(rng.randf_range(0.0, W), rng.randf_range(0.0, H))
        var s := rng.randf_range(2.0, 4.0)
        draw_circle(p, s, Color(0.31, 0.56, 0.23, 0.55))
        draw_circle(p + Vector2(-1, -1), s * 0.5, Color(0.45, 0.72, 0.35, 0.5))
    for i in range(70):
        var p := Vector2(rng.randf_range(0.0, W), rng.randf_range(120.0, H))
        var r := rng.randf_range(10.0, 17.0)
        if _near_road(p, r + 28.0):
            continue
        draw_circle(p + Vector2(3, 4), r, Color(0, 0, 0, 0.18))
        draw_circle(p, r, Color(0.16, 0.4, 0.16))
        draw_circle(p + Vector2(-r * 0.3, -r * 0.3), r * 0.55, Color(0.24, 0.5, 0.2))


func _desert(rng: RandomNumberGenerator) -> void:
    draw_rect(Rect2(0, 0, W, H), Color(0.88, 0.75, 0.5))
    for i in range(500):
        var p := Vector2(rng.randf_range(0.0, W), rng.randf_range(0.0, H))
        draw_circle(p, rng.randf_range(1.5, 3.5), Color(0.8, 0.66, 0.42, 0.6))
    for i in range(40):
        var p := Vector2(rng.randf_range(0.0, W), rng.randf_range(0.0, H))
        var w := rng.randf_range(30.0, 70.0)
        draw_arc(p, w, PI * 1.15, PI * 1.85, 12, Color(0.78, 0.62, 0.38, 0.5), 2.0)
    for i in range(30):
        var p := Vector2(rng.randf_range(0.0, W), rng.randf_range(120.0, H))
        if _near_road(p, 40.0):
            continue
        if rng.randf() < 0.5:
            # cactus
            var g := Color(0.3, 0.55, 0.3)
            draw_rect(Rect2(p.x - 3, p.y - 14, 6, 18), g)
            draw_rect(Rect2(p.x - 10, p.y - 8, 4, 8), g)
            draw_rect(Rect2(p.x + 6, p.y - 11, 4, 8), g)
        else:
            draw_circle(p, rng.randf_range(5.0, 9.0), Color(0.6, 0.5, 0.38))


func _castle(rng: RandomNumberGenerator) -> void:
    draw_rect(Rect2(0, 0, W, H), Color(0.33, 0.5, 0.3))
    for i in range(600):
        var p := Vector2(rng.randf_range(0.0, W), rng.randf_range(0.0, H))
        draw_circle(p, rng.randf_range(2.0, 4.0), Color(0.28, 0.44, 0.26, 0.55))
    for i in range(45):
        var p := Vector2(rng.randf_range(0.0, W), rng.randf_range(120.0, H))
        if _near_road(p, 38.0):
            continue
        var s := rng.randf_range(8.0, 14.0)
        draw_rect(Rect2(p.x - s, p.y - s * 0.6, s * 2.0, s * 1.2), Color(0.48, 0.48, 0.5))
        draw_rect(Rect2(p.x - s, p.y - s * 0.6, s * 2.0, s * 1.2), Color(0.3, 0.3, 0.32), false, 1.5)
