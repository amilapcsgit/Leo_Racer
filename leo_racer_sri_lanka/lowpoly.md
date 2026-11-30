# Leo Racer | Shared Sri Lanka scenery and surface assets

This pack supplies one reusable Godot asset library for all Sri Lankan Leo Racer tracks. It includes tropical vegetation, grass, rocks, two generic buildings, road markings, tileable surfaces and water presets. Use the library to dress each track according to its real geography and built environment.

## Install and identify resources

1. Extract the ZIP outside the game installation. Open the target Godot 4.7.2 project or the Leo Racer Portable Scenery Editor Track Kit.
2. Copy the folder `leo_racer_sri_lanka/` into the directory that contains `project.godot`. Keep the folder name and its internal hierarchy. Resource paths use `res://leo_racer_sri_lanka/`.
3. Open the project and let Godot import the textures. Place a scene from `scenes/` for a single prop, or load a specific mesh from `meshes/` for bulk placement. Select surface and water presets from `materials/`.
4. Read `asset_catalog.json` before editing scenery. It gives exact IDs, resource paths, triangles per LOD, bounds and pivot offsets in meters, visibility ranges, material bindings, and original Parrot Bay source files. `models[key].lods[int(default_lod)].mesh` is the starting mesh for a repeated prop. The scene path is `models[key].scene`.
5. `source_maps/` is hidden from Godot by `.gdignore`. It contains geometry-only GLBs for the default LOD of each model and original grass displacement and translucency maps. For editing in Blender, open the GLB and use its named material slots with the texture files listed in the catalog. The ready-to-use textured Godot models are in `scenes/` and `meshes/`.

## Asset index

| Model ID | LOD triangle counts | Default batch LOD | Recommended use |
|---|---:|---:|---|
| `building_open_kiosk` | 492 / 174 | LOD0 (492) | Roadside or beach kiosk. |
| `building_roofed_outpost` | 392 | LOD0 (392) | Simple utility building or guard post. |
| `grass_tuft_01` | 1,267 / 700 / 404 / 2 | LOD2 (404) | Tall verge grass. Use sparingly near the road. |
| `grass_tuft_02` | 560 / 280 / 140 / 2 | LOD2 (140) | Cheapest default clump for widespread placement. |
| `grass_tuft_03` | 768 / 378 / 188 / 2 | LOD2 (188) | Mid-height clump to break repetition. |
| `palm_coconut_leaning` | 2,957 / 696 / 352 | LOD1 (696) | Distinctive coastal silhouette for selected bends. |
| `palm_coconut_small` | 1,275 / 392 / 242 | LOD1 (392) | Default coconut palm for roadside clusters. |
| `palm_coconut_tall` | 2,094 / 478 / 232 | LOD1 (478) | Tall palm for open shorelines, yards and skylines. |
| `plant_broadleaf_low` | 272 / 144 | LOD1 (144) | Low broadleaf clump for moist ground and near verges. |
| `plant_broadleaf_tall` | 30 / 18 | LOD0 (30) | Broadleaf cards with very low geometry cost. |
| `rock_granite_flat` | 1,102 / 440 / 164 / 38 | LOD2 (164) | Flat boulder for cuttings, hill roads and shorelines. |
| `rock_granite_small` | 272 / 108 / 40 | LOD1 (108) | Scattered granite for shoulders and banks. |
| `shrub_tropical` | 445 / 146 / 74 | LOD1 (146) | Roadside shrub and jungle edge filler. |
| `tree_broadleaf_canopy` | 3,923 / 3,117 / 1,619 / 811 | LOD3 (811) | Large shade canopy. Use selected placements. |
| `tree_broadleaf_small` | 1,017 / 265 | LOD1 (265) | Default small shade tree for inland roads. |

LOD0 is the most detailed. The named cities and regions below are art-direction examples. Use available OSM geography, existing scene context and local references to place scenery. The bounds in the catalog are authoring measurements, including geometry buried beneath the original pivot. Position vegetation at the existing terrain height, preserve its ground pivot, and check it from road level before applying any offset. A canopy or a low plant can be taller than its name suggests, so read its bounds before choosing a placement scale.

## Materials and maps

