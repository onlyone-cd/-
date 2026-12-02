shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D grass_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 wind_direction = vec2(0.7071, -0.7071);
uniform float wind_strength = 0.05;
uniform float wind_period = 1.0;
uniform float jiggle = 1.5;
uniform vec2 fade_distance = vec2(70.0, 90.0);
uniform sampler2D meadow_color : source_color, filter_linear_mipmap, repeat_disable;
uniform float meadow_size = 0.0;
uniform bool instanced_atlas = false;
varying vec2 meadow_position;
varying vec4 grass_variant;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	meadow_position = world.xz;
	grass_variant = INSTANCE_CUSTOM;
	float angle = TIME * wind_period * 6.283185 + dot(world.xz, vec2(0.43, 0.31));
	float bend = UV2.y * UV2.y * wind_strength;
	VERTEX.xz += (wind_direction * (0.55 + sin(angle) * jiggle) +
		vec2(-wind_direction.y, wind_direction.x) * cos(angle) * 0.38) * bend;
	if (meadow_size > 0.0) {
		float wave = sin(dot(world.xz, wind_direction) * 0.24 - TIME * 2.15);
		vec3 sway = vec3(wind_direction.x, 0.0, wind_direction.y) * (0.5 + wave) * UV2.y * UV2.y * 0.095;
		VERTEX += instanced_atlas ? inverse(mat3(MODEL_MATRIX)) * sway : sway;
	}
}

void fragment() {
	vec2 atlas_uv = instanced_atlas ? UV / vec2(8.0, 2.0) + grass_variant.xy : UV;
	vec4 texel = texture(grass_atlas, atlas_uv);
	ALBEDO = texel.rgb * mix(vec3(0.74, 0.77, 0.69), vec3(1.0), UV2.y);
	if (meadow_size > 0.0) {
		vec3 soil = texture(meadow_color, meadow_position / meadow_size).rgb;
		vec3 blades = mix(texel.rgb, soil * vec3(0.88, 1.16, 0.77), 0.53);
		ALBEDO = mix(soil * 0.76, blades, smoothstep(0.06, 0.74, UV2.y));
		// 草卡受光向上收拢，避免交叉面出现一明一暗的两条硬线。
		NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0));
		BACKLIGHT = vec3(0.10, 0.14, 0.06) * UV2.y;
	}
	vec2 range = fade_distance;
	if (instanced_atlas) {
		range -= mix(14.0, 0.0, grass_variant.z) * mix(1.0, 0.42, grass_variant.w);
	}
	ALPHA = texel.a * (1.0 - smoothstep(range.x, range.y, length(VERTEX)));
	ALPHA_SCISSOR_THRESHOLD = 0.34;
	ROUGHNESS = 0.96;
}
