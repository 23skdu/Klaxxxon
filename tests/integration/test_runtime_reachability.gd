extends GutTest
## Stronger than the text-only dead-code gate: walk the reference graph from
## every scene/presentation script through core preloads and class names, then
## fail when a core module is only reachable from verification code.
##
## Verification-only modules (none today) may be listed in ALLOWED_VERIFICATION
## with a documented reason.

const CORE_DIR: String = "res://scripts/core"
const PRESENTATION_DIR: String = "res://scripts/presentation"
const SCENES_DIR: String = "res://scenes"

const ALLOWED_VERIFICATION: Dictionary = {}


func _files_in(path: String, suffix: String) -> Array[String]:
	var result: Array[String] = []
	var dir: DirAccess = DirAccess.open(path)
	if dir == null:
		return result
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var full: String = path.path_join(entry)
		if dir.current_is_dir():
			result.append_array(_files_in(full, suffix))
		elif entry.ends_with(suffix):
			result.append(full)
		entry = dir.get_next()
	dir.list_dir_end()
	return result


func _read(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var text: String = file.get_as_text()
	file.close()
	return text


func _class_name(source: String) -> String:
	var regex: RegEx = RegEx.new()
	regex.compile("^class_name[ \\t]+([A-Za-z_][A-Za-z0-9_]*)")
	var match_result: RegExMatch = regex.search(source)
	if match_result == null:
		return ""
	return match_result.get_string(1)


func _references(source: String, stem: String, type_name: String) -> bool:
	if source.find(stem) >= 0:
		return true
	return not type_name.is_empty() and source.find(type_name) >= 0


func _runtime_source() -> String:
	var chunks: Array[String] = []
	for path in _files_in(PRESENTATION_DIR, ".gd"):
		chunks.append(_read(path))
	for path in _files_in(SCENES_DIR, ".tscn"):
		chunks.append(_read(path))
	chunks.append(_read("res://project.godot"))
	return "\n".join(chunks)


func test_every_core_module_is_runtime_reachable() -> void:
	var sources: Dictionary = {}
	for path in _files_in(CORE_DIR, ".gd"):
		sources[path.get_file().trim_suffix(".gd")] = _read(path)
	assert_true(sources.size() > 0)

	var class_names: Dictionary = {}
	for stem in sources.keys():
		class_names[stem] = _class_name(str(sources[stem]))

	var runtime: String = _runtime_source()
	var reachable: Dictionary = {}
	for stem in sources.keys():
		if _references(runtime, str(stem), str(class_names[stem])):
			reachable[stem] = true

	# Transitive closure: a module is live when any live module references it.
	var changed: bool = true
	while changed:
		changed = false
		for stem in reachable.keys():
			var source: String = str(sources[stem])
			for candidate in sources.keys():
				if reachable.has(candidate):
					continue
				if _references(source, str(candidate), str(class_names[candidate])):
					reachable[candidate] = true
					changed = true

	var unreachable: Array[String] = []
	for stem in sources.keys():
		if not reachable.has(stem) and not ALLOWED_VERIFICATION.has(stem):
			unreachable.append(str(stem))
	unreachable.sort()
	assert_eq(unreachable, [], "core modules not reachable from the live game")
