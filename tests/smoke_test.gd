extends SceneTree
## Headless smoke test for the first playable world foundation.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed_scene := load("res://scenes/main/main.tscn") as PackedScene
	assert(packed_scene != null, "Main scene must load")

	var world := packed_scene.instantiate()
	root.add_child(world)
	await process_frame

	assert(world.get_node_or_null("IsometricCamera") != null, "Isometric camera must exist")
	assert(world.get_node_or_null("SculptedTerrain") != null, "Terrain mesh must exist")
	assert(world.get_node_or_null("Lake") != null, "Lake must exist")
	assert(world.get_node_or_null("HUD") != null, "HUD must exist")

	var clock := root.get_node_or_null("SimulationClock")
	assert(clock != null, "SimulationClock autoload must exist")
	clock.day = 1
	clock.hour = 8
	clock._elapsed = 0.0
	clock.set_paused(false)
	clock._process(3.1)
	assert(clock.hour == 9, "Clock must advance one hour after one simulation interval")
	clock.set_paused(true)

	print("BIOSPHERE smoke test: PASS")
	quit(0)
