extends Node2D

const SEAL := preload("res://assets/fort/exit_seal.svg")
const ICON_SIZE := 32.0
const MARGIN := 30.0
const FortHUD := preload("res://scripts/fort/hud_theme.gd")


var direction := Vector2.DOWN
var offscreen := false


func place(camera: Camera3D, anchor: Node3D, header: Control, objective: Control, hints: Control) -> void:
	var view := get_viewport_rect()
	var center := view.get_center()
	var world := anchor.global_position
	var projected := camera.unproject_position(world)
	var behind := camera.is_position_behind(world)
	var ray := projected - center
	if behind and camera.projection != Camera3D.PROJECTION_ORTHOGONAL:
		ray = -ray
	if ray.is_zero_approx():
		ray = Vector2.DOWN
	ray = ray.normalized()
	offscreen = behind or not view.has_point(projected)
	var safe := view.grow(-MARGIN)
	if header.is_visible_in_tree():
		safe = safe.intersection(Rect2(Vector2(0, header.get_global_rect().end.y + MARGIN), view.size))
	if not safe.has_area():
		hide()
		return
	var point := projected + Vector2.UP * 29.0
	if offscreen:
		point = center + ray * _distance_to_edge(center, ray, safe)
	point = point.clamp(safe.position, safe.end)
	for item: Control in [hints, objective]:
		if item and item.is_visible_in_tree():
			var blocked := item.get_global_rect().grow(MARGIN)
			if blocked.has_point(point):
				var inward := point.direction_to(center)
				point += inward * (_distance_to_edge(point, inward, blocked) + 1.0)
	position = point.round()
	direction = ray if offscreen else position.direction_to(projected)
	if direction.is_zero_approx():
		direction = Vector2.DOWN
	show()
	queue_redraw()


# Distance from an interior point along a ray to the first rectangle edge.
func _distance_to_edge(origin: Vector2, ray: Vector2, box: Rect2) -> float:
	var x := INF
	var y := INF
	if not is_zero_approx(ray.x):
		x = ((box.end.x if ray.x > 0 else box.position.x) - origin.x) / ray.x
	if not is_zero_approx(ray.y):
		y = ((box.end.y if ray.y > 0 else box.position.y) - origin.y) / ray.y
	return minf(x, y)


func _draw() -> void:
	draw_texture_rect(SEAL, Rect2(-Vector2.ONE * ICON_SIZE / 2, Vector2.ONE * ICON_SIZE), false)
	# The gate stays upright. Only its pointer turns toward the destination.
	draw_set_transform(Vector2.ZERO, direction.angle() - PI / 2)
	var tip := 28.0 if offscreen else 23.0
	var wing := 8.5 if offscreen else 5.0
	var arrow := PackedVector2Array([Vector2(-wing, 16), Vector2(0, tip), Vector2(wing, 16), Vector2(0, 19)])
	draw_colored_polygon(arrow, FortHUD.PAPER)
	arrow.append(arrow[0])
	draw_polyline(arrow, FortHUD.INK, 1.4, true)
