extends RichTextEffect


func _process_custom_fx(glyph: CharFXTransform) -> bool:
	var index := glyph.range.x
	var tick := floori(glyph.elapsed_time * float(glyph.env.hz))
	var amplitude := float(glyph.env.amplitude)
	var x := fposmod(sin(float(index + 1) * 12.9898 + float(tick) * 78.233) * 43758.5453, 1.0)
	var y := fposmod(sin(float(index + 1) * 93.9898 + float(tick) * 27.719) * 24634.6345, 1.0)
	glyph.offset += (Vector2(x, y) * 2.0 - Vector2.ONE) * amplitude
	return true
