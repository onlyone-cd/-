shader_type spatial;

uniform sampler2DArray ground_tiles : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray ground_normals : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D lower_weights : filter_linear, repeat_disable;
uniform sampler2D upper_weights : filter_linear, repeat_disable;
uniform sampler2D world_basemap : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D shared_road_mask : filter_linear, repeat_disable;
uniform vec4 shared_road_bounds;
uniform float world_size = 500.0;
uniform bool rift_art = false;
uniform bool city_paving = false;
uniform sampler2D paving_mask : filter_linear_mipmap, repeat_disable;
uniform sampler2D paving_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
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

void fragment() {
	vec2 point = world_position.xz;
	vec2 map_uv = point / world_size;
	float art = rift_art ? 1.0 - smoothstep(0.56, 1.0, length((point - vec2(247.0, 205.0)) / vec2(74.0, 59.0))) : 0.0;
	float workshop = rift_art ? 1.0 - smoothstep(0.42, 1.0, length((point - vec2(144.0, 378.0)) / vec2(33.0, 28.0))) : 0.0;
	float return_road = rift_art ? 1.0 - smoothstep(0.35, 1.0, length((point - vec2(242.0, 348.0)) / vec2(95.0, 58.0))) : 0.0;
	art = max(art, max(workshop, return_road * 0.75));
	float art_lod = max(3.5, log2(max(length(fwidth(point)) * (512.0 / 4.1), 1.0)));
	vec3 color = texture(world_basemap, map_uv).rgb;
	float rough = 0.91;
	float far_blend = smoothstep(135.0, 205.0, length(VERTEX));
	if (far_blend < 1.0) {
		vec4 weights_0 = texture(lower_weights, map_uv);
		vec4 weights_1 = texture(upper_weights, map_uv);
		vec2 angled = mat2(vec2(0.866, 0.5), vec2(-0.5, 0.866)) * point;
		vec2 grass_uv = angled / 4.1;
		vec2 detail_uv = point / 4.7 + vec2(0.13, 0.39);
		vec2 alternate_uv = vec2(angled.y, -angled.x) / 6.6 + vec2(0.37, 0.61);
		vec3 mixed_color = vec3(0.0);
		vec2 slopes = vec2(0.0);
		float total = 0.0;
		for (int layer = 0; layer < 8; layer++) {
			float weight = layer < 4 ? weights_0[layer] : weights_1[layer - 4];
			if (weight > 0.001) {
				vec2 uv = layer < 3 ? grass_uv : detail_uv;
				if (layer == 1 || layer == 4) {
					uv = alternate_uv;
				}
				vec4 tile = texture(ground_tiles, vec3(uv, float(layer)));
				if (layer == 0) {
					tile.rgb = mix(tile.rgb, texture(ground_tiles, vec3(alternate_uv, 0.0)).rgb, 0.38);
				}
				if (art > 0.0) {
					// 原材质先保留其颜色与岩面结构，再压低贴图里的细颗粒。
					vec3 quiet = textureLod(ground_tiles, vec3(uv, float(layer)), art_lod).rgb;
					tile.rgb = mix(tile.rgb, quiet, art * 0.78);
				}
				if (layer == 3 && workshop > 0.0) {
					// 工坊庭院在细节混合之后替换耕地条纹，保持成片的踏实裸土。
					vec3 yard = textureLod(ground_tiles, vec3(uv, 6.0), art_lod).rgb * 0.88;
					tile.rgb = mix(tile.rgb, yard, workshop);
				}
				if (layer == 7) {
					weight *= tile.a;
				}
				if (layer >= 4) {
					vec2 slope = texture(ground_normals, vec3(uv, float(layer - 4))).rg * 2.0 - 1.0;
					if (layer == 4) {
						slope = mat2(vec2(0.5, 0.866), vec2(-0.866, 0.5)) * slope;
					}
					slopes += weight * slope;
				}
				mixed_color += weight * tile.rgb;
				total += weight;
			}
		}
		color = mix(mixed_color / max(total, 0.001), color, far_blend);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(slopes.x, 0.0, -slopes.y, 0.0)).xyz
			* (1.0 - far_blend) * mix(0.55, 0.28, art) / max(total, 0.001));
		rough = mix(rough - weights_1.z * 0.10 - weights_1.y * 0.07, rough, far_blend);
	}
	float luminance = dot(color, vec3(0.26, 0.60, 0.14));
	color = mix(vec3(luminance), color, 0.74);
	float border = min(min(point.x, point.y), min(world_size - point.x, world_size - point.y));
	if (border < 28.0) {
		// 接入旧扩展区前逐渐过渡到同一草地与土路采样。
		vec2 angled = mat2(vec2(0.866, 0.5), vec2(-0.5, 0.866)) * point;
		float broad = ground_noise(angled * 0.19);
		float mottling = ground_noise(point * 1.45 + vec2(broad * 1.6));
		float grain_blend = smoothstep(0.28, 0.72, ground_noise(angled * 0.074));
		vec3 grass = mix(texture(ground_tiles, vec3(angled / 5.0, 0.0)).rgb,
			texture(ground_tiles, vec3(vec2(angled.y, -angled.x) / 7.3 + vec2(0.37, 0.61), 0.0)).rgb, grain_blend);
		grass = mix(grass, vec3(dot(grass, vec3(0.26, 0.60, 0.14))), 0.19);
		vec2 mask_uv = (point - shared_road_bounds.xy) / shared_road_bounds.zw;
		float road = texture(shared_road_mask, mask_uv).r;
		float edge = smoothstep(0.08, 0.92, road + (mottling - 0.5) * 0.25);
		vec3 dirt = texture(ground_tiles, vec3(point / 5.0, 6.0)).rgb;
		vec3 adjacent = mix(grass, dirt * vec3(1.16, 1.12, 1.06), edge) * (0.85 + 0.31 * broad);
		color = mix(adjacent, color, smoothstep(0.0, 28.0, border));
	}
	if (city_paving) {
		vec3 masks = texture(paving_mask, map_uv).rgb;
		float coverage = masks.r;
		vec3 packed_earth = texture(ground_tiles, vec3(point / 5.2, 6.0)).rgb * vec3(0.83, 0.79, 0.72);
		vec3 gravel = texture(ground_tiles, vec3(point / 4.6, 4.0)).rgb * vec3(0.96, 0.91, 0.84);
		color = mix(color, packed_earth, masks.g * (1.0 - coverage));
		color = mix(color, gravel, masks.b * (1.0 - coverage) * 0.8);
		if (coverage > 0.001) {
			// 同一蒙版铺近远景，低频色差减弱石料重复。
			vec2 stone_uv = point / 3.8;
			float tint = mix(0.82, 1.06, ground_noise(point / 18.0));
			vec3 stone = texture(paving_albedo, stone_uv).rgb * tint;
			color = mix(color, stone, coverage);
			if (far_blend < 1.0) {
				vec2 slope = texture(paving_normal, stone_uv).rg * 2.0 - 1.0;
				NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(slope.x, 0.0, -slope.y, 0.0)).xyz
					* coverage * (1.0 - far_blend) * 0.38);
			}
		}
	}
	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = 0.26;
}
