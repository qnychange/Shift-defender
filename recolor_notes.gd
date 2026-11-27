extends SceneTree

func recolor(path: String, output: String, target: Color, rotate_left: bool = false) -> void:
	var image := Image.load_from_file(path)
	if image == null:
		push_error("Could not load " + path)
		return
	image.convert(Image.FORMAT_RGBA8)
	for y in range(image.get_height()):
		for x in range(image.get_width()):
			var source := image.get_pixel(x, y)
			if source.a <= 0.01:
				continue
			var luminance := source.r * 0.299 + source.g * 0.587 + source.b * 0.114
			var brightness := clampf(0.42 + luminance * 0.85, 0.0, 1.0)
			image.set_pixel(x, y, Color(target.r * brightness, target.g * brightness, target.b * brightness, source.a))
	if rotate_left:
		image.rotate_90(COUNTERCLOCKWISE)
		image.resize(40, 32, Image.INTERPOLATE_LANCZOS)
	else:
		image.resize(32, 32, Image.INTERPOLATE_LANCZOS)
	image.save_png(output)

func _initialize() -> void:
	recolor("res://assets/notes/gloves/boxing_gloves/sprites/glove_L.png", "res://assets/notes/glove_blue.png", Color("38a9ff"), true)
	recolor("res://assets/notes/stars/sprites/star_gold.png", "res://assets/notes/star_purple.png", Color("c879ff"))
	quit()
