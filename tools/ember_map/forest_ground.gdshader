shader_type spatial;

uniform sampler2D forest_floor : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_path : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D floor_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D path_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shoulder_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shoulder_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool raiderz_preview = false;
uniform sampler2D road_mask : filter_linear, repeat_disable;
uniform vec4 road_mask_bounds;
uniform vec2 camp_center = vec2(-133.0, 213.0);
varying vec3 world_position;

float grain(vec2 point) {
	vec3 spread = fract(vec3(point.xyx) * vec3(0.1031, 0.1030, 0.0973));
	spread += dot(spread, spread.yzx + 33.33);
	return fract((spread.x + spread.y) * spread.z);
}

float ground_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 blend = fract(point);
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(mix(grain(cell), grain(cell + vec2(1, 0)), blend.x),
		mix(grain(cell + vec2(0, 1)), grain(cell + vec2(1, 1)), blend.x), blend.y);
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float patch(vec2 point, vec2 center, vec2 radii, float noise) {
	return 1.0 - smoothstep(0.53, 1.0, length((point - center) / radii) + (noise - 0.5) * 0.21);
}

void fragment() {
	vec2 point = world_position.xz;
	vec2 angled = mat2(vec2(0.866, 0.5), vec2(-0.5, 0.866)) * point;
	float broad = ground_noise((raiderz_preview ? angled : point) * 0.19);
	float mottling = ground_noise(point * 1.45 + vec2(broad * 1.6));
	vec2 mask_uv = (point - road_mask_bounds.xy) / max(road_mask_bounds.zw, vec2(1.0));
	float road = COLOR.a;
	if (road_mask_bounds.z > 0.0 && all(greaterThanEqual(mask_uv, vec2(0.0))) && all(lessThanEqual(mask_uv, vec2(1.0)))) {
		road = texture(road_mask, mask_uv).r;
	}
	float edge = smoothstep(0.08, 0.92, road + (mottling - 0.5) * 0.25);
	float scale = raiderz_preview ? 5.0 : 3.15;
	vec2 uv = point / scale;
	vec2 path_uv = raiderz_preview ? uv : vec2(-uv.y, uv.x) * 1.15;
	vec4 loam = texture(forest_floor, uv);
	if (raiderz_preview) {
		// 相同原贴图用不同方向和比例混合，打散整齐的重复周期。
		float blend = smoothstep(0.28, 0.72, ground_noise(angled * 0.074));
		loam = mix(texture(forest_floor, angled / scale),
			texture(forest_floor, vec2(angled.y, -angled.x) / 7.3 + vec2(0.37, 0.61)), blend);
	}
	vec4 path = texture(forest_path, path_uv);
	float forest = (1.0 - smoothstep(-58.0, 18.0, point.x)) * smoothstep(110.0, 162.0, point.y);
	vec3 leaf_bed = loam.rgb * mix(vec3(0.90, 0.88, 0.78), vec3(0.69, 0.80, 0.67), forest);
	if (raiderz_preview) {
		leaf_bed = mix(loam.rgb, vec3(dot(loam.rgb, vec3(0.26, 0.60, 0.14))), 0.19);
	}
	vec3 surface = mix(leaf_bed, path.rgb * vec3(1.16, 1.12, 1.06), edge);
	vec2 leaf_slope = texture(floor_normal, uv).rg * 2.0 - 1.0;
	vec2 path_slope = texture(path_normal, path_uv).rg * 2.0 - 1.0;
	vec2 slopes = mix(leaf_slope, raiderz_preview ? path_slope : vec2(path_slope.y, -path_slope.x), edge);
	float rough = mix(0.92, 0.77, edge);
	float specular = 0.5;
	float contact = 0.0;
	vec2 camp_point = point - camp_center;
	float trial = 1.0 - smoothstep(18.0, 25.0, length(camp_point * vec2(0.92, 0.83)));
	if (trial > 0.0) {
		// 各蒙版沿道路和营地布局独立绘制，按层叠放。
		float shoulder = (1.0 - abs(road * 2.0 - 1.0)) * (0.57 + 0.37 * mottling);
		float yard = patch(camp_point, vec2(-10.0, 6.0), vec2(7.0, 8.0), mottling);
		yard = max(yard, patch(camp_point, vec2(9.0, 1.0), vec2(5.5, 6.9), mottling));
		float work = max(shoulder, yard * 0.91) * trial;
		vec2 work_uv = point / (raiderz_preview ? 5.0 : 2.15);
		vec4 work_texel = texture(shoulder_color, work_uv);
		if (raiderz_preview) {
			work *= work_texel.a; // 原层 7 的 blend 类型使用贴图 alpha。
		}
		surface = mix(surface, work_texel.rgb * vec3(0.86, 0.83, 0.77), work);
		slopes = mix(slopes, texture(shoulder_normal, work_uv).rg * 2.0 - 1.0, work);
		float foot = patch(camp_point, vec2(-12.0, -2.5), vec2(5.15, 4.7), mottling);
		foot = max(foot, patch(camp_point, vec2(11.0, -7.0), vec2(3.9, 4.35), mottling));
		float gravel = max(foot * 0.82, smoothstep(0.57, 0.81, broad) * shoulder * 0.43) * trial;
		vec2 rock_uv = point / (raiderz_preview ? 5.0 : 1.8);
		surface = mix(surface, texture(rock_color, rock_uv).rgb * 0.69, gravel);
		slopes = mix(slopes, texture(rock_normal, rock_uv).rg * 2.0 - 1.0, gravel);
		float wet = edge * trial * smoothstep(0.48, 0.81, broad) * (0.50 + 0.50 * mottling);
		surface *= 1.0 - wet * 0.22;
		rough = mix(mix(rough, 0.88, gravel), 0.64, wet);
		specular = mix(specular, 0.30, trial);
		contact = max(foot * 0.49, yard * 0.12) * trial;
	}
	ALBEDO = surface * (0.85 + 0.31 * broad) * (1.0 - contact * 0.23);
	AO = 1.0 - contact * 0.46;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(slopes.x, 0.0, -slopes.y, 0.0)).xyz * 0.28);
	ROUGHNESS = rough;
	SPECULAR = specular;
}
