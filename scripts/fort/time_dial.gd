extends Control

const FortHUD := preload("res://scripts/fort/hud_theme.gd")
var progress := 0.0
var seconds := 0.0

func display(fraction: float, elapsed: float) -> void:
	progress = clampf(fraction, 0.0, 1.0)
	seconds = elapsed
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.47
	draw_circle(center, radius, FortHUD.PANEL, true, -1, true)
	draw_arc(center, radius, 0, TAU, 96, FortHUD.EDGE, 1.6, true)
	if progress > 0:
		draw_arc(center, radius - 3, -PI / 2, -PI / 2 + TAU * progress, 96, FortHUD.ACCENT, 2, true)
	for tick in 60:
		var ray := Vector2.UP.rotated(TAU * tick / 60.0)
		var major := tick % 5 == 0
		draw_line(center + ray * (radius - 6), center + ray * (radius - (12 if major else 8)), FortHUD.ACCENT if major else FortHUD.EDGE, 1.5 if major else 1.0, true)
	var minute := Vector2.UP.rotated(TAU * seconds / 3600.0)
	var second := Vector2.UP.rotated(TAU * seconds / 60.0)
	draw_line(center - minute * 3, center + minute * radius * 0.45, FortHUD.ACCENT, 3.4, true)
	draw_line(center - second * 6, center + second * radius * 0.74, FortHUD.PAPER, 1.7, true)
	draw_circle(center, 3, FortHUD.ACCENT, true, -1, true)
