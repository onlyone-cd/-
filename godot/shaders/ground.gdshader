// 地表着色器
// 逐格填色会有直角台阶和马赛克感，所以把地形数据编码成一张 w×h 的小图，
// 在这里做「双线性权重混合 + 噪声扰动边界」，路面边缘就会自然化开。
// R = 路面权重，G = 深草，B = 苔草，都按 0..1 存，混合后仍是连续值。

shader_type canvas_item;
render_mode blend_mix;

uniform vec2 map_size = vec2(140.0, 120.0);   // 地图格数
uniform vec2 world_size = vec2(8960.0, 4800.0); // 地图像素尺寸

uniform sampler2D tile_map : filter_nearest, repeat_disable;
uniform sampler2D tex_grass : repeat_enable, filter_linear;
uniform sampler2D tex_stone : repeat_enable, filter_linear;

uniform vec2 grass_tile = vec2(430.0, 322.0);  // 草地纹理在世界里的实际尺寸
uniform vec2 stone_tile = vec2(330.0, 248.0);  // 石板纹理同理
uniform float stone_block = 34.0;              // 单块石板的边长（世界像素）

uniform vec4 tint_grass : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 tint_stone : source_color = vec4(1.0, 1.0, 1.0, 1.0);

// 1 = 输出纹理周期棋盘，用来核对平铺密度；0 = 正常渲染
uniform int debug_mode = 0;

// 1 = 洞窟：整片岩地，路面只作暗色踩踏通道
uniform int is_cave = 0;

// 无 sine 哈希：sin(dot()) 在整数格点上会因浮点精度产生伪相关，
// 表现成整片地面"左冷右暖"的色区，必须换掉。
float hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// 在格中心对齐的坐标下取四个角做双线性
vec4 blendTiles(vec2 cellp) {
	vec2 i = floor(cellp);
	vec2 f = cellp - i;
	vec2 inv = 1.0 / map_size;
	// 四角采样，注意贴图尺寸是 map_size，采样点取格子中心
	vec4 c00 = texture(tile_map, (i + vec2(0.5, 0.5)) * inv);
	vec4 c10 = texture(tile_map, (i + vec2(1.5, 0.5)) * inv);
	vec4 c01 = texture(tile_map, (i + vec2(0.5, 1.5)) * inv);
	vec4 c11 = texture(tile_map, (i + vec2(1.5, 1.5)) * inv);
	vec4 a = mix(c00, c10, f.x);
	vec4 b = mix(c01, c11, f.x);
	return mix(a, b, f.y);
}

