extends Node

const CROSSFADE_SECONDS := 0.85
const CLOSED_CUTOFF_HZ := 680.0
const OPEN_CUTOFF_HZ := 20500.0
const FUTURE_LEVEL_DB := -9.5
const PAST_LEVEL_DB := -9.0

@onready var _future: AudioStreamPlayer = $Future
@onready var _past: AudioStreamPlayer = $Past

var _future_filter: AudioEffectLowPassFilter
var _past_filter: AudioEffectLowPassFilter
var _transition: Tween
var _past_mix := 0.0
var _target_past := false
var _gain := 0.0
var _envelope: Tween


func _ready() -> void:
	_future_filter = AudioServer.get_bus_effect(AudioServer.get_bus_index(_future.bus), 0) as AudioEffectLowPassFilter
	_past_filter = AudioServer.get_bus_effect(AudioServer.get_bus_index(_past.bus), 0) as AudioEffectLowPassFilter
	_apply_mix(0.0)


func set_active(active: bool, fade_seconds: float) -> void:
	if _envelope:
		_envelope.kill()
	if active and not _future.playing:
		_apply_mix(1.0 if _target_past else 0.0)
		# Both playheads start on the same audio mix block.
		AudioServer.lock()
		_future.play()
		_past.play()
		AudioServer.unlock()
	_envelope = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_envelope.tween_method(_set_gain, _gain, 1.0 if active else 0.0, fade_seconds)
	if not active:
		_envelope.tween_callback(_future.stop)
		_envelope.tween_callback(_past.stop)


func _set_gain(gain: float) -> void:
	_gain = gain
	_apply_levels()


func set_past(past: bool) -> void:
	if past == _target_past:
		return
	_target_past = past
	if _transition:
		_transition.kill()
	var target := 1.0 if past else 0.0
	if not _future.playing:
		_apply_mix(target)
		return
	var duration := maxf(0.12, CROSSFADE_SECONDS * absf(target - _past_mix))
	_transition = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_transition.tween_method(_apply_mix, _past_mix, target, duration)


func _apply_mix(past_mix: float) -> void:
	_past_mix = past_mix
	var future_mix := 1.0 - past_mix
	_apply_levels()
	var cutoff_ratio := OPEN_CUTOFF_HZ / CLOSED_CUTOFF_HZ
	_future_filter.cutoff_hz = CLOSED_CUTOFF_HZ * pow(cutoff_ratio, future_mix)
	_past_filter.cutoff_hz = CLOSED_CUTOFF_HZ * pow(cutoff_ratio, past_mix)


func _apply_levels() -> void:
	_future.volume_linear = _gain * db_to_linear(FUTURE_LEVEL_DB) * sqrt(1.0 - _past_mix)
	_past.volume_linear = _gain * db_to_linear(PAST_LEVEL_DB) * sqrt(_past_mix)
