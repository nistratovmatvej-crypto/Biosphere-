# BIOSPHERE

**BIOSPHERE** is a single-player ecosystem simulation sandbox for Windows and Android. Create a landscape, introduce life, and observe how a living world changes over time.

## Current status

**Phase 1 — technical foundation: complete (headless CI verified)**  
**Phase 2 — World Builder: implemented and headless CI verified**  
**Phase 3 — Vegetation: implemented; CI validation in progress**

Verified project foundations:
- Godot 4.3 project and main scene.
- Seeded terrain heightfield mesh with collision.
- Local painting for meadow, forest, wetland, rock and dry biomes.
- Raise, lower, smooth and flatten terrain tools.
- Water painting/removal with generated water mesh.
- Adjustable brush radius and strength.
- Undo/redo for terrain, biome and water edits.
- Local JSON world save/load with array-size validation.
- Orthographic camera pan/orbit and functional zoom.
- Mouse editing and touch tap-to-edit, drag-to-pan, pinch zoom and two-finger camera rotation.
- Central simulation clock with pause/speed controls.
- Headless tests for world generation, terrain editing, biomes, water, undo/redo, persistence and clock.

Phase 3 adds a data-driven plant catalog (10 species), individual plant state, seedling/young/mature/declining stages, growth, stress and health, environmental suitability, seed reproduction and local spread, biome/water influence, soil moisture/fertility feedback, seasonal growth slowdown, population cap, inspection and vegetation persistence in world saves. Vegetation uses procedural mesh forms and materials rather than placeholder imported art. This is a functional prototype system—not a complete high-fidelity ecological model. Animal simulation, pollination, nutrient cycling, advanced weather, production art and real-device testing remain future work.
## Requirements

- Godot 4.3 or newer
- Desktop target: Windows 10/11 x64 and Android (planned/test builds)

## Run

1. Install Godot 4.3 or newer.
2. Clone this repository.
3. Import the project by opening the repository folder in Godot.
4. Run the project with **F6/F5** or the Play button.
5. Select the root `BIOSPHERE` node to adjust `world_size`, `grid_resolution`, `tree_count`, `rock_count` and `world_seed` in the Inspector.

## World editor controls

### Desktop
| Input | Action |
|---|---|
| WASD | Move camera |
| Middle mouse drag | Orbit camera |
| Mouse wheel | Zoom |
| Left click | Apply selected editor brush |
| Space | Pause / resume simulation |
| 1 / 2 / 3 | Set simulation speed to 1× / 2× / 4× |

### Touch
| Gesture | Action |
|---|---|
| Tap | Apply selected brush |
| One-finger drag | Pan camera |
| Pinch | Zoom |
| Two-finger move | Orbit camera |

Editor tools: Raise, Lower, Smooth, Flatten, Biome, Water, Erase Water. Undo/redo, Save and Load are available in the editor panel.
## Project structure

```
BIOSPHERE/
├── project.godot
├── scenes/
│   └── main/
│       └── main.tscn
├── scripts/
│   ├── core/
│   │   └── simulation_clock.gd
│   └── world/
│       └── biosphere_world.gd
├── assets/
│   ├── animals/
│   ├── environment/
│   ├── interface/
│   ├── plants/
│   └── terrain/
├── localization/
└── tests/
```

## Development principles

- Build a small, polished ecosystem before scaling content.
- Keep simulation logic separate from rendering and UI.
- Use original assets; references guide visual quality, not direct copying.
- Keep world data and species definitions data-driven.
- Verify each milestone in the Godot editor and with a runnable build.

## Roadmap

1. Technical foundation
2. World and terrain
3. Vegetation
4. Animals
5. Ecosystem simulation
6. Interface and tools
7. Atmosphere and content
8. Saves, optimization and release
