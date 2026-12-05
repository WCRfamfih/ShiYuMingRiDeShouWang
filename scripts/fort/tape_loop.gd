extends AudioStreamPlayer

const OBJECT := [preload("res://assets/audio/sfx/时间控制LOOP.ogg"), preload("res://assets/audio/sfx/时间控制LOOP_reverse.ogg")]
const SELF := [preload("res://assets/audio/sfx/自身时间回溯LOOP.ogg"), preload("res://assets/audio/sfx/自身时间回溯LOOP_reverse.ogg")]
const Sfx := preload("res://scripts/fort/game_sfx.gd")

var clips: Array
var speed := 0.0
var target := 0.0
var backwards := false
var tuning := 1.0
var phase := 0.0
var hold := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	bus = &"SFX"

func drive(direction: float) -> void:
	if direction == 0:
		return
	if target == 0.0 and playing:
		tuning = Sfx.onset_pitch()
	target = signf(direction)
	hold = 0.10

func brake() -> void:
	target = 0.0
	hold = 0.0

func _process(delta: float) -> void:
	hold -= delta
	if hold <= 0.0 or get_tree().paused:
		brake()
	if target == 0.0 and speed == 0.0:
		return
	# Brake through zero before engaging the other side of the tape.
	var reversing := speed * target < 0.0
	var goal := 0.0 if reversing else target
	speed = move_toward(speed, goal, delta / (0.22 if goal == 0.0 else 0.16))
	var rate := smoothstep(0.0, 1.0, absf(speed))
	var reverse_now := speed < 0.0
	if playing and (speed == 0.0 or backwards != reverse_now):
		var elapsed := get_playback_position()
		phase = fposmod(stream.get_length() - elapsed if backwards else elapsed, stream.get_length())
		stop()
	if speed == 0.0:
		return
	if not playing:
		tuning = Sfx.onset_pitch()
	pitch_scale = maxf(.015, rate * tuning)
	volume_db = -9.0 + linear_to_db(maxf(.001, rate))
	if not playing:
		backwards = reverse_now
		stream = clips[int(backwards)]
		var start := stream.get_length() - phase if backwards else phase
		play(fposmod(start, stream.get_length()))
