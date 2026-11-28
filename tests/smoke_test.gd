extends SceneTree
## Headless smoke test for BIOSPHERE phase 1 and phase 2 foundations.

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
	print("BIOSPHERE smoke test: validating world")
	for node_path in ["IsometricCamera", "SculptedTerrain", "TerrainCollision", "WaterBodies", "HUD", "HUD/WorldEditor"]:
		if not _check(world.get_node_or_null(node_path) != null, "Expected node %s" % node_path):
			return
	if not _check(world.heights.size() == (world.grid_resolution + 1) * (world.grid_resolution + 1), "Heightfield array size must match grid"):
		return
	if not _check(world.biomes.size() == world.heights.size(), "Biome data must align with terrain vertices"):
		return
	if not _check(world.water.size() == world.heights.size(), "Water data must align with terrain vertices"):
		return
	for biome_id in world.biomes:
		if not _check(biome_id >= 0 and biome_id < world.BIOME_NAMES.size(), "Biome id must be in range"):
			return
	if not _check(world._terrain_mesh_instance.mesh != null, "Terrain mesh must be generated"):
		return
	if not _check(world._terrain_body.get_child_count() > 0, "Terrain collision must exist"):
		return
	var mesh_count := _count_valid_meshes(world)
	if not _check(mesh_count > 0, "World must contain valid mesh instances"):
		return
	print("BIOSPHERE smoke test: verified %d meshes and terrain data" % mesh_count)

	print("BIOSPHERE smoke test: testing save/load data")
	world.save_world()
	if not _check(FileAccess.file_exists(world.SAVE_PATH), "Save file should be created"):
		return
	world.heights[0] += 2.0
	world.load_world()
	if not _check(absf(world.heights[0] - world._generated_height(-world.world_size * 0.5, -world.world_size * 0.5)) < 8.0, "Loaded height data should be restored"):
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(world.SAVE_PATH))

	print("BIOSPHERE smoke test: checking simulation clock")
	var clock := root.get_node_or_null("SimulationClock")
	if not _check(clock != null, "SimulationClock autoload must exist"):
		return
	clock.day = 1
	clock.hour = 8
	clock._elapsed = 0.0
	clock.set_paused(false)
	clock._process(3.1)
	if not _check(clock.hour == 9, "Clock should advance after one hour interval"):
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
