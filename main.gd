extends Node2D

const SCREEN_SIZE := Vector2(1000.0, 600.0)
const HIT_X := 245.0
const LANE_Y := [245.0, 365.0]
const HIT_WINDOW := 0.1
const PRE_ROLL := 3.0
const HANDLE_HALF_HEIGHT := 52.0
const SPEED_MIN := 1.0
const SPEED_MAX := 6.0
const SPEED_STEP := 0.1

@export var chart_offset_seconds: float = 0.0
@export var midi_path: String = "res://music/seeingdouble.mid"
@export var audio_path: String = "res://music/SeeingDouble.wav"

const PITCH_MAP := {
	48: {"lane": 0, "type": "physical"},
	50: {"lane": 1, "type": "physical"},
	52: {"lane": 0, "type": "magic"},
	54: {"lane": 1, "type": "magic"}
}

const BG := Color("0b1020")
const PANEL := Color("151d38")
const PANEL_LIGHT := Color("202a4d")
const BLUE := Color("52c7ff")
const PURPLE := Color("c879ff")
const WHITE := Color("f2f4ff")
const MUTED := Color("9eacd0")
const GOLD := Color("ffd166")
const FONT_PATH := "res://assets/fonts/public_pixel_font/PublicPixel.ttf"
const MENU_BG_PATH := "res://assets/background/mountain_dusk/parallax_mountain_pack/layers/parallax-mountain-bg.png"

var pixel_font: Font
var menu_background: Texture2D
var glove_texture: Texture2D
var star_texture: Texture2D
var screen: String = "menu"
var defender_y: float = LANE_Y[0]
var dragging := false
var current_type := "physical"
var score := 0
var combo := 0
var max_combo := 0
var perfect_count := 0
var miss_count := 0
var status_text := ""
var status_time := 0.0
var status_anchor := Vector2.ZERO
var notes: Array[Dictionary] = []
var chart: Array[Dictionary] = []
var music_player: AudioStreamPlayer
var menu_player: AudioStreamPlayer
var perfect_player: AudioStreamPlayer
var midi_player: Node
var song_time: float = -PRE_ROLL
var preparing := false
var finished := false
var import_message := ""
var music_volume := 100
var perfect_volume := 100
var note_speed := 5.0
var settings_dirty := false
var resolution_options: Array[Vector2i] = [Vector2i(1000, 600), Vector2i(1280, 768), Vector2i(1600, 960)]
var resolution_index := 0
var fullscreen := false
var dragging_music_slider := false
var dragging_perfect_slider := false

func _ready() -> void:
	pixel_font = load(FONT_PATH) as Font
	menu_background = load(MENU_BG_PATH) as Texture2D
	glove_texture = load("res://assets/notes/glove_blue.png") as Texture2D
	star_texture = load("res://assets/notes/star_purple.png") as Texture2D
	music_player = AudioStreamPlayer.new()
	music_player.name = "MusicPlayer"
	music_player.stream = load(audio_path) as AudioStream
	add_child(music_player)
	menu_player = AudioStreamPlayer.new()
	menu_player.name = "MenuMusic"
	menu_player.stream = load("res://music/ChillMenu.wav") as AudioStreamWAV
	if menu_player.stream != null:
		var menu_stream := menu_player.stream as AudioStreamWAV
		menu_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		menu_stream.loop_begin = 0
		menu_stream.loop_end = int(menu_stream.get_length() * menu_stream.mix_rate)
	add_child(menu_player)
	perfect_player = AudioStreamPlayer.new()
	perfect_player.name = "PerfectSound"
	perfect_player.stream = load("res://assets/audio/click1.wav") as AudioStream
	add_child(perfect_player)
	midi_player = ClassDB.instantiate("MidiPlayer")
	midi_player.name = "MidiPlayer"
	add_child(midi_player)
	midi_player.set("midi", load(midi_path))
	if music_player.stream == null:
		push_error("Cannot load WAV: " + audio_path)
		set_process(false)
		return
	_load_chart()
	music_player.finished.connect(_on_music_finished)
	_apply_audio_settings()
	_apply_display_settings()
	menu_player.play()
	queue_redraw()

