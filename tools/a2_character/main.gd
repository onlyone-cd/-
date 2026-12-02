extends Node3D


func _ready() -> void:
	var actors: Array = JSON.parse_string(FileAccess.get_file_as_string("res://character_probe.json"))
	for index in range(actors.size()):
		var actor: Dictionary = actors[index]
		var anchor := Node3D.new()
		anchor.position = Vector3((index - 0.5) * 2.15, -float(actor.min_y), 0)
		add_child(anchor)
		for mesh: Dictionary in actor.parts:
			add_part(anchor, mesh, false)
		for mesh: Dictionary in actor.sword:
			add_part(anchor, mesh, true)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12, 12)
	ground.mesh = plane
	ground.position.y = -0.015
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color(0.16, 0.20, 0.24)
	ground.material_override = floor_material
	add_child(ground)
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.65, 0.72, 0.80)
	environment.ambient_light_energy = 0.7
	world.environment = environment
	add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-36, -28, 0)
	light.light_energy = 1.3
	add_child(light)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.6
	camera.position = Vector3(-1.6, 2.0, 5)
	add_child(camera)
	camera.look_at(Vector3(0, 1.06, 0), Vector3.UP)
	camera.current = true
	if "--a2-shot" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		var error := get_viewport().get_texture().get_image().save_png("res://a2_bind_pose.png")
		get_tree().quit(0 if error == OK else 1)


func add_part(anchor: Node3D, entry: Dictionary, weapon: bool) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point: Array in entry.corners:
		surface.add_vertex(Vector3(point[0], point[1], point[2]))
	surface.generate_normals()
	var model := MeshInstance3D.new()
	model.name = str(entry.name).validate_node_name()
	model.mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(0.80, 0.84, 0.89) if weapon else Color(0.60, 0.55, 0.47)
	model.material_override = material
	anchor.add_child(model)
