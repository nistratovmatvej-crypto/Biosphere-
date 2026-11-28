# BIOSPHERE verification

## Automated CI

The GitHub Actions workflow installs Godot 4.3 and performs:
1. Editor import and GDScript parsing.
2. Main-scene startup with Xvfb and Godot's Compatibility renderer.
3. Smoke/regression tests for generated terrain, collision faces, biome data and the seeded lake.
4. Vegetation catalog, per-species mesh, individual inspection, life-stage statistics and simulation-step checks.
5. Invalid vegetation-save rejection.
6. Terrain camera zoom, raise/undo/redo, biome painting/undo and water painting/undo.
7. World save/load including terrain, water and vegetation population.
8. Simulation clock advancement and pause.

## Manual desktop checks

- Run the project in the Godot GUI.
- Pan with WASD, orbit with middle mouse drag, zoom with the wheel.
- Press Tab to switch Edit/View.
- In Edit mode, use the editor panel to sculpt terrain, paint biomes and water, undo/redo and save/load.
- In View mode, click near a plant to inspect species, stage, health and age.
- Confirm plants remain attached to sculpted terrain.

## Manual Android checks

- Export an Android debug build after installing matching Godot export templates and Android SDK/JDK.
- Verify touch editing, single-finger pan, two-finger orbit/zoom, UI scale and frame pacing on physical hardware.
- Confirm save/load survives application restart.

Renderer-backed CI is not a substitute for desktop GUI or physical-device verification. The repository currently has no production texture pack or imported hand-painted art assets; the terrain and vegetation presentation is generated procedurally.