func _load_chart() -> void:
	chart.clear()
	var ignored := 0
	var beyond_audio := 0
	var events: Array = midi_player.call("get_notes_in_range", 0.0, 86400.0)
	for event: Dictionary in events:
		if not bool(event.get("active", false)) or int(event.get("data", 0)) <= 0:
			continue
		var pitch := int(event["note"])
		if not PITCH_MAP.has(pitch):
			ignored += 1
			continue
		var target_time := float(event["time"]) + chart_offset_seconds
		if target_time < 0.0 or target_time >= music_player.stream.get_length():
			beyond_audio += 1
			continue
		chart.append({"time": target_time, "x": 0.0, "lane": PITCH_MAP[pitch]["lane"], "type": PITCH_MAP[pitch]["type"]})
	# The out-of-range events are discarded above. Remove the final three
	# remaining chart notes as requested for this first playable version.
	if chart.size() >= 3:
		chart.resize(chart.size() - 3)
	import_message = "CHART %d  |  UNMAPPED %d  |  OUTSIDE WAV %d  |  TAIL REMOVED 3" % [chart.size(), ignored, beyond_audio]
	print(import_message)

func _apply_display_settings() -> void:
	if fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(resolution_options[resolution_index])

func _apply_audio_settings() -> void:
	var music_db := linear_to_db(maxf(float(music_volume) / 100.0, 0.001))
	music_player.volume_db = music_db
	menu_player.volume_db = music_db
	perfect_player.volume_db = linear_to_db(maxf(float(perfect_volume) / 100.0, 0.001))

func _start_game() -> void:
	screen = "game"
	menu_player.stop()
	music_player.stop()
	notes = chart.duplicate(true)
	score = 0
	combo = 0
	max_combo = 0
	perfect_count = 0
	miss_count = 0
	status_text = ""
	status_time = 0.0
	defender_y = LANE_Y[0]
	current_type = "physical"
	dragging = false
	song_time = -PRE_ROLL
	preparing = true
	finished = false
	_apply_audio_settings()

func _return_to_menu() -> void:
	music_player.stop()
	screen = "menu"
	if not menu_player.playing:
		menu_player.play()
	preparing = false
	finished = false
	queue_redraw()

func _process(delta: float) -> void:
	if screen == "game":
		_process_game(delta)
	elif status_time > 0.0:
		status_time -= delta
	else:
		status_text = ""
	queue_redraw()

func _process_game(delta: float) -> void:
	if preparing:
		song_time = minf(song_time + delta, 0.0)
		if song_time >= 0.0:
			preparing = false
			music_player.play()
	if not preparing and not finished and music_player.playing:
		var audio_time: float = music_player.get_playback_position()
		audio_time += AudioServer.get_time_since_last_mix()
		audio_time -= AudioServer.get_output_latency()
		song_time = maxf(song_time, audio_time)
	_update_positions()
	if not finished:
		for note: Dictionary in notes.duplicate():
			var difference := float(note["time"]) - song_time
			if absf(difference) <= HIT_WINDOW:
				_try_hit(note)
			elif difference < -HIT_WINDOW:
				_miss(note)
	if status_time > 0.0:
		status_time -= delta
	else:
		status_text = ""

func _update_positions() -> void:
	var pixels_per_second := 52.0 * note_speed
	for note: Dictionary in notes:
		note["x"] = HIT_X + (float(note["time"]) - song_time) * pixels_per_second

func _on_music_finished() -> void:
	for note: Dictionary in notes.duplicate():
		_miss(note)
	finished = true
	screen = "result"
	status_text = "FINISHED"
	menu_player.stop()
	status_time = 2.0

func _try_hit(note: Dictionary) -> void:
	var lane_y: float = LANE_Y[int(note["lane"])]
	var correct_lane: bool = absf(defender_y - lane_y) <= 48.0
	var correct_type: bool = str(note["type"]) == current_type
	if correct_lane and correct_type:
		perfect_count += 1
		score += 100 + combo * 10
		combo += 1
		max_combo = maxi(max_combo, combo)
		status_text = "PERFECT"
		status_time = 0.55
		status_anchor = Vector2(HIT_X - 55.0, lane_y)
		perfect_player.play()
		notes.erase(note)

