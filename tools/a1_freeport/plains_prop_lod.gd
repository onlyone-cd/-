extends RefCounted

const MID_EXIT := 72.0
const MID_ENTER := 62.0


static func prepare(meshes: Dictionary) -> Dictionary:
	var models := {}
	var leaf_materials := {}
	for kind: String in meshes:
		var mesh: ArrayMesh = meshes[kind]
		var imported := ImporterMesh.new()
		for surface in mesh.get_surface_count():
			var tool := SurfaceTool.new()
			tool.create_from_arrays(mesh.surface_get_arrays(surface))
			tool.index()
			imported.add_surface(Mesh.PRIMITIVE_TRIANGLES, tool.commit_to_arrays())
		imported.generate_lods(60.0, 25.0, [])
		var surfaces := []
		for surface in mesh.get_surface_count():
			var material := mesh.surface_get_material(surface)
			if material is ShaderMaterial:
				var texture: Texture2D = material.get_shader_parameter("leaf_texture")
				if not leaf_materials.has(texture.resource_path):
					var cutout := StandardMaterial3D.new()
					cutout.albedo_texture = texture
					cutout.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					cutout.alpha_scissor_threshold = 84.0 / 255.0
					cutout.cull_mode = BaseMaterial3D.CULL_DISABLED
					leaf_materials[texture.resource_path] = cutout
				# 原叶卡保持六个顶点的顺序，聚合时按原中心生成固定朝向代理。
				surfaces.append({"arrays": mesh.surface_get_arrays(surface), "leaf": true,
					"material": leaf_materials[texture.resource_path]})
				continue
			var lod_count := imported.get_surface_lod_count(surface)
			var arrays := imported.get_surface_arrays(surface)
			surfaces.append({"arrays": arrays, "leaf": false, "material": material,
				"mid": imported.get_surface_lod_indices(surface, 0) if lod_count > 0 else arrays[Mesh.ARRAY_INDEX],
				"far": imported.get_surface_lod_indices(surface, lod_count - 1) if lod_count > 0 else arrays[Mesh.ARRAY_INDEX]})
		models[kind] = surfaces
	return models


static func create_group(name: String, placements: Array[Dictionary], models: Dictionary, distant: bool) -> MeshInstance3D:
	var batches := {}
	var triangles := 0
	for item: Dictionary in placements:
		var placement := transform_for(item)
		for surface: Dictionary in models[item.kind]:
			var material: StandardMaterial3D = surface.material
			var texture := material.albedo_texture.resource_path if material.albedo_texture != null else ""
			var key := [texture, material.transparency, material.albedo_color]
			if not batches.has(key):
				var tool := SurfaceTool.new()
				tool.begin(Mesh.PRIMITIVE_TRIANGLES)
				tool.set_material(material)
				batches[key] = tool
			if surface.leaf:
				triangles += append_leaves(batches[key], surface.arrays, placement, distant)
			else:
				var indices: PackedInt32Array = surface.far if distant else surface.mid
				triangles += append_mesh(batches[key], surface.arrays, indices, placement)
	var mesh := ArrayMesh.new()
	for tool: SurfaceTool in batches.values():
		tool.index()
		tool.commit(mesh)
	var group := MeshInstance3D.new()
	group.name = name
	group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.set_meta("placements", placements.size())
	group.set_meta("triangles", triangles)
	if mesh.get_surface_count() > 0:
		group.mesh = mesh
	return group


static func transform_for(item: Dictionary) -> Transform3D:
	return Transform3D(Basis(point(item.basis[0]), point(item.basis[1]), point(item.basis[2])), point(item.position))


static func point(xyz: Array) -> Vector3:
	return Vector3(xyz[0], xyz[1], xyz[2])


static func append_mesh(tool: SurfaceTool, arrays: Array, indices: PackedInt32Array, placement: Transform3D) -> int:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var normal_basis := placement.basis.inverse().transposed()
	for index: int in indices:
		tool.set_uv(uvs[index])
		tool.set_normal((normal_basis * normals[index]).normalized())
		tool.add_vertex(placement * vertices[index])
	return indices.size() / 3


static func append_leaves(tool: SurfaceTool, arrays: Array, placement: Transform3D, distant: bool) -> int:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var offsets: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var stride := 6 if distant else 2
	var tilt := 2.30 if distant else 1.38
	var triangle_count := 0
	for start in range(0, vertices.size(), 6 * stride):
		var yaw := float(start / 6) * 2.399963
		var right := Vector3(cos(yaw), 0.0, sin(yaw))
		var normal := right.cross(Vector3.UP).normalized()
		for index in range(start, start + 6):
			var offset := offsets[index]
			var center := vertices[index] - Vector3(offset.x, offset.y, 0.0)
			var tip := center + (right * offset.x + Vector3.UP * offset.y) * tilt
			tool.set_uv(uvs[index])
			tool.set_normal((placement.basis * normal).normalized())
			tool.add_vertex(placement * tip)
		triangle_count += 2
	return triangle_count
