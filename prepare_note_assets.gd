extends SceneTree

func _initialize() -> void:
	var glove := Image.load_from_file("res://assets/notes/gloves/boxing_gloves/sprites/glove_L.png")
	glove.rotate_90(COUNTERCLOCKWISE)
	glove.resize(40, 32, Image.INTERPOLATE_LANCZOS)
	glove.save_png("res://assets/notes/glove_left.png")
	var star := Image.load_from_file("res://assets/notes/stars/sprites/star_gold.png")
	star.resize(32, 32, Image.INTERPOLATE_LANCZOS)
	star.save_png("res://assets/notes/magic_star.png")
	quit()