func _miss(note: Dictionary) -> void:
	miss_count += 1
	combo = 0
	status_text = "MISS"
	status_time = 0.55
	status_anchor = Vector2(HIT_X - 55.0, LANE_Y[int(note["lane"])])
	notes.erase(note)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_handle_click(event.position)
			if screen == "game":
				dragging = _is_on_handle(event.position)
			elif screen == "settings":
				dragging_music_slider = Rect2(300, 150, 410, 45).has_point(event.position)
				dragging_perfect_slider = Rect2(300, 230, 410, 45).has_point(event.position)
				_update_settings_slider(event.position)
		else:
			dragging = false
		dragging_music_slider = false
		dragging_perfect_slider = false
	if event is InputEventMouseMotion:
		if dragging and screen == "game":
			defender_y = clampf(event.position.y, 150.0, 460.0)
		elif screen == "settings" and (dragging_music_slider or dragging_perfect_slider):
			_update_settings_slider(event.position)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and screen != "menu":
			_return_to_menu()
		elif event.keycode == KEY_R and screen == "game":
			_start_game()
		elif event.keycode == KEY_SHIFT and screen == "game":
			current_type = "magic" if current_type == "physical" else "physical"

func _update_settings_slider(pos: Vector2) -> void:
	var value := int(round(clampf((pos.x - 310.0) / 380.0 * 100.0, 0.0, 100.0)))
	if dragging_music_slider:
		music_volume = value
	if dragging_perfect_slider:
		perfect_volume = value
	_apply_audio_settings()

func _handle_click(pos: Vector2) -> void:
	if screen == "menu":
		if Rect2(350, 300, 300, 66).has_point(pos):
			_start_game()
		elif Rect2(350, 390, 300, 66).has_point(pos):
			screen = "settings"
	elif screen == "result":
		if Rect2(270, 450, 200, 60).has_point(pos):
			_return_to_menu()
		elif Rect2(530, 450, 200, 60).has_point(pos):
			_start_game()
	elif screen == "settings":
		if Rect2(300, 545, 180, 45).has_point(pos):
			screen = "menu"
		elif Rect2(310, 175, 380, 24).has_point(pos):
			music_volume = int(clampf((pos.x - 310.0) / 380.0 * 100.0, 0.0, 100.0))
			_apply_audio_settings()
		elif Rect2(310, 255, 380, 24).has_point(pos):
			perfect_volume = int(clampf((pos.x - 310.0) / 380.0 * 100.0, 0.0, 100.0))
			_apply_audio_settings()
		elif Rect2(245, 365, 54, 48).has_point(pos):
			_set_speed(note_speed - SPEED_STEP)
		elif Rect2(700, 365, 54, 48).has_point(pos):
			_set_speed(note_speed + SPEED_STEP)
		elif Rect2(235, 430, 54, 44).has_point(pos):
			resolution_index = posmod(resolution_index - 1, resolution_options.size())
			_apply_display_settings()
		elif Rect2(700, 430, 54, 44).has_point(pos):
			resolution_index = (resolution_index + 1) % resolution_options.size()
			_apply_display_settings()
		elif Rect2(280, 490, 440, 44).has_point(pos):
			fullscreen = not fullscreen
			_apply_display_settings()
		elif Rect2(700, 545, 180, 45).has_point(pos):
			_apply_audio_settings()
			_apply_display_settings()
			settings_dirty = false
			screen = "menu"

func _set_speed(value: float) -> void:
	note_speed = snappedf(clampf(value, SPEED_MIN, SPEED_MAX), SPEED_STEP)

func _is_on_handle(position: Vector2) -> bool:
	return position.x >= 205.0 and position.x <= 285.0 and absf(position.y - defender_y) <= HANDLE_HALF_HEIGHT

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, SCREEN_SIZE), BG)
	_draw_background_decor()
	if screen == "menu":
		_draw_menu()
	elif screen == "settings":
		_draw_settings()
	elif screen == "result":
		_draw_result()
	else:
		_draw_game()

func _draw_background_decor() -> void:
	for i in range(12):
		var x := float((i * 127) % 1000)
		var y := float((i * 71) % 600)
		draw_rect(Rect2(x, y, 2, 2), Color(0.35, 0.5, 0.9, 0.25))

func _draw_menu() -> void:
	if menu_background != null:
		draw_texture_rect(menu_background, Rect2(0, 0, SCREEN_SIZE.x, SCREEN_SIZE.y), false, Color(1, 1, 1, 0.78))
	draw_rect(Rect2(0, 0, SCREEN_SIZE.x, SCREEN_SIZE.y), Color(0.04, 0.05, 0.16, 0.38))
	draw_string(pixel_font, Vector2(250, 168), "SHIFT", HORIZONTAL_ALIGNMENT_LEFT, -1, 72, BLUE)
	draw_string(pixel_font, Vector2(395, 238), "DEFENDER", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, PURPLE)
	draw_string(pixel_font, Vector2(330, 270), "A RHYTHM OF TWO POWERS", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MUTED)
	_draw_button(Rect2(350, 300, 300, 66), "START", BLUE)
	_draw_button(Rect2(350, 390, 300, 66), "SETTINGS", PURPLE)
	draw_string(pixel_font, Vector2(350, 535), "DRAG  |  SHIFT  |  DEFEND", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, MUTED)

