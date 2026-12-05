extends Node3D

func _ready() -> void:
	var art := preload("res://scripts/fort/site_era_art.gd").new()
	art.bind(self)
	art.apply(false)
