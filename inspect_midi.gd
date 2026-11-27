extends SceneTree

func _initialize() -> void:
	var player = ClassDB.instantiate("MidiPlayer")
	if player == null:
		print("MidiPlayer unavailable")
		quit(1)
		return
	root.add_child(player)
	for property in player.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE or str(property["name"]).contains("midi") or str(property["name"]).contains("offset"):
			print("PROPERTY ", property)
	for method in player.get_method_list():
		if str(method["name"]) in ["get_notes_in_range", "get_notes_around", "link_audio_stream_player", "play", "get_playback_position"]:
			print("METHOD ", method)
	player.set("midi", load("res://music/seeingdouble.mid"))
	var counts: Dictionary = {}
	var last_time: float = 0.0
	for event in player.call("get_notes_in_range", 0.0, 3600.0):
		if not event.get("active", false):
			continue
		var key: String = "track=%s pitch=%s" % [event["track"], event["note"]]
		counts[key] = int(counts.get(key, 0)) + 1
		last_time = maxf(last_time, float(event["time"]))
	print("SUMMARY ", counts, " last_note=", last_time)
	var audio: AudioStream = load("res://music/SeeingDouble.wav")
	print("AUDIO_SECONDS ", audio.get_length())
	quit()