func _draw_settings() -> void:
	draw_string(pixel_font, Vector2(370, 88), "SETTINGS", HORIZONTAL_ALIGNMENT_LEFT, -1, 38, WHITE)
	_draw_slider("MUSIC VOLUME", music_volume, 310, 170, 380)
	_draw_slider("PERFECT SOUND", perfect_volume, 310, 250, 380)
	draw_string(pixel_font, Vector2(310, 345), "NOTE FLOW SPEED", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, MUTED)
	_draw_button(Rect2(245, 365, 54, 48), "-", PURPLE)
	draw_string(pixel_font, Vector2(420, 403), "%.1f" % note_speed, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, WHITE)
	_draw_button(Rect2(700, 365, 54, 48), "+", PURPLE)
	draw_string(pixel_font, Vector2(175, 403), "1.0", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, MUTED)
	draw_string(pixel_font, Vector2(770, 403), "6.0", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, MUTED)
	draw_string(pixel_font, Vector2(310, 435), "RESOLUTION", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MUTED)
	_draw_button(Rect2(235, 430, 54, 44), "<", PURPLE)
	var resolution_label := "%d x %d" % [resolution_options[resolution_index].x, resolution_options[resolution_index].y]
	draw_string(pixel_font, Vector2(390, 460), resolution_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, WHITE)
	_draw_button(Rect2(700, 430, 54, 44), ">", PURPLE)
	_draw_button(Rect2(280, 490, 440, 44), "FULLSCREEN: " + ("ON" if fullscreen else "OFF"), PURPLE)
	_draw_button(Rect2(300, 545, 180, 45), "BACK", MUTED)
	_draw_button(Rect2(700, 545, 180, 45), "DONE", BLUE)

func _draw_slider(label: String, value: int, x: float, y: float, width: float) -> void:
	draw_string(pixel_font, Vector2(x, y - 22), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, MUTED)
	draw_rect(Rect2(x, y, width, 8), PANEL_LIGHT)
	draw_rect(Rect2(x, y, width * value / 100.0, 8), BLUE)
	draw_circle(Vector2(x + width * value / 100.0, y + 4), 12, WHITE)
	draw_string(pixel_font, Vector2(x + width + 25, y + 10), "%d" % value, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, WHITE)

func _draw_button(rect: Rect2, label: String, color: Color) -> void:
	draw_rect(rect.grow(5), Color(color, 0.12))
	draw_rect(rect, PANEL)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 4)), color)
	draw_string(pixel_font, rect.position + Vector2(0, rect.size.y * 0.64), label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 22, color)

