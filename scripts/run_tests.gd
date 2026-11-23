extends SceneTree
## Headless smoke runner: load and instantiate every core GDScript class.
##
## Invoked as: godot --headless -s scripts/run_tests.gd

const CORE_DIR: String = "res://scripts/core"

var _failures: int = 0


func _initialize() -> void:
	var directory: DirAccess = DirAccess.open(CORE_DIR)
	if directory == null:
		push_error("Unable to open core script directory: " + CORE_DIR)
		_failures += 1
		_finish()
		return

	var filenames: Array[String] = []
	directory.list_dir_begin()
	var filename: String = directory.get_next()
	while filename != "":
		if not directory.current_is_dir() and filename.ends_with(".gd"):
			filenames.append(filename)
		filename = directory.get_next()
	directory.list_dir_end()
	filenames.sort()

	for script_name in filenames:
		_check_script(script_name)
	_finish()


func _check_script(filename: String) -> void:
	var path: String = CORE_DIR.path_join(filename)
	var loaded: Resource = ResourceLoader.load(path)
	if loaded == null:
		_fail(filename, "could not be loaded")
		return

	var script: GDScript = loaded as GDScript
	if script == null:
		_fail(filename, "is not a GDScript")
		return
	if not script.can_instantiate():
		_fail(filename, "cannot be instantiated")
		return

	# Guard the dynamic constructor call. RefCounted instances are released
	# automatically when they go out of scope; freeing them is an error.
	var instance: Object = script.new()
	if instance == null:
		_fail(filename, "new() returned null")
		return
	if not (instance is RefCounted):
		instance.free()
	print("PASS: " + filename)


func _fail(filename: String, reason: String) -> void:
	print("FAIL: " + filename + " (" + reason + ")")
	_failures += 1


func _finish() -> void:
	if _failures > 0:
		print("Headless smoke runner FAILED: %d script(s) failed." % _failures)
		quit(1)
		return
	print("Headless smoke runner PASSED: all core scripts instantiated.")
	quit(0)
