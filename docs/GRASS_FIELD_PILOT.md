# Astra grass pilot

Grass Field is enabled for stock Astra Lotus Coast revision 1 on Forward+. The existing renderer serves other tracks, modified Astra content, Compatibility, and installs without a valid bake. Launch Leo Racer with `-- --legacy-grass` to use the existing renderer on Astra. The Environment Detail setting controls grass distance and density for both backends.

## Rebuild the atlas

From the Leo Racer project, run `python tools/run_ultra_checks.py grass_bake`. The check uses isolated profiles and the staged baseline content. It rasterizes terrain and paving triangles and applies the route setback, scenery exclusions, and water exclusions before saving `assets/tracks/grass_astra.res`. Re-bake and re-verify coverage when Astra's geometry or exclusions change.

## Compare the backends

```text
python tools/benchmark_grass.py build/Release-2.8.1-Ultra build/grass-native-candidate
```

The destination must be new. The tool verifies the base core checksum and engine version, then injects the pilot changes and probe into an isolated copy of the native build. The original export and its content remain available. Each mode runs in its own process with isolated user data. Raw results are in `build/qa281/export-grass_pilot-forward/grass-pilot-*.json`.

The scripted drive runs at 66 m/s across two full laps at 1024 × 576, at High environment detail, in solo and split-screen. It reports median, p95, and p99 frame times, GPU render time across the active viewports, total peak video memory, and upper-bound candidate grass instances. The laps follow race loading and shader warmup. The first lap visits tiles for the first time and the second revisits them. The probe scripts the camera and kart poses with race physics disabled.

For frame-by-frame inspection, run `python tools/run_ultra_checks.py grass_pilot --qa-grass=field --qa-grass-visuals`. Repeat with `--qa-grass=current` for matching frames. The probe saves launch, hairpin, and verge sequences under `build/qa281/source-grass_pilot-forward/visuals/`.

Before enabling the pilot by default, require lower p99 than current grass and p99 at or below 16.67 ms in both player modes. Use real-time and frame-by-frame footage to verify comparable visual coverage, roads and verge exclusions, transitions, hairpins, camera cuts, and restarts.

## Reference measurements

Godot 4.7.2 Forward+, NVIDIA RTX A1000 6 GB Laptop GPU, 1024 × 576. Values are the higher p99 of the two laps in each player mode.

| Player mode | Grass off | Existing grass | Grass Field |
|---|---:|---:|---:|
| Solo | 9.63 ms | 10.52 ms | 9.33 ms |
| Split-screen | 12.26 ms | 13.37 ms | 11.77 ms |

Grass Field passed both timing gates. Its median GPU time was within 0.14 ms of the grass-off run in all four measured laps. The raw reports include per-lap frame-time percentiles, candidate instance counts, and peak video memory. All measured modes emitted the same seven-texture RID warning at engine shutdown.

The first visual comparison found tufts through the promenade. The final bake excludes paving triangles with extra clearance at texel boundaries. Final solo and split-screen captures were checked at the launch, hairpin, and verge, including the first frame after camera cuts. The paved surfaces stayed clear and ground cover remained visible beyond the pavement.

The standalone demo completed the Terrain3D 1.1.0 route and revisit with 169 persistent tile slots per view. The probe verified seam heights, holes, painted exclusion, an absent region, and trample sweep, recovery, and teleport behavior. The stock Terrain3D particle example completed the same camera route.

Native smoke checks started both solo and split-screen without a backend override. Forward+ selected Grass Field and Compatibility selected the legacy renderer. The Compatibility run reported four GL texture leaks at engine shutdown.