| Material IDs | Use | Implementation |
|---|---|---|
| `road_asphalt`, `road_asphalt_parallax` | Everyday asphalt and close-up road detail | Complete 1K base color, normal, AO, roughness and dedicated grayscale height. Standard asphalt is the normal-mapped baseline. The parallax preset uses shallow UV offset depth. |
| `road_asphalt_clean` | Cleaner asphalt or a separate authored road strip | Tall road textures, including a 1,024 × 4,096 normal, with matching color, AO and roughness maps. Dedicated height is available for `road_asphalt` only. Match UVs to this directional strip before use. |
| `road_marking_white_dashed`, `road_marking_yellow_double` | Marking strips where appropriate for the specific route | Alpha-scissor materials. Opacity is baked into albedo alpha. Preserve the track's existing line geometry and road-marking standards. |
| `coastal_sand`, `soil_red`, `soil_sandy`, `forest_floor` | Beaches, dusty shoulders, dirt lanes and shaded ground | Tileable PBR sets with dedicated height textures. Blend by terrain mask or road-edge distance. Height assets can support material blend masks. |
| `terrain_grass`, `terrain_mud`, `terrain_pebbles`, `terrain_pebbles_parallax` | Grass underlay, muddy margins, drainage areas and gravel | 1K height maps. `textures/terrain_grass_fine_height.png` provides a separate fine-height input. Add clump geometry where the chase camera can see it. |
| `concrete_weathered`, `concrete_weathered_parallax`, `rock_granite` | Culverts, drainage, aprons, roadside stone and outcrops | PBR sets with 1K height data. The rock material also binds to packaged rock meshes. |
| `wall_concrete`, `wall_industrial_concrete`, `wall_brick`, `roof_corrugated_blue`, `wood_weathered`, `metal_weathered` | Generic buildings, storefronts, utility yards and roadside structures | Source-derived color and normal pairs. Some include roughness textures. Use shared paint presets for local variation and preserve authored façade UVs. |
| `paint_warm_white`, `paint_terracotta`, `paint_turquoise`, `paint_ochre`, `paint_charcoal` | Small painted façade, trim and kiosk accents | Lightweight color presets. Use local material overrides when a specific building requires its own finish. |
| `palm_bark`, `palm_fronds`, `canopy_*`, `understory_*`, `bush_leaves`, `grass_clump`, `grass_billboard` | Shared foliage families | Geometry already has material slots bound. Leaf and grass transparency uses alpha scissor. Far grass uses Y-axis billboarding. |
| `water_coastal`, `water_inland` | Sea, estuary, reservoir, canal or lake surfaces | Opaque, lit shader using two scrolling ripple samples, a foam mask and an optional color ramp. Sample patches are 64 × 64 m with world-space ripple UVs. |

### Texture handling

- Albedo uses color space. Normal, roughness, AO, height and foam carry data. Keep the shipped import settings unless a measured problem calls for changing them. Color and normals use VRAM compression, data maps use lossless import, and runtime textures use mipmaps except the 256 × 1 depth palette.
- For road depth, start with `road_asphalt` everywhere. Use `road_asphalt_parallax` on close-view test sections only. Keep tangent-bearing UV-mapped meshes for parallax. Check crown, banking transitions, skid marks and chase-camera grazing angles. Height affects shading only. Preserve the original driveable mesh and physics surface.
- `textures/road_asphalt_detail_normal.png` is an optional higher-frequency normal input for a track shader. Start with the primary normal map. If you add a detail normal, use the current shader’s normal-combining method, tile the detail layer separately, and verify green-channel orientation on a lit test patch.
- Dedicated terrain/road height PNGs are 8-bit grayscale microdetail maps. `source_maps/grass_clump_displacement.exr` and `source_maps/grass_billboard_displacement.exr` are original 2,048 × 2,048 source EXRs. Keep them for offline baking or authoring. Leaf alpha shapes the silhouette, so use the supplied cutout masks for in-race foliage. These maps are local surface detail. Keep DEM and trail elevation data for the actual course geometry.
- Water meshes need upward-facing normals and tangents. Use a plane or custom outline at the course’s real water level. The shader uses a constant depth by default. For custom shore geometry, duplicate the preset material, enable `use_vertex_depth`, paint vertex red from 0 at the shore to 1 in deep water, then tune `foam_amount`. The depth palette is an optional color ramp. Water has no gameplay collision. Retain the existing water hazards and race boundaries.

## Applying the pack with the Leo Racer Track Kit

In the inspected Track Kit, `shared/scenery.json` is the shared authoring registry and `shared_srilanka_scenery.gd` resolves materials and composes shared scenery. Add an adapter that resolves the asset catalog at authoring time. Keep the kit’s existing registry schema and provide an explicit asset-ID-to-material or asset-ID-to-mesh mapping. The existing `pbr()` code expects shader and texture-prefix entries. Add a separate resolver for packaged `.tres` resources or adapt its callers deliberately.

For dense objects, load the selected `ArrayMesh` resource once per asset/LOD and group its placement transforms by existing track cell, mesh, material and shadow policy. Preserve transforms and active materials through the existing `static_scenery_batcher.gd` and exporter. The Track Kit uses 200 m streaming cells and both split-screen cameras for demand. For small sets or landmarks, instance the matching `.tscn`, which already has distance ranges baked into its nodes. When using a scene, use its LODs as delivered. When using the mesh directly, make only one LOD visible per placement at a time. One static default mesh per bucket is sufficient before distance LOD batching has been measured.

Keep authored edits under the course’s existing `SceneryCorrections` node where applicable so regenerating scenery preserves them. Leave scene structure, route, track collision, spawn grid, recovery sectors, checkpoints and drivability intact. Preserve individual landmark models and actual mapped building footprints. Use generic buildings to fill plausible secondary frontages and use the supplied wall and roofing materials on local building meshes.

