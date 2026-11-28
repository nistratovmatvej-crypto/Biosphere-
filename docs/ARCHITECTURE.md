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
- Water paint/erase with a generated mesh surface.
- Brush radius/strength controls and undo/redo snapshots.
- Local JSON persistence for terrain, biome and water arrays.
- Orthographic camera pan/orbit/zoom; touch tap edits, drag pans, pinch zooms, and two-finger movement rotates.
- Simulation clock with pause/speed.
- Headless smoke/regression test covering world generation, editing, water, undo/redo, persistence, and clock.

Phase 3 now includes a dedicated data-driven `VegetationSystem`: shared species definitions, plant individual state, environment suitability, growth and stress, aging/mortality, seed reproduction/spread, biome/water response, soil moisture/fertility feedback, seasonal slowdown, population summaries, inspection and save serialization. Render meshes are procedural and generated per species type. Plant state remains owned by the simulation node; terrain/biome/water arrays are read as environment input. Animal simulation, detailed soil/nutrient cycles, pollination, advanced hydrology, production art, and platform-device verification remain future work.
