# BIOSPHERE — Architecture

## Runtime layers

### Core
- `SimulationClock`: fixed game-time progression and pause/speed controls.
- `EventBus` (planned): typed events between simulation domains.
- `SaveManager` (planned): versioned local world persistence.

### World
- `WorldGenerator`: seeded generation and world dimensions.
- `TerrainSystem`: height, soil and terrain editing.
- `WaterSystem`: water bodies and shoreline data.
- `BiomeSystem`: biome assignment and environmental parameters.

### Simulation
- `PlantSystem`: plant instances and life-cycle updates.
- `AnimalSystem`: animal instances and behavior state machines.
- `EcologySystem`: food web, populations, decomposition and soil feedback.
- `EnvironmentSystem`: weather, temperature and seasons.

### Presentation
- `WorldRenderer`: terrain, water, vegetation and atmosphere.
- `CameraRig`: isometric navigation and selection focus.
- `HUD`: time, world summary and contextual tools.
- `Inspector`: selected organism details.

## Data rules

1. Species definitions are shared immutable data; individual organisms store only instance state.
2. Simulation systems own authoritative ecological values.
3. UI reads state and sends commands; it never calculates ecosystem truth independently.
4. Simulation ticks are deterministic for a fixed seed and command sequence wherever practical.
5. Visual animation is decoupled from ecological tick frequency.
6. World saves contain simulation state, world seed, settings and format version.

## Current implementation

The current implemented foundation includes:
- Seeded terrain heightfield stored as editable height data, rendered as a mesh with collision.
- Local biome data and brush painting for five biome types.
- Raise/lower/smooth/flatten sculpt tools.
- Seeded starting lake and water paint/erase with an animated procedural water surface material.
- Brush radius/strength controls and undo/redo snapshots.
- Versioned local JSON persistence for terrain, biome, water and validated vegetation state.
- Orthographic camera pan/orbit/zoom with bounded camera travel; touch tap edits or inspects, single-finger drag pans, pinch zooms, and two-finger gestures rotate without accidental edits.
- Simulation clock with pause/speed.
- Renderer-backed automated smoke/regression tests covering world generation, collision, editing, water, undo/redo, vegetation, persistence, and clock.

Phase 3 now includes a dedicated `VegetationSystem` with 12 species, per-individual state, four life stages, growth and mortality, seed dispersal, habitat suitability, seasonal growth changes, soil moisture/fertility feedback, live population statistics, individual inspection and validated save serialization. Species have distinct procedural meshes (broadleaf, conifer, fern, grass, flower and moss forms). Terrain height edits update plant transforms through bilinear height sampling. The terrain uses a biome-tinted procedural shader; water uses a subtle animated shader. These are original procedural visuals, not Terra Nil assets or a claim of matching its hand-painted production art. Animal simulation, pollination, detailed nutrient cycles, advanced hydrology and real-device verification remain future work.
