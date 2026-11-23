extends RefCounted
## Stores this attempt's movement samples. Resuming from a sample removes its old future.

const FACINGS := ["down", "up", "side"]

var positions := PackedVector3Array()
var directions := PackedByteArray()
var sample_rate := Engine.physics_ticks_per_second


func record(player: CharacterBody3D) -> void:
	positions.append(player.global_position)
	var direction := FACINGS.find(player.facing)
	directions.append(direction + (3 if player.billboard.flip_h else 0))


func last_sample() -> int:
	return positions.size() - 1


func show_sample(player: CharacterBody3D, index: int) -> void:
	var direction := directions[index]
	player.restore_timeline_pose(positions[index], FACINGS[direction % 3], direction >= 3)


func discard_after(index: int) -> void:
	positions.resize(index + 1)
	directions.resize(index + 1)