func _draw_result() -> void:
	draw_string(pixel_font, Vector2(355, 105), "STAGE CLEAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 38, GOLD)
	draw_string(pixel_font, Vector2(330, 180), "SCORE       %06d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, WHITE)
	draw_string(pixel_font, Vector2(330, 225), "MAX COMBO   %02d" % max_combo, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, GOLD)
	draw_string(pixel_font, Vector2(330, 270), "PERFECT     %02d" % perfect_count, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, BLUE)
	draw_string(pixel_font, Vector2(330, 315), "MISS        %02d" % miss_count, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, PURPLE)
	_draw_button(Rect2(270, 450, 200, 60), "MAIN MENU", MUTED)
	_draw_button(Rect2(530, 450, 200, 60), "RETRY", BLUE)

func _draw_game() -> void:
	draw_string(pixel_font, Vector2(40, 52), "SHIFT DEFENDER", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, WHITE)
	draw_string(pixel_font, Vector2(40, 82), "SEEING DOUBLE  |  ARTIST: NOT JAM", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, MUTED)
	draw_string(pixel_font, Vector2(40, 108), "DRAG HANDLE  |  SHIFT: CHANGE TYPE  |  ESC: MENU", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, MUTED)
	draw_string(pixel_font, Vector2(700, 52), "SCORE %06d" % score, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, WHITE)
	draw_string(pixel_font, Vector2(700, 82), "COMBO %02d" % combo, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GOLD)
	draw_rect(Rect2(90, 145, 820, 320), PANEL)
	for lane_y in LANE_Y:
		draw_line(Vector2(110, lane_y), Vector2(900, lane_y), Color("53617d"), 3)
		draw_line(Vector2(110, lane_y - 18), Vector2(900, lane_y - 18), Color("29344d"), 1)
		draw_line(Vector2(110, lane_y + 18), Vector2(900, lane_y + 18), Color("29344d"), 1)
	draw_line(Vector2(HIT_X, 150), Vector2(HIT_X, 460), Color(WHITE, 0.35), 2)
	var line_color := BLUE if current_type == "physical" else PURPLE
	draw_line(Vector2(HIT_X - 11, defender_y - HANDLE_HALF_HEIGHT), Vector2(HIT_X - 11, defender_y + HANDLE_HALF_HEIGHT), line_color, 18)
	draw_circle(Vector2(HIT_X - 11, defender_y - HANDLE_HALF_HEIGHT), 9, line_color)
	draw_circle(Vector2(HIT_X - 11, defender_y + HANDLE_HALF_HEIGHT), 9, line_color)
	for note: Dictionary in notes:
		if float(note["x"]) < -40 or float(note["x"]) > SCREEN_SIZE.x + 40:
			continue
		var p := Vector2(float(note["x"]), LANE_Y[int(note["lane"])])
		var c := BLUE if note["type"] == "physical" else PURPLE
		if note["type"] == "physical" and glove_texture != null:
			draw_texture_rect(glove_texture, Rect2(p - Vector2(28, 22), Vector2(56, 44)), false)
		elif note["type"] == "magic" and star_texture != null:
			draw_texture_rect(star_texture, Rect2(p - Vector2(22, 22), Vector2(44, 44)), false)
		else:
			draw_circle(p, 22, c)
	var type_label := "PHYSICAL" if current_type == "physical" else "MAGIC"
	draw_string(pixel_font, Vector2(760, 125), type_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, line_color)
	if status_text != "":
		var alpha := clampf(status_time / 0.55, 0.0, 1.0)
		var status_color := GOLD if status_text == "PERFECT" else Color("ff6b9d")
		draw_string(pixel_font, status_anchor + Vector2(-10, -24), status_text, HORIZONTAL_ALIGNMENT_RIGHT, 0, 30 + int((1.0 - alpha) * 8.0), Color(status_color, alpha))
		for i in range(6):
			var angle := float(i) * TAU / 6.0
			var radius := 34.0 + (1.0 - alpha) * 20.0
			draw_line(status_anchor + Vector2(cos(angle), sin(angle)) * 12.0, status_anchor + Vector2(cos(angle), sin(angle)) * radius, Color(status_color, alpha), 3)
	if preparing:
		draw_rect(Rect2(0, 0, SCREEN_SIZE.x, SCREEN_SIZE.y), Color(BG, 0.35))
		draw_string(pixel_font, Vector2(350, 180), "GET READY", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, WHITE)
	if finished:
		draw_string(pixel_font, Vector2(350, 180), "FINISHED", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, WHITE)
	draw_string(pixel_font, Vector2(40, 510), "PERFECT %d   MISS %d" % [perfect_count, miss_count], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, MUTED)
	draw_string(pixel_font, Vector2(40, 545), "R: RETRY", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, MUTED)

# Kept as a fallback for old saved scenes; gameplay uses CC0 PNG textures above.
func _draw_fist(center: Vector2, color: Color) -> void:
	var points := PackedVector2Array([
		center + Vector2(-25, -10), center + Vector2(-18, -25), center + Vector2(-8, -25),
		center + Vector2(-4, -34), center + Vector2(6, -32), center + Vector2(9, -23),
		center + Vector2(19, -27), center + Vector2(25, -17), center + Vector2(19, -4),
		center + Vector2(27, 4), center + Vector2(20, 18), center + Vector2(2, 27),
		center + Vector2(-18, 20), center + Vector2(-27, 6)
	])
	draw_colored_polygon(points, color)
	draw_polyline(points, WHITE, 3, true)
	draw_line(center + Vector2(-13, -17), center + Vector2(10, -14), WHITE, 2)
	draw_line(center + Vector2(-14, -5), center + Vector2(12, -3), WHITE, 2)

func _draw_star(center: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(10):
		var angle := -PI / 2.0 + float(i) * PI / 5.0
		var radius := 28.0 if i % 2 == 0 else 12.0
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	draw_colored_polygon(points, color)
	draw_polyline(points, WHITE, 3, true)
