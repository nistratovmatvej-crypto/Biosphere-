# BIOSPHERE — Development Roadmap

## Phase 1 — Technical foundation
- [x] Initialize Godot 4 project structure
- [x] Add main scene and procedural world prototype
- [x] Add isometric-style orthographic camera controls
- [x] Add central simulation clock
- [x] Import and run main scene headlessly in Godot 4.3
- [x] Fix parser/runtime errors found by smoke test
- [ ] Verify Windows desktop launch

**Exit criteria:** project imports cleanly, starts headlessly, generated world systems and simulation clock pass smoke tests. Windows GUI launch remains to be verified on a desktop.

## Phase 2 — World and terrain
- [x] Configurable world dimensions and generation seed
- [x] Terrain heightfield and biome data
- [x] Localized biome painting (meadow, forest, wetland, rock, dry)
- [x] Water painting/removal and generated water surface mesh
- [x] Terrain sculpting (raise, lower, smooth, flatten)
- [x] Brush radius and strength controls
- [x] Undo/redo for terrain, biome, and water editing
- [x] Local JSON save/load with data-size validation
- [x] Desktop camera pan/orbit/zoom and mouse terrain editing
- [x] Mobile touch tap editing, drag pan, pinch zoom, two-finger camera rotation
- [x] Phase 2 headless regression checks in GitHub Actions

**Exit criteria:** editor tools change persistent world data, terrain mesh and collision are rebuilt, biomes are local, water surface is generated, save/load and undo/redo work, desktop and touch controls are present. CI headless test passed. Mobile hardware and desktop GUI remain untested.

## Phase 3 — Vegetation
- [ ] Species data resources
- [ ] Plant life-cycle states
- [ ] Growth requirements and resource use
- [ ] Seed dispersal and competition
- [ ] Seasonal appearance

## Phase 4 — Animals
- [ ] Species and individual data
- [ ] Navigation and movement
- [ ] Needs and behavior state machine
- [ ] Feeding, fleeing and resting
- [ ] Reproduction and mortality

## Phase 5 — Ecosystem
- [ ] Food web
- [ ] Population dynamics
- [ ] Decomposition and soil feedback
- [ ] Ecosystem events
- [ ] Simulation statistics

## Phase 6 — Interface and tools
- [ ] Main menu and world browser
- [ ] Editor tools
- [ ] Organism inspector
- [ ] Statistics, graphs and journal
- [ ] Customizable HUD layouts

## Phase 7 — Atmosphere and content
- [ ] Weather and seasons
- [ ] Lighting and atmospheric effects
- [ ] Vegetation and water animation
- [ ] Nature ambience and optional music
- [ ] Photo mode and scenarios

## Phase 8 — Saves and release
- [ ] Versioned local world saves
- [ ] Russian and English localization
- [ ] Graphics and accessibility settings
- [ ] Performance profiling
- [ ] Windows export and release checks
