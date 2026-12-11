"""Run in Blender with the supplied Bermuda .blend open and pass an output JSON path."""

import json
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector


def export_clump(output):
    # Use two of the source blade meshes. The scatter authoring object alone
    # evaluates to over 225,000 triangles and carries the same atlas UVs.
    blades = [("medium_a", 0.0, 0.0), ("small_b", 2.4, 0.023)]

    positions = []
    normals = []
    uvs = []
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for name, heading, offset in blades:
        obj = bpy.data.objects["grass_bermuda_01_" + name]
        evaluated = obj.evaluated_get(depsgraph)
        mesh = evaluated.to_mesh()
        try:
            mesh.calc_loop_triangles()
            blade_pose = obj.matrix_world.to_3x3().to_4x4()
            blade_floor = min((blade_pose @ vertex.co).z for vertex in mesh.vertices)
            pose = Matrix.Translation(Vector((offset, 0, -blade_floor))) @ Matrix.Rotation(heading, 4, 'Z') @ blade_pose
            normal_pose = pose.to_3x3().inverted().transposed()
            uv_layer = mesh.uv_layers.active.data
            for triangle in mesh.loop_triangles:
                # Godot uses clockwise front faces and a Y-up coordinate system.
                for loop_index in reversed(triangle.loops):
                    loop = mesh.loops[loop_index]
                    x, y, z = pose @ mesh.vertices[loop.vertex_index].co
                    nx, ny, nz = (normal_pose @ mesh.corner_normals[loop_index].vector).normalized()
                    u, v = uv_layer[loop_index].uv
                    positions.append([x, z, -y])
                    normals.append([nx, nz, -ny])
                    uvs.append([u, 1 - v])
        finally:
            evaluated.to_mesh_clear()

    floor = min(vertex[1] for vertex in positions)
    height = max(vertex[1] for vertex in positions) - floor
    if height <= 0:
        raise ValueError("Bermuda mesh has no height")
    center_x = (min(v[0] for v in positions) + max(v[0] for v in positions)) * 0.5
    center_z = (min(v[2] for v in positions) + max(v[2] for v in positions)) * 0.5
    for vertex in positions:
        vertex[0] = (vertex[0] - center_x) / height
        vertex[1] = (vertex[1] - floor) / height
        vertex[2] = (vertex[2] - center_z) / height
    output.write_text(json.dumps({"positions": positions, "normals": normals, "uvs": uvs}), encoding="utf-8")
    print(f"BERMUDA {len(positions) // 3} triangles")
    # Godot's EXR loader does not support every compression used by the source.
    for field in ("nor_gl", "rough"):
        source = output.parent / "textures" / f"grass_bermuda_01_{field}_4k.exr"
        image = bpy.data.images.load(str(source.resolve()), check_existing=False)
        image.colorspace_settings.name = "Non-Color"
        image.scale(1024, 1024)
        image.file_format = "PNG"
        image.filepath_raw = str(source.with_suffix(".png").resolve())
        image.save()
        bpy.data.images.remove(image)


export_clump(Path(sys.argv[sys.argv.index("--") + 1]))
