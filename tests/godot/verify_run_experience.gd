extends SceneTree
const Storage = preload("res://src/services/game_storage.gd")
func _init() -> void:
	if not Storage.prepare_test_directory():
		quit(2)
		return
	call_deferred("run")
func run() -> void:
	var result: Dictionary = await preload("res://tests/godot/run_experience_test.gd").new().run()
	for failure in result.failures: printerr(failure)
	print("%s run experience: %d assertions" % ["PASS" if result.failures.is_empty() else "FAIL", result.count])
	await process_frame
	await process_frame
	quit(0 if result.failures.is_empty() else 1)
