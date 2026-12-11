"""Stage the 2.8.3 Beta 3 visual overlay on the locked Windows 2.8.2 payload."""

import argparse
import json
import os
from pathlib import Path
import shutil
import struct
from zipfile import ZIP_DEFLATED, ZipFile

import package_ultra as delivery
from stage_ultra_content import ROOT, sha

VERSION = "2.8.3-beta.3"
PROFILE = "Leo Racer 2.8.3 Beta 3"
BASELINE = ROOT / "build/Release-2.8.2-Ultra"
STAGE = ROOT / "build/Playtest-2.8.3-beta.3-Windows"
REFERENCE = ROOT / "build/Release-2.8.2-Wennappuwa-Reference"
DIST = ROOT / "dist/release-2.8.3-beta.3"
WENN = Path("GameAssets/tracks/wennappuwa")
OMIT = {"LeoRacer.pck", "README.txt", "RELEASE_NOTES.md", "TEST_REPORT.md", "release-build.json", "required-payload.json"}


def settings_binary(blob, replacements):
    if blob[:4] != b"ECFG":
        raise ValueError("Unknown Godot project settings header")
    settings = {}
    offset = 8
    for _ in range(struct.unpack_from("<I", blob, 4)[0]):
        size = struct.unpack_from("<I", blob, offset)[0]
        key = blob[offset + 4:offset + 4 + size]
        offset += 4 + size
        size = struct.unpack_from("<I", blob, offset)[0]
        settings[key] = blob[offset + 4:offset + 4 + size]
        offset += 4 + size
    if offset != len(blob):
        raise ValueError("Project settings size mismatch")
    settings.update(replacements)
    return b"ECFG" + struct.pack("<I", len(settings)) + b"".join(
        struct.pack("<I", len(key)) + key + struct.pack("<I", len(value)) + value
        for key, value in settings.items()
    )


def encoded_text(value):
    data = value.encode("utf-8")
    return struct.pack("<II", 4, len(data)) + data + b"\0" * (-len(data) % 4)


def put(entries, path):
    entries.pop(path + ".remap", None)
    entries[path] = (ROOT / path).read_bytes()


