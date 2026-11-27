extends SceneTree
## Headless smoke test for the first playable world foundation.

func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error("BIOSPHERE smoke test: " + message)
		quit(1)
		return false
	return true


func _run() -> void:
	print("BIOSPHERE smoke test: loading main scene")
	var packed_scene := load("res://scenes/main/main.tscn") as PackedScene
	if not _check(packed_scene != null, "Main scene must load"):
		return

	var world := packed_scene.instantiate()
	root.add_child(world)
	await process_frame
	print("BIOSPHERE smoke test: checking generated world")
	if not _check(world.get_node_or_null("IsometricCamera") != null, "Isometric camera must exist"):
		return
	if not _check(world.get_node_or_null("SculptedTerrain") != null, "Terrain mesh must exist"):
		return
	if not _check(world.get_node_or_null("Lake") != null, "Lake must exist"):
		return
	if not _check(world.get_node_or_null("HUD") != null, "HUD must exist"):
		return

	var mesh_count := _count_valid_meshes(world)
	if not _check(mesh_count > 0, "Generated world must contain valid mesh instances"):
		return
	print("BIOSPHERE smoke test: verified %d mesh instances" % mesh_count)

	print("BIOSPHERE smoke test: checking simulation clock")
	var clock := root.get_node_or_null("SimulationClock")
	if not _check(clock != null, "SimulationClock autoload must exist"):
		return
	clock.day = 1
	clock.hour = 8
	clock._elapsed = 0.0
	clock.set_paused(false)
	clock._process(3.1)
	if not _check(clock.hour == 9, "Clock must advance one hour after one simulation interval"):
		return
	clock.set_paused(true)

	print("BIOSPHERE smoke test: PASS")
	world.queue_free()
	await process_frame
	quit(0)


func _count_valid_meshes(node: Node) -> int:
	var count := 0
	if node is MeshInstance3D:
		if not _check(node.mesh != null, "MeshInstance3D '%s' has no mesh" % node.name):
			return -1
		count += 1
	for child in node.get_children():
		var child_count := _count_valid_meshes(child)
		if child_count < 0:
			return -1
		count += child_count
	return count
