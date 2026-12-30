class_name BakedModel
extends Resource
## A sculpted animal, ready to skin. Written by tools/bake.sh.

@export var bones: Array[StringName] = []
@export var vertices: PackedVector3Array
@export var normals: PackedVector3Array
@export var colors: PackedColorArray
## Skin: x = distance along the limb or spine (m), y = 1 on the back .. -1 on
## the belly. Hair: x = which edge of the stroke, y = root 0 .. tip 1.
@export var uvs: PackedVector2Array
## Skin: x = pattern kind (0 trunk, 1 limb, 2 head, 3 tail, 9 enamel), y =
## outward sideways facing. Hair: x = half width (m), y = random per stroke.
@export var uv2s: PackedVector2Array
## Hair only: which way the stroke runs.
@export var tangents: PackedFloat32Array
## Skin: place in the modelling pose, and how boxed in it is (0..1).
## Hair: the skin's uv and uv2 at the root.
@export var custom0: PackedFloat32Array
## Skin: which way the hair lies, and its length (cm).
## Hair: how boxed in the root is, and its place in the modelling pose.
@export var custom1: PackedFloat32Array
@export var bone_ids: PackedInt32Array
@export var weights: PackedFloat32Array
@export var indices: PackedInt32Array

const FLAGS := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)


## `share` draws only the first part of the triangles.
func to_mesh(share := 1.0) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = vertices
	a[Mesh.ARRAY_NORMAL] = normals
	a[Mesh.ARRAY_COLOR] = colors
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_TEX_UV2] = uv2s
	a[Mesh.ARRAY_CUSTOM0] = custom0
	a[Mesh.ARRAY_CUSTOM1] = custom1
	if not tangents.is_empty():
		a[Mesh.ARRAY_TANGENT] = tangents
	a[Mesh.ARRAY_BONES] = bone_ids
	a[Mesh.ARRAY_WEIGHTS] = weights
	a[Mesh.ARRAY_INDEX] = indices if share >= 1.0 else indices.slice(0, int(indices.size() / 15.0 * share) * 15)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, FLAGS)
	return mesh
