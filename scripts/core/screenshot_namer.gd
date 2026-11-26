class_name ScreenshotNamer
extends RefCounted
## Pure, deterministic filename and path formatting for in-game screenshots.
##
## Holds no nodes and touches no filesystem: presentation code uses these
## helpers to build safe, collision-free `.png` names before writing or
## downloading viewport images.

const DEFAULT_PREFIX: String = "klaxxxon"
const DEFAULT_DIR: String = "user://screenshots"
const EXTENSION: String = ".png"


static func format_filename(
		timestamp: Dictionary,
		sequence: int = 0,
		prefix: String = DEFAULT_PREFIX) -> String:
	## Build a sanitized, sortable `.png` filename from a calendar dict.
	var safe_prefix: String = _sanitize_prefix(prefix)
	var year: int = clampi(int(timestamp.get("year", 2026)), 1970, 9999)
	var month: int = clampi(int(timestamp.get("month", 1)), 1, 12)
	var day: int = clampi(int(timestamp.get("day", 1)), 1, 31)
	var hour: int = clampi(int(timestamp.get("hour", 0)), 0, 23)
	var minute: int = clampi(int(timestamp.get("minute", 0)), 0, 59)
	var second: int = clampi(int(timestamp.get("second", 0)), 0, 59)
	var seq: int = clampi(sequence, 0, 999)
	return "%s_%04d%02d%02d_%02d%02d%02d_%03d%s" % [
		safe_prefix, year, month, day, hour, minute, second, seq, EXTENSION,
	]


static func screenshot_path(directory: String, filename: String) -> String:
	## Join a directory and validated screenshot filename safely.
	var base: String = directory.strip_edges()
	if base.is_empty():
		base = DEFAULT_DIR
	while base.ends_with("/") and base != "/" and not base.ends_with("://"):
		base = base.left(base.length() - 1)
	var safe_name: String = filename.get_file()
	if not is_valid_filename(safe_name):
		safe_name = format_filename({}, 0, DEFAULT_PREFIX)
	if base.ends_with("/"):
		return base + safe_name
	return base + "/" + safe_name


static func is_valid_filename(filename: String) -> bool:
	## True only for simple `.png` filenames free of path separators or traversal.
	if filename.length() <= EXTENSION.length() or not filename.ends_with(EXTENSION):
		return false
	if filename.contains("/") or filename.contains("\\") or filename.contains(".."):
		return false
	var stem: String = filename.left(filename.length() - EXTENSION.length())
	if stem.is_empty():
		return false
	for i in range(stem.length()):
		var ch: String = stem.substr(i, 1)
		if not _is_safe_char(ch):
			return false
	return true


static func _sanitize_prefix(prefix: String) -> String:
	var cleaned: String = ""
	for i in range(prefix.length()):
		var ch: String = prefix.substr(i, 1).to_lower()
		if _is_safe_char(ch):
			cleaned += ch
	return DEFAULT_PREFIX if cleaned.is_empty() else cleaned.left(24)


static func _is_safe_char(ch: String) -> bool:
	var code: int = ch.unicode_at(0)
	var is_digit: bool = code >= 48 and code <= 57
	var is_upper: bool = code >= 65 and code <= 90
	var is_lower: bool = code >= 97 and code <= 122
	return is_digit or is_upper or is_lower or ch == "_" or ch == "-"