void fragment() {
	// 世界像素坐标 → 纹理坐标
	vec2 px = UV * world_size;

	// 格坐标（中心对齐），再用两层噪声把格边界揉碎
	vec2 cellp = UV * map_size - 0.5;
	vec2 warp = vec2(
		vnoise(cellp * 0.62) - 0.5,
		vnoise(cellp * 0.62 + vec2(41.3, 17.9)) - 0.5
	);
	vec2 cp = cellp + warp * 3.0;   // 扰动量给足，格边界才不会露出直角

	vec4 w = blendTiles(cp);

	// 路面权重：过渡区间收窄一点，路缘才会"止"在合理位置，
	// 太宽会把路吃成一片糊；太窄又回到直角台阶。
	float road = smoothstep(0.30, 0.72, w.r);
	// 深草与苔草只做色调微调，不改变纹理种类
	float dark = smoothstep(0.35, 0.85, w.g);
	float moss = smoothstep(0.35, 0.85, w.b);

	// 纹理平铺：按世界像素走，并给每块加一点随机偏移，
	// 否则 400×300 的纹理对齐铺开会看出明显的行列重复。
	vec2 g_uv = (px + vec2(vnoise(px * 0.011) - 0.5, vnoise(px * 0.013 + 9.0) - 0.5) * 26.0) / grass_tile;
	vec2 s_uv = (px + vec2(vnoise(px * 0.009 + 3.0) - 0.5, vnoise(px * 0.012) - 0.5) * 22.0) / stone_tile;

	vec3 col;
	if (debug_mode == 1) {
		// 一个纹理周期 = 1 格，直接看屏幕上横跨几个周期
		vec2 f = fract(s_uv);
		float chk = step(0.5, f.x) * step(0.5, f.y);
		col = vec3(chk * 0.55 + 0.45);
	} else if (debug_mode == 2) {
		vec2 f = fract(g_uv);
		float chk = step(0.5, f.x) * step(0.5, f.y);
		col = vec3(chk * 0.55 + 0.45);
	} else {
		// ── 草地：程序化合成 ──────────────────────────────────────
		// 素材里的草地样本是「高草地块」，草叶几乎占满整格，平铺出来像水草，
		// 所以主体改用多尺度噪声，素材纹理只提供高频颗粒。
		float n1 = vnoise(px * 0.0062);
		float n2 = vnoise(px * 0.0205);
		float n3 = vnoise(px * 0.072) * 0.55 + vnoise(px * 0.196 + 5.0) * 0.45;
		vec3 gLow  = vec3(0.352, 0.428, 0.232);
		vec3 gHigh = vec3(0.566, 0.612, 0.340);
		vec3 grass = mix(gLow, gHigh, clamp(n2 * 0.62 + n1 * 0.38, 0.0, 1.0));
		grass *= 0.91 + 0.18 * n3;
		// 细草丝：横长竖短的各向异性噪声，读起来像草叶走向而不是斑点
		float blade = vnoise(px * vec2(0.62, 0.26)) * vnoise(px * vec2(0.21, 0.095) + 17.0);
		grass *= 0.93 + 0.17 * blade;
		// 借素材草纹的颗粒，权重压得很低，不会显出重复图案
		grass *= 0.90 + 0.20 * texture(tex_grass, g_uv).rgb;
		// 枯草斑：整片一个绿会读成"塑胶草皮"，掺进成片的干黄才像野地
		float dry = smoothstep(0.58, 0.88, vnoise(px * 0.0038 + 123.0));
		grass = mix(grass, grass * vec3(1.22, 1.06, 0.70), dry * 0.72);

		// 深草偏冷暗、苔草偏黄
		grass *= vec3(1.0 - 0.055 * dark + 0.030 * moss,
		              1.0 - 0.045 * dark + 0.018 * moss,
		              1.0 - 0.100 * dark - 0.030 * moss);

		// ── 石板路：Voronoi 切石块 ────────────────────────────────
		// 素材石板是带装饰纹的大砖，整张平铺会出现规则花纹。
		// 改成程序化分块、每块单独调明暗，纹理重复就被彻底打散。
		vec2 sp = px / stone_block;
		sp += vec2(vnoise(sp * 0.55), vnoise(sp * 0.55 + vec2(23.0, 7.0))) * 0.5;
		vec2 n = floor(sp);
		vec2 f = fract(sp);
		float d1 = 8.0;
		float d2 = 8.0;
		vec2 cid = vec2(0.0);
		for (int j = -1; j <= 1; j++) {
			for (int i = -1; i <= 1; i++) {
				vec2 g = vec2(float(i), float(j));
				vec2 o = vec2(hash21(n + g), hash21(n + g + vec2(19.7, 71.3)));
				vec2 r = g + o * 0.86 + 0.07 - f;
				float d = dot(r, r);
				if (d < d1) {
					d2 = d1; d1 = d; cid = n + g;
				} else if (d < d2) {
					d2 = d;
				}
			}
		}
		float edge = sqrt(d2) - sqrt(d1);
		float seam = smoothstep(0.010, 0.072, edge);   // 0 = 石缝，窄一点才像铺地而不是龟裂
		// 石板颜色完全程序化：素材石板自带装饰纹，一旦参与取色，
		// 整片路面就会浮出规则花纹。这里只用 Voronoi 的每块随机值与噪声做斑驳。
		float rnd = hash21(cid * 1.7);
		vec3 stone = mix(vec3(0.512, 0.535, 0.528), vec3(0.742, 0.706, 0.602), rnd);
		// 三分之一左右的石块再偏冷一档，让铺面有冷暖交错
		stone = mix(stone, stone * vec3(0.90, 0.97, 1.00), step(0.72, hash21(cid * 3.1)) * 0.7);
		stone *= 0.93 + 0.14 * vnoise(px * 0.135);        // 表面颗粒
		stone *= 0.94 + 0.12 * vnoise(px * 0.021 + 5.0);  // 大片污渍
		stone *= mix(0.55, 1.0, seam);                    // 石缝压暗
		// 石缝与低洼处长青苔：古村石板的辨识度全靠这一层
		float mossy = smoothstep(0.66, 0.94, vnoise(px * 0.0135 + 31.0));
		mossy *= 1.0 - smoothstep(0.01, 0.055, edge) * 0.75;   // 只在缝里长，别糊成斑块
		stone = mix(stone, stone * vec3(0.80, 0.92, 0.68), mossy * 0.40);

		// 磨损露土：长期踩踏的地方石板没了，露出夯土。整片石板太单调，靠这个破。
		float dirtPatch = smoothstep(0.56, 0.82, vnoise(px * 0.0043 + 77.0));
		stone = mix(stone, vec3(0.640, 0.566, 0.452) * (0.92 + 0.14 * vnoise(px * 0.06)), dirtPatch * 0.62);

		// ── 洞窟岩地 ──────────────────────────────────────────────
		// 岩地不能沿用草地分支（读起来像苔藓坡），单独走一层粗糙岩面。
		vec2 rcp = px / 52.0;
		rcp += vec2(vnoise(rcp * 0.42), vnoise(rcp * 0.42 + vec2(13.0, 91.0))) * 0.6;
		vec2 rn = floor(rcp);
		vec2 rf = fract(rcp);
		float e2 = 8.0;
		float rd1 = 8.0;
		float rd2 = 8.0;
		vec2 rcid = vec2(0.0);
		for (int rj = -1; rj <= 1; rj++) {
			for (int ri = -1; ri <= 1; ri++) {
				vec2 rg = vec2(float(ri), float(rj));
				vec2 ro = vec2(hash21(rn + rg), hash21(rn + rg + vec2(51.3, 11.7)));
				vec2 rr = rg + ro * 0.9 + 0.05 - rf;
				float rd = dot(rr, rr);
				if (rd < rd1) { rd2 = rd1; rd1 = rd; rcid = rn + rg; }
				else if (rd < rd2) { rd2 = rd; }
			}
		}
		float redge = sqrt(rd2) - sqrt(rd1);
		float rrnd = hash21(rcid * 2.3);
		vec3 rock = mix(vec3(0.290, 0.288, 0.276), vec3(0.470, 0.452, 0.418), rrnd);
		rock *= 0.88 + 0.24 * vnoise(px * 0.13 + 3.0);
		rock *= 0.92 + 0.16 * vnoise(px * 0.018 + 41.0);
		rock *= mix(0.45, 1.0, smoothstep(0.008, 0.10, redge));

		// 洞窟里的路面是被踩实的碎石土道，比岩面略暖略亮
		vec3 cavePath = mix(vec3(0.400, 0.372, 0.322), vec3(0.520, 0.482, 0.418), rrnd);
		cavePath *= 0.90 + 0.18 * vnoise(px * 0.16);
		vec3 cave = mix(rock, cavePath, road * 0.85);

		col = mix(grass, stone, road);
		col = mix(col, cave, float(is_cave));

		// 路缘土带：草与石硬切会很假，过渡区压一层薄土
		float fringe = 1.0 - abs(road * 2.0 - 1.0);
		col = mix(col, vec3(0.616, 0.572, 0.462), fringe * 0.30);

		// 大尺度明暗：整片地面不能是均匀一片，否则像水泥。低频噪声很便宜。
		float big = vnoise(px * 0.00035) * 0.5 + vnoise(px * 0.0011) * 0.5;
		col *= 0.90 + 0.18 * big;

		// 整体亮度与色温：村庄是日头下的暖调，不能读成阴湿的石板地
		col *= vec3(1.02, 1.00, 0.955);
		col *= 1.06;

		// 阳光方向：左上略亮，右下略沉，跟建筑的受光一致
		col *= 1.0 + (0.05 - (UV.x * 0.04 + UV.y * 0.03));
	}

	COLOR = vec4(col, 1.0);
}
