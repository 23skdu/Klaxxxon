extends RefCounted
## Web-only audio unlock helper.
##
## Browsers keep the WebAudio context suspended until a user gesture.  Both
## scene entry points call this once on the first keyboard, mouse or gamepad
## event; desktop builds are a no-op.

static func unlock(player: AudioStreamPlayer) -> bool:
	## Resume audio and restart the supplied music player after a gesture.
	if not OS.has_feature("web") or player == null:
		return false
	AudioServer.set_bus_mute(0, false)
	if player.stream != null and not player.playing:
		player.play()
	return true
