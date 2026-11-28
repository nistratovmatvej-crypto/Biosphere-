# BIOSPHERE

**BIOSPHERE** is a single-player ecosystem simulation sandbox for Windows. Create a landscape, introduce life, and observe how a living world changes over time.

## Current status

**Phase 1 — technical foundation: complete (headless CI verified)**  
**Phase 2 — world builder: implementation committed; CI verification pending**

The repository currently contains the first Godot project foundation:
- Godot 4 project configuration.
- Procedurally generated sculpted terrain.
- A small lake, stylized trees and rocks.
- Seeded terrain noise and broad terrain color regions.
- Biome palette panel (meadow, forest, wetland, rock, dry) and editor mode shell.
- Mobile renderer configuration to keep Android/tablet builds feasible.
- Orthographic isometric-style camera with pan, rotate and zoom.
- Central simulation clock with pause and speed controls.
- Minimal in-world HUD.

This is a functional foundation prototype, not a finished game. The current placeholder geometry will be replaced by original, production-quality assets as the art pipeline is established.

## Requirements

- Godot 4.3 or newer
- Desktop target: Windows 10/11 x64 and Android (planned/test builds)

## Run

1. Install Godot 4.3 or newer.
2. Clone this repository.
3. Import the project by opening the repository folder in Godot.
4. Run the project with **F6/F5** or the Play button.
5. Select the root `BIOSPHERE` node to adjust `world_size`, `grid_resolution`, `tree_count`, `rock_count` and `world_seed` in the Inspector.

## Prototype controls

| Input | Action |
|---|---|
| WASD | Move camera |
| Middle mouse drag | Rotate camera |
| Mouse wheel | Zoom |
| Space | Pause / resume simulation |
| 1 / 2 / 3 | Set simulation speed to 1× / 2× / 4× |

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
