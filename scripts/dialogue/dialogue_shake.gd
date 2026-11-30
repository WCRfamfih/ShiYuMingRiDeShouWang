extends RichTextEffect


func _process_custom_fx(glyph: CharFXTransform) -> bool:
	var index := glyph.range.x
	var tick := floori(glyph.elapsed_time * float(glyph.env.hz))
	var amplitude := float(glyph.env.amplitude)
	var y := fposmod(sin(float(index + 1) * 93.9898 + float(tick) * 27.719) * 24634.6345, 1.0)
	glyph.offset.y += (y * 2.0 - 1.0) * amplitude
	return true
