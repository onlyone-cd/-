shader_type spatial;
render_mode cull_disabled;

uniform sampler2D leaf_texture : source_color, filter_linear_mipmap;

void vertex() {
	// UV2 为相对于原叶簇中心的卡片偏移，模型缩放仍由摆放矩阵处理。
	vec3 center = VERTEX - vec3(UV2, 0.0);
	mat3 to_local = inverse(mat3(MODEL_MATRIX));
	vec3 right = normalize(to_local * MAIN_CAM_INV_VIEW_MATRIX[0].xyz);
	vec3 up = normalize(to_local * MAIN_CAM_INV_VIEW_MATRIX[1].xyz);
	VERTEX = center + right * UV2.x + up * UV2.y;
	NORMAL = normalize(cross(right, up));
}

void fragment() {
	vec4 color = texture(leaf_texture, UV);
	ALBEDO = color.rgb;
	ALPHA = color.a;
	ALPHA_SCISSOR_THRESHOLD = 84.0 / 255.0;
	ROUGHNESS = 1.0;
}
