extends RefCounted
## Presentation helper for capturing viewport PNG screenshots on Desktop & Web.
##
## Uses `ScreenshotNamer` for sanitized, sortable `.png` filenames.  Desktop
## saves to `user://screenshots/` and logs the absolute OS path; Web exports
## trigger a browser PNG download via `JavaScriptBridge.download_buffer()`.

const Namer = preload("res://scripts/core/screenshot_namer.gd")

static var _sequence: int = 0


static func capture(
		viewport: Viewport,
		directory: String = Namer.DEFAULT_DIR) -> Dictionary:
	## Capture the current viewport frame to disk (or browser download on Web).
	if viewport == null:
		return {"ok": false, "path": "", "filename": "", "error": "missing viewport"}
	var texture: ViewportTexture = viewport.get_texture()
	if texture == null:
		return {"ok": false, "path": "", "filename": "", "error": "missing viewport texture"}
	var image: Image = texture.get_image()
	if image == null or image.is_empty():
		return {"ok": false, "path": "", "filename": "", "error": "empty frame image"}

	var timestamp: Dictionary = Time.get_datetime_dict_from_system()
	var filename: String = Namer.format_filename(timestamp, _sequence)
	_sequence = (_sequence + 1) % 1000
	if not Namer.is_valid_filename(filename):
		return {"ok": false, "path": "", "filename": "", "error": "invalid filename"}

	if OS.has_feature("web"):
		var png_bytes: PackedByteArray = image.save_png_to_buffer()
		if png_bytes.is_empty():
			return {"ok": false, "path": "", "filename": filename, "error": "png encode failed"}
		JavaScriptBridge.download_buffer(png_bytes, filename, "image/png")
		print("Screenshot downloaded: %s" % filename)
		return {"ok": true, "path": filename, "filename": filename, "error": ""}

	var target_path: String = Namer.screenshot_path(directory, filename)
	var abs_path: String = ProjectSettings.globalize_path(target_path)
	var abs_dir: String = abs_path.get_base_dir()
	var mk_err: Error = DirAccess.make_dir_recursive_absolute(abs_dir)
	if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
		return {
			"ok": false,
			"path": abs_path,
			"filename": filename,
			"error": "mkdir failed (%d)" % mk_err,
		}
	var save_err: Error = image.save_png(abs_path)
	if save_err != OK:
		return {
			"ok": false,
			"path": abs_path,
			"filename": filename,
			"error": "save_png failed (%d)" % save_err,
		}
	print("Screenshot saved: %s" % abs_path)
	return {"ok": true, "path": abs_path, "filename": filename, "error": ""}
