extends RefCounted

const GROUND_SHADER := preload("res://ember_ground.gdshader")
const SOURCE_TILES := ["teress_ground_k11", "teress_ground_k13", "teress_ground_k12",
	"teress_farmland_f01", "teress_stone_g01", "teress_stone_g02", "teress_ground_f06", "teress_ground_f04"]
const MASK_SIZE := 640


func build(source_dir: String, road_mask: Image, road_bounds: Vector4, size: float,
		mine: Vector2, hunt: Vector2, smith: Vector2, paving: Image = null) -> ShaderMaterial:
	var tiles: Array[Image] = []
	var normals: Array[Image] = []
	var averages: Array[Color] = []
	var baked_tiles: Array[Image] = []
	for i in range(SOURCE_TILES.size()):
		var tile := load_layer(source_dir, SOURCE_TILES[i], false)
		if tile == null:
			return null
		tiles.append(tile)
		var small := tile.duplicate() as Image
		small.clear_mipmaps()
		small.resize(16, 16, Image.INTERPOLATE_LANCZOS)
		baked_tiles.append(small)
		var average := small.duplicate() as Image
		average.resize(1, 1, Image.INTERPOLATE_LANCZOS)
		averages.append(average.get_pixel(0, 0))
		if i >= 4:
			var normal := load_layer(source_dir, SOURCE_TILES[i] + "_nm", true)
			if normal == null:
				return null
			normals.append(normal)
	var tile_array := Texture2DArray.new()
	var normal_array := Texture2DArray.new()
	if tile_array.create_from_images(tiles) != OK or normal_array.create_from_images(normals) != OK:
		push_error("烬石原地表图层尺寸或像素格式不一致")
		return null
	var lower := Image.create_empty(MASK_SIZE, MASK_SIZE, false, Image.FORMAT_RGBA8)
	var upper := Image.create_empty(MASK_SIZE, MASK_SIZE, false, Image.FORMAT_RGBA8)
	var baked := Image.create_empty(MASK_SIZE, MASK_SIZE, false, Image.FORMAT_RGB8)
	var noise := FastNoiseLite.new()
	noise.seed = 27839
	noise.frequency = 0.038
	for z in range(MASK_SIZE):
		for x in range(MASK_SIZE):
			var p := Vector2(x + 0.5, z + 0.5) * (size / MASK_SIZE)
			var variation := noise.get_noise_2dv(p)
			var road_px := Vector2i(p - Vector2(road_bounds.x, road_bounds.y))
			var road := road_mask.get_pixelv(road_px).r
			var weights := zone_weights(p, variation, road, mine, hunt, smith)
			lower.set_pixel(x, z, Color(weights[0], weights[1], weights[2], weights[3]))
			upper.set_pixel(x, z, Color(weights[4], weights[5], weights[6], weights[7]))
			var tint := Color(0, 0, 0, 1)
			var total := 0.0
			var angled := p.rotated(PI / 6.0)
			for i in range(weights.size()):
				if weights[i] <= 0.001:
					continue
				var weight: float = weights[i] * (averages[i].a if i == 7 else 1.0)
				var sample_uv := angled / (5.0 + i * 0.43)
				var texel := Vector2i(posmod(floori(sample_uv.x * 16.0), 16),
					posmod(floori(sample_uv.y * 16.0), 16))
				tint += averages[i].lerp(baked_tiles[i].get_pixelv(texel), 0.38) * weight
				total += weight
			baked.set_pixel(x, z, tint / total)
	baked.generate_mipmaps()
	var material := ShaderMaterial.new()
	material.shader = GROUND_SHADER
	material.set_shader_parameter("ground_tiles", tile_array)
	material.set_shader_parameter("ground_normals", normal_array)
	material.set_shader_parameter("lower_weights", ImageTexture.create_from_image(lower))
	material.set_shader_parameter("upper_weights", ImageTexture.create_from_image(upper))
	material.set_shader_parameter("world_basemap", ImageTexture.create_from_image(baked))
	material.set_shader_parameter("shared_road_mask", ImageTexture.create_from_image(road_mask))
	material.set_shader_parameter("shared_road_bounds", road_bounds)
	material.set_shader_parameter("world_size", size)
	if paving != null:
		var stone_dir := source_dir.get_base_dir().path_join("ember_site")
		var stone := load_layer(stone_dir, "ingen_floor_stone_k05.tga.dds", false)
		var normal := load_layer(stone_dir, "ingen_floor_stone_k05_nm.tga.dds", true)
		if stone == null or normal == null:
			return null
		paving.generate_mipmaps()
		material.set_shader_parameter("city_paving", true)
		material.set_shader_parameter("paving_mask", ImageTexture.create_from_image(paving))
		material.set_shader_parameter("paving_albedo", ImageTexture.create_from_image(stone))
		material.set_shader_parameter("paving_normal", ImageTexture.create_from_image(normal))
	return material


func load_layer(source_dir: String, name: String, normal: bool) -> Image:
	var image := Image.load_from_file(source_dir.path_join(name + ".png"))
	if image == null or image.is_empty():
		push_error("缺奇兵泰雷斯地表层：" + name + "，请重跑 prepare_raiderz_ground.py")
		return null
	image.convert(Image.FORMAT_RGBA8)
	image.generate_mipmaps(normal)
	return image


func zone_weights(p: Vector2, variation: float, road: float, mine: Vector2, hunt: Vector2,
		smith: Vector2) -> Array[float]:
	# 蒙版与烬石道路和地貌对应。泰雷斯原蒙版坐标属于原地图。
	var mine_rock := patch(p, mine + Vector2(25, -7), Vector2(38, 23), variation)
	var rift_rock := patch(p, hunt + Vector2(10, 30), Vector2(44, 25), variation)
	var exposed := maxf(mine_rock, rift_rock) * (0.74 + 0.22 * variation)
	var dark_rock := exposed * smoothstep(-0.32, 0.38, variation)
	var soil := patch(p, smith + Vector2(4, 6), Vector2(22, 14), variation) * 0.68
	soil *= 1.0 - exposed
	var shoulder := (1.0 - absf(road * 2.0 - 1.0)) * 0.46
	var remaining := (1.0 - road) * (1.0 - shoulder)
	var grass := (1.0 - exposed - soil) * remaining
	var dark_grass := smoothstep(0.04, 0.47, variation) * 0.72
	var dry_grass := (1.0 - smoothstep(-0.50, -0.08, variation)) * 0.48
	return [grass * (1.0 - dark_grass - dry_grass), grass * dark_grass, grass * dry_grass,
		soil * remaining, (exposed - dark_rock) * remaining, dark_rock * remaining, road,
		shoulder * (1.0 - road)]


func patch(point: Vector2, center: Vector2, radii: Vector2, variation: float) -> float:
	return 1.0 - smoothstep(0.45, 1.0, ((point - center) / radii).length() + variation * 0.30)
