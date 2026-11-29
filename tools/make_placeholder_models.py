"""Export the two LiveWire placeholder item models as GLB and FBX with Blender.

Run: blender --background --factory-startup --python tools/make_placeholder_models.py
Outputs: media/models_X/LiveWire/*.{glb,fbx} and source/items/placeholder_models.blend.
Textures remain in media/textures/LiveWire/*.png.

Dimensions are in metres, with Blender Z up. The FBX nodes carry a scale of 100;
LiveWire_models.txt uses scale = 0.01 to retain the original item dimensions.
FBX also passes ModelScript.checkMesh, whose Build 42.22 check ignores GLB files.
"""

from pathlib import Path

import bpy


ROOT = Path(__file__).resolve().parent.parent
MEDIA = ROOT / "Contents/mods/batman_LiveWire/42.21/media"
MODELS = MEDIA / "models_X/LiveWire"
TEXTURES = MEDIA / "textures/LiveWire"
SOURCE = ROOT / "source/items/placeholder_models.blend"

# Width, height, depth in the original Y-up item coordinates.
PLACEHOLDERS = {
    "VoltageTester": (0.07, 0.03, 0.14),
    "SolarCell": (0.10, 0.005, 0.10),
}


def materials():
    result = {}
    for name in PLACEHOLDERS:
        image = bpy.data.images.load(str(TEXTURES / (name + ".png")), check_existing=True)
        image.pack()
        # Both the image and its packed-file slot retain a path in the source.
        image.filepath_raw = "//../../Contents/mods/batman_LiveWire/42.21/media/textures/LiveWire/" + image.name
        for packed in image.packed_files:
            packed.filepath = image.filepath_raw
        material = bpy.data.materials.new(name)
        if bpy.app.version < (5, 0, 0):
            material.use_nodes = True
        shader = material.node_tree.nodes.get("Principled BSDF")
        texture = material.node_tree.nodes.new("ShaderNodeTexImage")
        texture.image = image
        material.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
        shader.inputs["Roughness"].default_value = 0.8
        result[name] = material
    return result


def build(subject, mats):
    objects = []
    for name, (width, height, depth) in PLACEHOLDERS.items():
        x, z = width / 2, depth / 2
        # Same faces and UV corners as the original GLB recipe, with outward winding.
        quads = [
            [(-x, height, -z), (x, height, -z), (x, height, z), (-x, height, z)],
            [(-x, 0, z), (x, 0, z), (x, 0, -z), (-x, 0, -z)],
            [(-x, 0, z), (-x, height, z), (x, height, z), (x, 0, z)],
            [(x, 0, -z), (x, height, -z), (-x, height, -z), (-x, 0, -z)],
            [(x, 0, z), (x, height, z), (x, height, -z), (x, 0, -z)],
            [(-x, 0, -z), (-x, height, -z), (-x, height, z), (-x, 0, z)],
        ]
        # Y-up -> Blender Z-up, keeping a right-handed coordinate system.
        vertices = [(px, -pz, py) for quad in quads for px, py, pz in quad]
        triangles = []
        for start in range(0, len(vertices), 4):
            triangles.extend(((start, start + 2, start + 1),
                              (start, start + 3, start + 2)))
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(vertices, [], triangles)
        mesh.update()
        uv_layer = mesh.uv_layers.new(name="UVMap")
        corners = ((0, 0), (0, 1), (1, 1), (1, 0))
        for polygon in mesh.polygons:
            for loop_index in polygon.loop_indices:
                uv_layer.data[loop_index].uv = corners[mesh.loops[loop_index].vertex_index % 4]
        obj = bpy.data.objects.new(name, mesh)
        subject.objects.link(obj)
        obj.data.materials.append(mats[name])
        objects.append(obj)
    return objects


def main():
    scene = bpy.data.scenes.new("LiveWire placeholder items")
    bpy.context.window.scene = scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    subject = bpy.data.collections.new("LiveWire items")
    scene.collection.children.link(subject)
    objects = build(subject, materials())
    MODELS.mkdir(parents=True, exist_ok=True)
    for obj in objects:
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        # PZ takes the texture from LiveWire_models.txt. Export geometry only so
        # FBX image metadata cannot embed machine-specific absolute paths.
        material = obj.data.materials[0]
        obj.data.materials.clear()
        try:
            bpy.ops.export_scene.fbx(
                filepath=str(MODELS / (obj.name + ".fbx")),
                use_selection=True, object_types={"MESH"},
                global_scale=1.0, apply_unit_scale=True, apply_scale_options="FBX_SCALE_NONE",
                axis_forward="-Z", axis_up="Y", bake_space_transform=False,
                mesh_smooth_type="FACE", add_leaf_bones=False, bake_anim=False,
                path_mode="STRIP", use_metadata=False,
            )
            bpy.ops.export_scene.gltf(
                filepath=str(MODELS / (obj.name + ".glb")),
                export_format="GLB", use_selection=True, use_active_scene=True,
                export_materials="NONE",
                export_yup=True, export_cameras=False, export_lights=False,
            )
        finally:
            obj.data.materials.append(material)
    for obj in objects:
        obj.select_set(True)
    # Keep only the source scene and its dependencies, with portable UI paths.
    for other in list(bpy.data.scenes):
        if other != scene:
            bpy.data.scenes.remove(other)
    bpy.data.orphans_purge(do_recursive=True)
    for screen in bpy.data.screens:
        for area in screen.areas:
            for space in area.spaces:
                if space.type == "FILE_BROWSER" and space.params is not None:
                    space.params.directory = b"//"
    bpy.context.preferences.filepaths.file_preview_type = "NONE"
    bpy.context.preferences.filepaths.save_version = 0
    SOURCE.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE), copy=True, compress=False, relative_remap=False)
    print("Exported %d placeholder models in GLB and FBX (FBX script scale: 0.01)." % len(objects))


if __name__ == "__main__":
    main()