def stage(baked, reference):
    output = REFERENCE if reference else STAGE
    build = json.loads((BASELINE / "release-build.json").read_text(encoding="utf-8"))
    if build["version"] != "2.8.2" or sha(BASELINE / "LeoRacer.pck") != build["core_sha256"]:
        raise ValueError("The Windows 2.8.2 source payload does not match its build manifest")
    lock = json.loads((ROOT / "content/releases/2.8.2-tracks.lock.json").read_text(encoding="utf-8"))
    tracks = BASELINE / "GameAssets/tracks"
    for path, digest in lock["files"].items():
        if not (tracks / path).is_file() or sha(tracks / path) != digest:
            raise ValueError(f"2.8.2 track lock mismatch at {path}")
    for source in delivery.files(BASELINE):
        relative = source.relative_to(BASELINE)
        if relative.as_posix() in OMIT or relative == WENN / "manifest.json":
            continue
        target = output / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        if not target.exists():
            try:
                os.link(source, target)
            except OSError:
                shutil.copy2(source, target)

    manifest = json.loads((BASELINE / WENN / "manifest.json").read_text(encoding="utf-8"))
    engine, entries = delivery.city_packs.read_pack(BASELINE / "LeoRacer.pck")
    if engine != (4, 7, 2):
        raise ValueError(f"Unexpected engine version {engine}")
    delivery.inject_checks(entries)
    if not reference:
        for path in (
            "tests/baseline271_drive.gd", "scripts/kart.gd", "scripts/local/camera_views.gd", "scripts/graphics_settings.gd", "shaders/environment_water.gdshader",
            "scripts/main.gd", "scripts/content/city_streamer.gd", "scripts/racing/track_environment.gd", "scripts/racing/wennappuwa_evening.gd",
            "shaders/wennappuwa_road.gdshader", "shaders/wennappuwa_ground.gdshader", "shaders/wennappuwa_evening_sky.gdshader",
            "addons/grass_field/grass_field.gd", "addons/grass_field/grass.gdshader",
            "addons/grass_field/grass_mapped.gdshader", "addons/grass_field/grass_placement.gdshaderinc",
        ):
            put(entries, path)
        entries["project.binary"] = settings_binary(entries["project.binary"], {
            b"application/config/version": encoded_text(VERSION),
            b"application/config/use_custom_user_dir": struct.pack("<II", 1, 1),
            b"application/config/custom_user_dir_name": encoded_text(PROFILE),
        })
        overlay = output / WENN / "evening-visuals.pck"
        shutil.copy2(baked / overlay.name, overlay)
        lighting = json.loads((baked / "evening-sky.json").read_text(encoding="utf-8"))
        prefix = "res://mods/tracks/wennappuwa/evening/"
        manifest["lighting"].update(
            sky_visual_path=prefix + "sky_visual.res", sky_lighting_path=prefix + "sky_radiance.res",
            sky_rotation_turns=lighting["rotation_turns"], sun_angles=lighting["sun_angles"],
            sun_color="ffe4bd", sun_energy=.88, ambient_energy=.46,
        )
        original = [pack["sha256"] for pack in manifest["packs"]]
        manifest["packs"].append({"file": overlay.name, "sha256": sha(overlay)})
        hashes = original + [sha(overlay)]
        key = "assets/config/grass-atlases.json"
        atlas = json.loads(entries[key])
        original_atlas = next(row for row in atlas["wennappuwa"]["variants"] if row["packs"] == original)
        atlas["wennappuwa"]["variants"].append({**original_atlas, "packs": hashes})
        entries[key] = json.dumps(atlas, indent=2).encode("utf-8")
        key = "assets/config/official-track-content.json"
        official = json.loads(entries[key])
        official["wennappuwa:1"] = hashes
        entries[key] = json.dumps(official, indent=2).encode("utf-8")
        (output / WENN / "evening-credits.txt").write_text(
            "Evening Road 01 (Pure Sky) by Jarod Guest and Sergej Majboroda, Poly Haven (CC0).\n"
            "https://polyhaven.com/a/evening_road_01_puresky\n"
            "Grass Bermuda 01, Poly Haven (CC0). https://polyhaven.com/a/grass_bermuda_01\n"
            "Terrain materials from the supplied Leo Racer Sri Lanka asset pack. See the existing track credits.\n",
            encoding="utf-8",
        )
    delivery.dump(output / WENN / "manifest.json", manifest)
    pending_core = output / "LeoRacer.pck.building"
    delivery.city_packs.write_pack(pending_core, engine, entries)
    pending_core.replace(output / "LeoRacer.pck")
    if not reference:
        (output / "README.txt").write_text(
            "Leo Racer 2.8.3 Beta 3\n\nExtract the entire ZIP to a new folder.\n"
            "Start LeoRacer.exe, or run Play Compatibility.cmd for OpenGL.\n"
            "Select Wennappuwa Street Circuit and use the Ultra preset to see the full visual upgrade.\n"
            "3D Grass controls blades. HD Grass Displacement controls ground relief.\n"
            "This build uses a separate Leo Racer 2.8.3 Beta 3 profile in AppData.\n"
            "The 2.8.2 installation and its profile remain available for rollback.\n",
            encoding="utf-8",
        )
        delivery.dump(output / "release-build.json", {"version": VERSION, "core_sha256": sha(output / "LeoRacer.pck"),
            "baseline_core_sha256": sha(BASELINE / "LeoRacer.pck"), "route_sha256": sha(output / WENN / "route.json"),
            "overlay_sha256": hashes[-1], "custom_user_dir": PROFILE})
    print(f"STAGED {output}", flush=True)


def package():
    DIST.mkdir(parents=True, exist_ok=True)
    output = DIST / "LeoRacer-2.8.3-Beta-3-Windows-x64.zip"
    pending_zip = output.with_suffix(".zip.building")
    with ZipFile(pending_zip, "w", compression=ZIP_DEFLATED, compresslevel=2) as archive:
        for file in delivery.files(STAGE):
            archive.write(file, "LeoRacer/" + file.relative_to(STAGE).as_posix())
    pending_zip.replace(output)
    (DIST / "SHA256SUMS.txt").write_text(f"{sha(output)}  {output.name}\n", encoding="utf-8")
    print(output, flush=True)


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("action", choices=["stage", "reference", "zip"])
    cli.add_argument("--baked", type=Path, default=ROOT / "build/wenn283-input/baked")
    args = cli.parse_args()
    if args.action == "zip":
        package()
    else:
        stage(args.baked, args.action == "reference")