Use the inspected Track Kit workflow to validate and export an API3 track. Keep the artist library in the authoring project. The exporter bakes namespaced, deduplicated track resources into each standalone track package. To reduce duplication *between* built-in tracks, register these paths in Leo Racer's shared runtime resource mount only if that mount and its load order are already supported by the target build. Standalone track exports should retain all their dependencies for clean installs.

### Regional placement rules

| Setting | Asset choices | Placement cues |
|---|---|---|
| Coastal roads and towns | Small and leaning coconut palms, low broadleaf plants, sand shoulders, coastal water, painted kiosks | Cluster palms irregularly near beach access and yards. Keep the coastline outline and bulk vegetation away from blind corners. |
| Kandy and humid inland roads | Broadleaf canopy, small shade trees, forest floor, grass tufts, granite and inland water | Put larger canopy behind the verge. Use slope-aware clusters and preserve sightlines to existing landmarks and the waterline. |
| Urban or suburban corridors | Concrete, brick, weathered wood, corrugated roofs and tall palms in yards | Preserve building setbacks and footprints. Use planted pockets and gaps between façades. Road markings, curb and drainage geometry stay on the original alignment. |
| Dry-zone and rural sections | Sparse grass, shrubs, sandy or red soil, granite and weathered concrete | Use more exposed ground than foliage, with taller shade around homes, tanks and junctions. Match local reference vegetation. |

## Task instructions for the LLM making track changes

1. Inspect the current track scene, surface shaders, material roles, streamer and export pipeline. Identify exact paths and the existing ground height sampler. Open the catalog and choose a small set of named materials and meshes for this track.
2. Start with one 200–400 m representative test segment. Capture the current chase-camera view, draw calls, visible geometry and frame times on the intended settings. Record the asset IDs, source nodes or material roles you plan to change, and any local scale assumptions.
3. Replace a material by semantic role, for example road asphalt versus shoulder, retaining the original road topology, UV seams and transforms. Update an existing shared material binding or use one shared override per surface role. Add a separate asphalt parallax test to assess shimmer and stability before broader reuse.
4. Place vegetation with a deterministic seed tied to the track and with spacing defined in meters. Exclude the road corridor, visibility triangles, barrier edges, signage, start grid, checkpoints and existing landmark reservation areas. Sample the terrain for every new position. Check both sides of the track for intersections.
5. For repeated grass, start with `grass_tuft_02` and `grass_tuft_03` LOD2. Use distant billboards sparingly and inspect alpha breakup from both cameras. For coconut groves use `palm_coconut_small` LOD1 or LOD2. For dense backdrop use `tree_broadleaf_small` LOD1. Reserve high LODs for individual close views. Give decorative grass and distant props no dynamic shadows and keep their collision disabled.
6. Batch props by cell and mesh while preserving material identity. Keep both-camera streaming coverage. Check for alpha overdraw across layered foliage, billboard popping, shadows and culling jumps at cell boundaries. Reduce coverage or instance distance before lowering texture fidelity for close roadside assets.
7. Validate single player and local split-screen along the same route and settings used for the baseline. Compare median and 95th-percentile frame times, visible draw calls and triangles, texture memory and build size. Report the test system, renderer, resolution and settings. Inspect at race speed, stop on a verge and examine shoulder transitions and road markings.
8. Re-export with the Track Kit, reopen the exported track in a clean Leo Racer install and verify all assets resolve. Record which shared resources the export contains. Keep rollback at track scope by restoring the prior scenery/material bindings or replacing the new exported track with its previous version.

## Verification and provenance

A clean Godot 4.7.2 project loaded and checked the 15 model scenes, 44 LOD meshes, 40 standard materials, two water materials with sample scenes, and 132 runtime textures. The verification checked mesh counts, material links, texture dimensions and mipmaps. A sample scene rendered on an RTX 4070 SUPER under OpenGL Compatibility and Vulkan Forward+. Full-track export and split-screen frame time remain to be measured in Leo Racer.

Source is Parrot Bay by `nobeam`, local package version 0.3 (repository tag `MR7ALW4PN`). Public reuse rights were confirmed by the user. Preserve the original-source mapping in `asset_catalog.json` and carry the asset credits into downstream builds. Renamed materials, normalized imports, single-LOD runtime mesh resources and water shader presets are adaptations for Leo Racer.

## Identifiers used

- Source directory `D:\Progects\Leoracer_dev\levels\parrotbay`
- Godot resource root `res://leo_racer_sri_lanka/`
- Pack `Leo_Racer_Sri_Lanka_Asset_Pack.zip`
- Guide `lowpoly.md`
- Registry `res://leo_racer_sri_lanka/asset_catalog.json`
- Track Kit registry `res://shared/scenery.json`
- Track Kit adapter `res://shared_srilanka_scenery.gd`
