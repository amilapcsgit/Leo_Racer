# Wennappuwa evening beta

The Windows 2.8.3 Beta 1 portable package uses the Godot 4.7.2 executable and modular content from the locked 2.8.2 build. The overlay changes Wennappuwa’s rendering and keeps its existing route, scenery cells, and collision packs byte-for-byte. The old panorama stays in the baseline pack for compatibility with its resident scene and is hidden by the evening configuration.

## Asset inputs

| Input | SHA-256 |
| --- | --- |
| Evening Road 01 Pure Sky 4K HDR | `13619d89635fc0bcce3ad41cc5b62350e328551a5370da34f570a36dd9e6e4a0` |
| Evening Road 01 Pure Sky 2K HDR | `c120097c261e61264363f9c85daa07fd362ca35e007a2fc121ff293fa2316552` |
| Grass Bermuda 01 4K Blender ZIP | `a875a18e1d1fa6bc848b24ed2b9afcbef8998a3bea4687414ad900ca3b121392` |
| Leo Racer Sri Lanka Asset Pack ZIP | `9c5768b5791977c968b3d62f1c0098604ce379822172bb87671d1c723ea` |

The HDR sources and Bermuda model are CC0. The Bermuda near batch uses two source blades with their original UVs, plus the diffuse, alpha, OpenGL normal, and roughness maps. Grass and sand on the underlying terrain use the Sri Lanka pack. [Evening Road 01](https://polyhaven.com/a/evening_road_01_puresky) · [Grass Bermuda 01](https://polyhaven.com/a/grass_bermuda_01)

## Rebuild

1. Restore the locked portable 2.8.2 stage to `build/Release-2.8.2-Ultra` and extract the two supplied asset archives to staging folders.
2. Run Blender in background mode with the supplied `.blend` open and use `--python tools/export_bermuda_mesh.py -- <bermuda-folder>/clump.json`. Keep the extracted `textures` folder beside `clump.json`.
3. With the locked Godot version, run `tools/bake_wennappuwa_evening.gd` headless in a scratch project. Pass absolute paths to the 4K HDR, 2K HDR, Bermuda folder, Sri Lanka textures folder, and bake output folder after `--`, in that order.
4. Run `python tools/package_wennappuwa_beta.py stage --baked <bake-output>` and then `python tools/package_wennappuwa_beta.py zip`. The staging script checks the stable core and track digests and registers the new overlay digest with the original GrassField atlas.

Use `tools/run_ultra_checks.py wenn283_scenery` for the five-second moving sample and `road_corridor280 --road-track=wennappuwa --road-replay --wenn-beta` for the known collision sector. The presentation probe expects `--track=wennappuwa`, an explicit `--wenn-beta-case` label and `--wenn-beta` for the candidate. Use `--compatibility` or `--qa-humans=2` to exercise the alternate renderer or split-screen.
