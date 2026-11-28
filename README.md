# BIOSPHERE

**BIOSPHERE** is a single-player ecosystem simulation sandbox for Windows and Android. Create a landscape, introduce life, and observe how a living world changes over time.

## Current status

**Phase 1 — technical foundation: complete (automated Godot CI verified)**  
**Phase 2 — World Builder: implemented and renderer-backed CI verified**  
**Phase 3 — Vegetation: implemented and renderer-backed CI verified**

Verified project foundations:
- Godot 4.3 project and main scene.
- Seeded terrain heightfield mesh with explicit triangle collision data and biome-aware procedural surface shading.
- Local painting for meadow, forest, wetland, rock and dry biomes.
- Raise, lower, smooth and flatten terrain tools.
- A generated starting lake plus water painting/removal with an animated procedural water material.
- Adjustable brush radius and strength.
- Undo/redo for terrain, biome and water edits.
- Local JSON world save/load with array-size validation.
- Orthographic camera pan/orbit and functional zoom.
- Mouse editing and touch tap-to-edit, drag-to-pan, pinch zoom and two-finger camera rotation.
- Central simulation clock with pause/speed controls.
- Renderer-backed automated regression tests for terrain collision, world generation, terrain editing, biomes, water, undo/redo, world and vegetation persistence, species meshes, life-cycle ticks and clock.

Phase 3 adds a data-driven plant catalog (12 species), individual plant state, seedling/young/mature/declining stages, growth, stress and health, environmental suitability, seed reproduction and local spread, biome/water influence, soil moisture/fertility feedback, seasonal growth slowdown, population cap, individual inspection and vegetation persistence in world saves. Procedural species meshes distinguish broadleaf trees, conifers, ferns, grasses, flowering plants and moss. The HUD reports live plant and species counts; switching to View mode and tapping terrain inspects a nearby plant. This is a functional simulation prototype, not a complete high-fidelity ecological model. Animal simulation, pollination, detailed nutrient cycling, advanced weather, production-grade hand-painted assets and real-device testing remain future work. The art direction targets an original, soft naturalistic isometric diorama; it is not a visual match to Terra Nil and does not reuse its protected assets.

## Visual refresh — Living Diorama\n\nThe current visual pass replaces flat procedural surfaces with layered, original shader-driven material detail: painterly biome mottling and fine ground grain, calmer shallow/deep water color variation, more nuanced stone surfaces, and richer multi-cluster tree canopies with branch structure. Foliage uses per-species vertex palettes with subtle natural variation. All visual assets remain generated from original project geometry and shaders; no Terra Nil textures or models are copied. This is an in-engine art pass, not a claim of hand-painted source texture atlases.\n\n## Requirements

- Godot 4.3 or newer
- Desktop target: Windows 10/11 x64 and Android (planned/test builds)

## Run

1. Install Godot 4.3 or newer.
2. Clone this repository.
3. Import the project by opening the repository folder in Godot.
4. Run the project with **F6/F5** or the Play button.
5. Select the root `BIOSPHERE` node to adjust `world_size`, `grid_resolution`, `initial_plant_count`, `rock_count` and `world_seed` in the Inspector.

## World editor controls

### Desktop
| Input | Action |
|---|---|
| WASD | Move camera |
| Middle mouse drag | Orbit camera |
| Mouse wheel | Zoom |
| Left click | Apply selected brush in Edit mode; inspect nearby plant in View mode |
| Space | Pause / resume simulation |
| 1 / 2 / 3 | Set simulation speed to 1× / 2× / 4× |

### Touch
| Gesture | Action |
|---|---|
| Tap | Apply selected brush in Edit mode; inspect nearby plant in View mode |
| One-finger drag | Pan camera |
| Pinch | Zoom |
| Two-finger move | Orbit camera |

Editor tools: Raise, Lower, Smooth, Flatten, Biome, Water, Erase Water. Undo/redo, Save and Load are available in the editor panel. Press Tab to switch between Edit and View; in View mode, tap/click near a plant to inspect its species, life stage, health and age.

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
│       ├── biosphere_world.gd
│       └── vegetation_system.gd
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
- Visual direction and honest asset gap assessment: docs/ART_DIRECTION.md.

## Roadmap

1. Technical foundation
2. World and terrain
3. Vegetation
4. Animals
5. Ecosystem simulation
6. Interface and tools
7. Atmosphere and content
8. Saves, optimization and release
