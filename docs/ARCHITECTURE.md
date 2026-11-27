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

The initial prototype currently contains:
- A procedural terrain mesh with a seeded visual layout.
- A lake basin and stylized placeholder vegetation/rocks.
- An orthographic camera rig with pan, orbit and zoom.
- A global simulation clock.

The prototype geometry is temporary. The production art pipeline will use original, rights-cleared assets and richer material/lighting work.
