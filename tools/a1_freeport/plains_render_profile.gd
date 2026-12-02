extends RefCounted


static func configure(environment: Environment, sun: DirectionalLight3D, camera: Camera3D) -> void:
	var haze := Color("6f858b")
	environment.background_color = haze
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = haze
	environment.fog_sky_affect = 0.0
	environment.fog_density = 0.94
	environment.fog_depth_begin = 35.0
	environment.fog_depth_end = 150.0
	environment.fog_depth_curve = 1.15
	environment.ambient_light_energy = 0.45
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 42.0
	sun.directional_shadow_fade_start = 0.72
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	camera.far = 220.0
