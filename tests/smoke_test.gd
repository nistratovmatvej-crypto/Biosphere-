extends SceneTree
## Regression tests for BIOSPHERE phases 1, 2 and 3.

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> bool:
	if not condition:
		push_error("BIOSPHERE smoke test: " + message)
		quit(1)
		return false
	return true

func _run() -> void:
	print("BIOSPHERE tests: loading scene")
	var packed_scene := load("res://scenes/main/main.tscn") as PackedScene
	if not _check(packed_scene != null, "Main scene must load"):
		return
	var world := packed_scene.instantiate()
	root.add_child(world)
	await process_frame

	for path in ["IsometricCamera","SculptedTerrain","TerrainCollision","WaterBodies","Vegetation","HUD","HUD/WorldEditor"]:
		if not _check(world.get_node_or_null(path) != null, "Missing node: " + path):
			return
	if not _check(world.heights.size() == (world.grid_resolution+1)*(world.grid_resolution+1), "Height data grid dimensions"):
		return
	if not _check(world.biomes.size() == world.heights.size(), "Biome array aligns with height data"):
		return
	if not _check(world.water.size() == world.heights.size(), "Water array aligns with height data"):
		return
	var seeded_water := 0
	for amount in world.water:
		if amount > 0.01:
			seeded_water += 1
	if not _check(seeded_water > 0, "Generated world includes a natural starting lake"):
		return
	if not _check(world._terrain_mesh_instance.mesh != null, "Terrain mesh generated"):
		return
	if not _check(world._terrain_body.get_child_count() > 0, "Terrain collision created"):
		return
	var terrain_collision := world._terrain_body.get_child(0) as CollisionShape3D
	if not _check(terrain_collision.shape is ConcavePolygonShape3D and (terrain_collision.shape as ConcavePolygonShape3D).get_faces().size() > 0, "Terrain collision contains the generated heightfield faces"):
		return
	for id in world.biomes:
		if not _check(id >= 0 and id < world.BIOME_NAMES.size(), "Biome index in valid range"):
			return
	var mesh_count := _count_valid_meshes(world)
	if not _check(mesh_count >= 140, "Procedural world has expected mesh content"):
		return
	var stone_count := world.get_tree().get_nodes_in_group("biosphere_stone").size()
	var deadwood_count := world.get_tree().get_nodes_in_group("biosphere_deadwood").size()
	if not _check(stone_count == world.rock_count, "Rock scatter uses the configured stone count"):
		return
	if not _check(deadwood_count == 14, "Natural deadwood scatter is generated and terrain-linked"):
		return
	if not _check(world._water_material is ShaderMaterial, "Water uses the authored depth-aware material"):
		return
	for texture_path in [
		"res://assets/terrain/ground_atlas.svg",
		"res://assets/environment/stone_atlas.svg",
		"res://assets/environment/bark_atlas.svg",
		"res://assets/environment/water_atlas.svg",
		"res://assets/plants/foliage_atlas.svg"
	]:
		if not _check(FileAccess.file_exists(texture_path), "Original material texture is present: " + texture_path):
			return
	if not _check(world._terrain_mesh_instance.material_override is ShaderMaterial, "Terrain uses its authored material shader"):
		return
	print("BIOSPHERE tests: texture atlases, world materials and diorama props OK (%d mesh instances)" % mesh_count)
	var vegetation := world.get_node("Vegetation")
	if not _check(vegetation.plants.size() >= 100, "Vegetation population seeded"):
		return
	if not _check(vegetation.SPECIES.size() >= 12, "Species catalog has diverse plants"):
		return
	for species in vegetation.SPECIES:
		if not _check(vegetation.meshes.has(species.id) and vegetation.meshes[species.id] != null, "Species has a generated render mesh: " + species.id):
			return
	var oak_vertices: int = vegetation.meshes["oak"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	var birch_vertices: int = vegetation.meshes["birch"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	var pine_vertices: int = vegetation.meshes["pine"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	var spruce_vertices: int = vegetation.meshes["spruce"].surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()
	if not _check(oak_vertices != birch_vertices and pine_vertices != spruce_vertices, "Tree species use distinct procedural silhouettes"):
		return
	var summary: Dictionary = vegetation.summary()
	if not _check(summary.total == vegetation.plants.size() and summary.species.size() >= 8, "Vegetation population summary"):
		return
	var plant_info: Dictionary = vegetation.inspect(vegetation.plants[0].x, vegetation.plants[0].z, 1.0)
	if not _check(not plant_info.is_empty() and plant_info.has("environment"), "Individual plant inspection returns life and environmental data"):
		return
	var vegetation_snapshot: Dictionary = vegetation.serialize()
	if not _check(vegetation_snapshot.plants.size() == vegetation.plants.size() and vegetation_snapshot.moisture.size() == world.heights.size(), "Vegetation state serializes plants and soil arrays"):
		return
	var before_population: int = vegetation.plants.size()
	vegetation.simulate_step()
	if not _check(vegetation.plants.size() > 0 and vegetation.plants.size() <= vegetation.MAX_POPULATION, "Vegetation simulation tick maintains bounded living population"):
		return
	if not _check(vegetation.summary().stages.size() == 4, "Vegetation lifecycle stage statistics exist"):
		return
	var saved_vegetation: Dictionary = vegetation.serialize()
	var corrupted_vegetation: Dictionary = saved_vegetation.duplicate(true)
	corrupted_vegetation.moisture = "not-an-array"
	if not _check(not vegetation.load_data(corrupted_vegetation), "Invalid vegetation save is rejected without replacing live state"):
		return
	var legacy_vegetation: Dictionary = saved_vegetation.duplicate(true)
	legacy_vegetation.erase("version")
	for legacy_plant in legacy_vegetation.plants:
		legacy_plant["age"] = legacy_plant.age_days
		legacy_plant.erase("age_days")
		legacy_plant.erase("seed_cooldown")
	if not _check(vegetation.load_data(legacy_vegetation), "Previous vegetation save format migrates successfully"):
		return
	var first_plant: Dictionary = vegetation.plants[0]
	var first_visual: MeshInstance3D = vegetation.visuals[first_plant.id]
	var plant_cell: int = vegetation._cell(first_plant.x,first_plant.z)
	var original_plant_height: float = world.heights[plant_cell]
	world.heights[plant_cell] = original_plant_height + 0.8
	world._rebuild_terrain()
	if not _check(is_equal_approx(first_visual.position.y,world._height_at_world(first_plant.x,first_plant.z)), "Plant visuals follow edited terrain height"):
		return
	world.heights[plant_cell] = original_plant_height
	world._rebuild_terrain()
	print("BIOSPHERE tests: species catalog, plant inspection, soil data, growth tick OK")
	var initial_camera_size: float = world._camera.size
	world._camera_distance = 25.0
	world._update_camera()
	if not _check(world._camera.size < initial_camera_size, "Camera distance controls orthographic zoom"):
		return
	world._camera_distance = 39.0
	world._update_camera()

	var center: int = world._index(world.grid_resolution/2,world.grid_resolution/2)
	var initial_height: float = world.heights[center]
	world._brush_radius = 1.0
	world._brush_strength = 0.5
	world._tool = "Raise"
	world._apply_tool_at_world(Vector3.ZERO)
	if not _check(is_equal_approx(world.heights[center],initial_height+0.5), "Raise brush modifies terrain data"):
		return
	world.undo_edit()
	if not _check(is_equal_approx(world.heights[center],initial_height), "Undo restores terrain edit"):
		return
	world.redo_edit()
	if not _check(is_equal_approx(world.heights[center],initial_height+0.5), "Redo reapplies terrain edit"):
		return
	world._tool = "Lower"
	world._apply_tool_at_world(Vector3.ZERO)
	if not _check(world.heights[center] < initial_height+0.5, "Lower brush reduces terrain height"):
		return
	world.undo_edit()
	if not _check(is_equal_approx(world.heights[center],initial_height+0.5), "Undo restores lowered terrain"):
		return
	var neighbor_cell: int = world._index(world.grid_resolution/2+1,world.grid_resolution/2)
	var neighbor_before_smooth: float = world.heights[neighbor_cell]
	world._tool = "Smooth"
	world._apply_tool_at_world(Vector3.ZERO)
	if not _check(not is_equal_approx(world.heights[neighbor_cell],neighbor_before_smooth), "Smooth brush blends neighboring height samples"):
		return
	world.undo_edit()
	var neighbor_before_flatten: float = world.heights[neighbor_cell]
	var center_before_flatten: float = world.heights[center]
	world._tool = "Flatten"
	world._apply_tool_at_world(Vector3.ZERO)
	if not _check(absf(world.heights[neighbor_cell]-center_before_flatten) <= absf(neighbor_before_flatten-center_before_flatten), "Flatten brush moves neighboring terrain toward the target height"):
		return
	world.undo_edit()
	var original_biome: int = world.biomes[center]
	world._tool = "Biome"
	world._active_biome = 2
	world._apply_tool_at_world(Vector3.ZERO)
	if not _check(world.biomes[center] == 2, "Biome paint changes local biome data"):
		return
	world.undo_edit()
	if not _check(world.biomes[center] == original_biome, "Undo restores painted biome"):
		return
	var original_water: float = world.water[center]
	world._tool = "Water"
	world._apply_tool_at_world(Vector3.ZERO)
	if not _check(world.water[center] > 0.0, "Water brush changes local water data"):
		return
	if not _check(world._water_root.get_child_count() > 0, "Water surface mesh is created"):
		return
	world.undo_edit()
	if not _check(is_equal_approx(world.water[center], original_water), "Undo restores previous water depth"):
		return
	world._tool = "Erase Water"
	world._apply_tool_at_world(Vector3.ZERO)
	if not _check(world.water[center] <= original_water, "Erase Water brush removes local water"):
		return
	world.undo_edit()
	if not _check(is_equal_approx(world.water[center],original_water), "Undo restores erased water"):
		return
	print("BIOSPHERE tests: terrain tools, biome paint, water, undo/redo OK")

	print("BIOSPHERE tests: persistence")
	var save_clock := root.get_node("SimulationClock")
	save_clock.day = 14
	save_clock.hour = 17
	save_clock.set_speed(2.0)
	save_clock.set_paused(true)
	world.save_world()
	if not _check(FileAccess.file_exists(world.SAVE_PATH), "Save file exists after save"):
		return
	var saved_height: float = world.heights[center]
	var saved_plant_count: int = vegetation.plants.size()
	world.heights[center] += 4.0
	world.load_world()
	if not _check(is_equal_approx(world.heights[center],saved_height), "Load restores saved terrain data"):
		return
	if not _check(vegetation.plants.size() == saved_plant_count, "Load restores vegetation population"):
		return
	if not _check(save_clock.day == 14 and save_clock.hour == 17 and is_equal_approx(save_clock.speed_multiplier,2.0), "Load restores simulation clock state"):
		return
	if not _check(world._water_root.get_child_count() > 0, "Load restores water surface"):
		return
	var legacy_file := FileAccess.open(world.SAVE_PATH,FileAccess.READ)
	var legacy_world: Dictionary = JSON.parse_string(legacy_file.get_as_text())
	legacy_file.close()
	legacy_world.erase("format_version")
	legacy_world.erase("vegetation")
	legacy_world.erase("clock")
	var legacy_writer := FileAccess.open(world.SAVE_PATH,FileAccess.WRITE)
	legacy_writer.store_string(JSON.stringify(legacy_world))
	legacy_writer.close()
	world.heights[center] += 2.0
	world.load_world()
	if not _check(is_equal_approx(world.heights[center],saved_height), "Legacy phase-two world save remains loadable"):
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(world.SAVE_PATH))

	print("BIOSPHERE tests: simulation clock")
	var clock := root.get_node_or_null("SimulationClock")
	if not _check(clock != null, "Clock autoload exists"):
		return
	clock.day = 1
	clock.hour = 8
	clock._elapsed = 0.0
	clock.set_speed(1.0)
	clock.set_paused(false)
	clock._process(3.1)
	if not _check(clock.hour == 9, "Clock advances one hour"):
		return
	clock.set_paused(true)

	print("BIOSPHERE tests: PASS")
	world.free()
	world = null
	await process_frame
	await process_frame
	await process_frame
	await process_frame
	await process_frame
	quit(0)

func _count_valid_meshes(node: Node) -> int:
	var count := 0
	if node is MeshInstance3D:
		if not _check(node.mesh != null, "MeshInstance3D '%s' must have a mesh" % node.name):
			return -1
		count += 1
	for child in node.get_children():
		var child_count := _count_valid_meshes(child)
		if child_count < 0:
			return -1
		count += child_count
	return count
