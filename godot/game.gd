extends Node3D

const State = preload("res://farm_state.gd")
const InteriorBuilder = preload("res://interiors.gd")
const SAVE = "user://save-3d-v3.json"
var farm = State.new()
var world: Node3D
var crops_root: Node3D
var player: CharacterBody3D
var avatar: Node3D
var torso: Node3D
var left_arm: Node3D
var right_arm: Node3D
var left_leg: Node3D
var right_leg: Node3D
var watering_can: Node3D
var camera: Camera3D
var sun: DirectionalLight3D
var environment: WorldEnvironment
var seasonal_materials = {}
var materials = {}
var targets = []
var bed_positions = []
var selected = 0
var yaw = 0.0
var pitch = 0.39
var distance = 7.3
var animation_time = 0.0
var action_time = 0.0
var water_action = false
var autosave_time = 0.0
var dark = true
var paused = false
var smoke_mode = false
var test_mode = false
var loaded_save = false
var status: Label
var action_label: Label
var day_label: Label
var money_label: Label
var inventory_label: Label
var energy_bar: ProgressBar
var energy_label: Label
var season_label: Label
var help_layer: Control
var pause_panel: Panel
var seed_buttons = []
var ui_root: Control
var ui_panels = []
var ui_buttons = []
var ui_labels = []
var focus_ring: MeshInstance3D
var weather_particles: GPUParticles3D
var steam: GPUParticles3D
var flower_root: Node3D
var apple_root: Node3D
var snow_root: Node3D
var title_bar: Panel
var saved_window_size = Vector2i(1440, 900)
var was_maximized = false
var test_errors = []
var drag_offset = Vector2i.ZERO
var dragging = false
var resizing = false
var resize_edge = Vector2i.ZERO
var resize_start_mouse = Vector2i.ZERO
var resize_start_rect = Rect2i()
var restore_rect = Rect2i(80,60,1440,900)
var interiors
var pending_action = {}
var water_label: Label
var water_bar: ProgressBar
var location_label: Label
var water_surface: MeshInstance3D
var water_stream: GPUParticles3D
var well_bucket: Node3D
var well_rope: MeshInstance3D
var well_wheel: Node3D

class WindowDot extends Button:
	var dot_color = Color.WHITE
	var glyph = ""
	func _draw():
		draw_circle(Vector2(14,14),7,dot_color)
		if is_hovered() or has_focus():
			var f = get_theme_default_font()
			draw_string(f,Vector2(9,18),glyph,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color("373f34"))
	func _process(_delta): queue_redraw()

func _ready():
	Engine.max_fps = 60
	var args = OS.get_cmdline_user_args()
	smoke_mode = "--smoke" in args
	test_mode = smoke_mode or "--self-test" in args
	DisplayServer.window_set_title("Симулятор пенсионера · 3D")
	if not test_mode: load_progress()
	world = Node3D.new()
	add_child(world)
	interiors = InteriorBuilder.new(self)
	build_environment()
	build_landscape()
	build_house(Vector3(-7.3, 0, -8.5), false)
	build_house(Vector3(9.0, 0, -8.5), true)
	build_greenhouse()
	build_garden()
	if has_meta("saved_doors"): interiors.restore_doors(get_meta("saved_doors"))
	build_character()
	build_camera()
	build_interface()
	refresh_season()
	refresh_plants()
	apply_theme()
	update_interface()
	if not loaded_save and not test_mode: show_help(true)
	get_tree().root.close_requested.connect(quit_game)
	get_tree().auto_accept_quit = false
	if smoke_mode: call_deferred("run_smoke")
	elif "--self-test" in args: call_deferred("run_runtime_checks")
	else: call_deferred("validate_spawn")

func mat(hex_color, roughness = 0.9):
	var key = str(hex_color) + str(roughness)
	if materials.has(key): return materials[key]
	var m = StandardMaterial3D.new()
	m.albedo_color = Color(hex_color)
	m.roughness = roughness
	materials[key] = m
	return m

func seasonal(key, initial):
	var m = StandardMaterial3D.new()
	m.albedo_color = Color(initial)
	m.roughness = 0.96
	seasonal_materials[key] = m
	return m

func mesh_node(mesh, material, pos, parent = null):
	var n = MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = material
	(parent if parent != null else world).add_child(n)
	n.position = pos
	return n

func box(pos, size, material, parent = null, solid = false, layer = 1):
	var m = BoxMesh.new()
	m.size = size
	var n = mesh_node(m, material, pos, parent)
	if solid:
		var body = StaticBody3D.new()
		body.collision_layer = layer
		n.add_child(body)
		var c = CollisionShape3D.new()
		var shape = BoxShape3D.new()
		shape.size = size
		c.shape = shape
		body.add_child(c)
	return n

func sphere(pos, scale_value, material, parent = null):
	var m = SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 12
	m.rings = 6
	var n = mesh_node(m, material, pos, parent)
	n.scale = scale_value
	return n

func cylinder(pos, radius, height, material, parent = null, top = -1.0):
	var m = CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius if top < 0 else top
	m.height = height
	m.radial_segments = 10
	return mesh_node(m, material, pos, parent)

func capsule(pos, radius, height, material, parent):
	var m = CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 10
	m.rings = 4
	return mesh_node(m, material, pos, parent)

func beam(a, b, radius, material, parent = null):
	var n = cylinder((a + b) * 0.5, radius, a.distance_to(b), material, parent)
	if a.distance_to(b) > 0.0001: n.quaternion = Quaternion(Vector3.UP, (b - a).normalized())
	return n

func group(pos = Vector3.ZERO, parent = null):
	var n = Node3D.new()
	(parent if parent != null else world).add_child(n)
	n.position = pos
	return n

func triangles(vertices, material, parent):
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Godot uses clockwise winding for front faces.
	for i in range(0,vertices.size(),3):
		for j in [0,2,1]: st.add_vertex(vertices[i+j])
	st.generate_normals()
	return mesh_node(st.commit(), material, Vector3.ZERO, parent)

func sign_board(text, pos, width = 2.3):
	var root = group(pos)
	box(Vector3(0, 0.2, 0), Vector3(width, 0.48, 0.09), mat("ddd0a6"), root)
	box(Vector3(0, -0.5, 0), Vector3(0.09, 1.0, 0.09), mat("80684b"), root)
	var label = Label3D.new()
	label.text = text
	label.font_size = 42
	label.pixel_size = 0.007
	label.modulate = Color("314b3b")
	label.outline_size = 0
	label.no_depth_test = false
	label.position = Vector3(0, 0.19, 0.055)
	root.add_child(label)
	return root

func build_environment():
	environment = WorldEnvironment.new()
	add_child(environment)
	var e = Environment.new()
	var sky = Sky.new()
	var sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("719fb9")
	sky_mat.sky_horizon_color = Color("dde4ce")
	sky_mat.ground_horizon_color = Color("c4d2b4")
	sky_mat.ground_bottom_color = Color("75896c")
	sky.sky_material = sky_mat
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("b9cee0")
	e.ambient_light_energy = 0.30
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	e.tonemap_exposure = 0.9
	e.fog_enabled = true
	e.fog_light_color = Color("c6d2be")
	e.fog_density = 0.0035
	environment.environment = e
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -32, 0)
	sun.light_color = Color("fff3dc")
	sun.light_energy = 0.70
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70
	sun.shadow_bias = 0.04
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(sun)

func build_landscape():
	var ground = seasonal("ground", "87996b")
	var image = Image.create(128,128,false,Image.FORMAT_RGBA8)
	var noise = FastNoiseLite.new()
	noise.seed = 7341
	noise.frequency = .13
	for iy in range(128):
		for ix in range(128):
			var value = .92+noise.get_noise_2d(ix,iy)*.075
			image.set_pixel(ix,iy,Color(value,value,value,1))
	ground.albedo_texture = ImageTexture.create_from_image(image)
	ground.uv1_scale = Vector3(48,48,1)
	var leaves = seasonal("leaves", "7b9b57")
	seasonal("leaves_light", "9daf70")
	var path = seasonal("path", "b7a280")
	box(Vector3(0, -0.105, 0), Vector3(260, 0.3, 260), ground, null, true)
	box(Vector3(0, -0.02, 0), Vector3(29, 0.15, 30), ground)
	box(Vector3(-0.2, 0.058, 5), Vector3(2.0, 0.025, 18), path)
	box(Vector3(0, 0.06, -4.5), Vector3(18, 0.025, 1.8), path)
	box(Vector3(-7.4, 0.06, -1.9), Vector3(1.7, 0.025, 6), path)
	box(Vector3(6, 0.06, 10.8), Vector3(13.5, 0.025, 1.6), path)
	var rng = RandomNumberGenerator.new()
	rng.seed = 7341
	for i in range(32):
		var angle = TAU * float(i) / 32.0
		var radius = rng.randf_range(42, 75)
		sphere(Vector3(cos(angle) * radius, -2, sin(angle) * radius), Vector3(rng.randf_range(13, 24), rng.randf_range(7, 13), rng.randf_range(12, 22)), leaves)
	for i in range(34):
		var pos = Vector3(rng.randf_range(-32, 32), 0, rng.randf_range(-32, 30))
		if abs(pos.x) < 16 and abs(pos.z) < 17: continue
		build_tree(pos, rng.randf_range(0.8, 1.5), false)
	var wood = mat("d0b787")
	for x in range(-14, 15):
		for z in [-14.6, 14.6]:
			if z > 0 and abs(x) < 2: continue
			box(Vector3(x, 0.8, z), Vector3(0.13, 1.6, 0.14), wood)
	for z in range(-14, 15):
		for x in [-14.3, 14.3]: box(Vector3(x, 0.8, z), Vector3(0.14, 1.6, 0.13), wood)
	for y in [0.55, 1.15]:
		box(Vector3(0, y, -14.6), Vector3(28.6, 0.12, 0.12), wood)
		for x in [-14.3, 14.3]: box(Vector3(x, y, 0), Vector3(0.12, 0.12, 29.2), wood)
		for x in [-8.2, 8.2]: box(Vector3(x, y, 14.6), Vector3(12.1, 0.12, 0.12), wood)
	# Invisible fence collision keeps the character on the plot.
	for x in [-14.5, 14.5]: box(Vector3(x, 0.7, 0), Vector3(0.15, 1.4, 30), wood, null, true).visible = false
	for z in [-14.8, 14.8]: box(Vector3(0, 0.7, z), Vector3(29, 1.4, 0.15), wood, null, true).visible = false
	var gate = group(Vector3(0, 0, 14.6))
	for i in range(7): box(Vector3(-1.3 + i * 0.43, 0.8, 0), Vector3(0.26, 1.3, 0.1), mat("8e9c71"), gate)
	box(Vector3(0, 0.5, 0), Vector3(2.9, 0.13, 0.12), wood, gate)
	box(Vector3(0, 1.1, 0), Vector3(2.9, 0.13, 0.12), wood, gate)
	sign_board("УРОЖАЙ", Vector3(2.5, 1.4, 13.4), 2.0)
	add_target("gate", Vector3(0, 0, 13.0), "Калитка", "E · Продать урожай    R · Семена, 60 ₽")
	add_target("snow", Vector3(6.8, 0, 11), "Дорожка", "E · Убрать снег")
	# An old well and a garden bench, each with a physical body.
	var well = group(Vector3(2, 0, -7.5))
	var well_wall = CylinderMesh.new()
	well_wall.bottom_radius = .68
	well_wall.top_radius = .68
	well_wall.height = .95
	well_wall.cap_top = false
	var well_stone = mat("9c9b8c").duplicate()
	well_stone.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_node(well_wall,well_stone,Vector3(0,.5,0),well)
	cylinder(Vector3(0,.08,0),.55,.015,mat("253e40"),well)
	cylinder(Vector3(0,.20,0),.52,.012,mat("496e7a",.25),well)
	var rim = TorusMesh.new()
	rim.inner_radius = .53
	rim.outer_radius = .76
	rim.rings = 24
	rim.ring_segments = 8
	mesh_node(rim,mat("b5b3a0"),Vector3(0,.98,0),well)
	for x in [-0.8, 0.8]: box(Vector3(x, 1.2, 0), Vector3(0.13, 2.4, 0.13), mat("8b6a48"), well)
	box(Vector3(0, 2.4, 0), Vector3(2, 0.18, 1.6), mat("a07752"), well)
	box(Vector3(2, 0.5, -7.5), Vector3(1.3, 1, 1.3), wood, null, true).visible = false
	well_bucket = group(Vector3(2,1.1,-7.5))
	var bucket_mesh = CylinderMesh.new()
	bucket_mesh.bottom_radius = .16
	bucket_mesh.top_radius = .20
	bucket_mesh.height = .35
	bucket_mesh.cap_top = false
	mesh_node(bucket_mesh,mat("8a9e97",.5),Vector3.ZERO,well_bucket)
	well_rope = cylinder(Vector3(2,1.65,-7.5),.016,1.1,mat("9b8a63"))
	well_wheel = group(Vector3(2.85,1.8,-7.5))
	beam(Vector3.ZERO,Vector3(.32,0,0),.035,mat("827050"),well_wheel)
	beam(Vector3(.32,0,0),Vector3(.32,.23,0),.035,mat("827050"),well_wheel)
	add_target("well",Vector3(2,0,-7.5),"Колодец","E · Набрать воду в лейку")
	targets.back()["range"] = 1.1
	var bench = group(Vector3(2, 0, -3))
	box(Vector3(0, 0.52, 0), Vector3(2.2, 0.16, 0.65), mat("ac8c60"), bench)
	box(Vector3(0, 0.96, -0.3), Vector3(2.2, 0.52, 0.12), mat("ac8c60"), bench)
	for x in [-0.8, 0.8]: box(Vector3(x, 0.27, 0), Vector3(0.12, 0.55, 0.5), mat("4a5f4b"), bench)
	# Small grass tufts share one draw call.
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var blade = CylinderMesh.new()
	blade.bottom_radius = 0.05
	blade.top_radius = 0.0
	blade.height = 0.23
	blade.radial_segments = 3
	mm.mesh = blade
	mm.instance_count = 440
	var grass = MultiMeshInstance3D.new()
	grass.multimesh = mm
	grass.material_override = seasonal("tufts", "889c61")
	world.add_child(grass)
	for i in range(440):
		var pos = Vector3(rng.randf_range(-13.6, 13.6), 0.17, rng.randf_range(-13.9, 13.9))
		if Rect2(-13.2,-13.1,11.8,9.3).has_point(Vector2(pos.x,pos.z)) or Rect2(5.3,-12.6,7.4,8.3).has_point(Vector2(pos.x,pos.z)): pos.y = -4
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))

func add_target(id, pos, title, hint, bed = -1):
	targets.append({"id": id, "pos": pos, "title": title, "hint": hint, "bed": bed})
	if bed>=0: targets.back()["range"] = 1.9

func build_house(pos, bath):
	if bath: interiors.build_bath(pos)
	else: interiors.build_house(pos)

func build_greenhouse():
	var n = group(Vector3(8,0,3.3))
	var frame = mat("e0d9b7")
	var glass = StandardMaterial3D.new()
	glass.albedo_color = Color(0.68,0.84,0.81,0.15)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.roughness = 0.22
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	box(Vector3(0,-.055,0),Vector3(5.3,.2,7.5),mat("9b9d80"),n)
	for x in [-2.65,2.65]:
		box(Vector3(x,1.5,0),Vector3(.06,3,7.5),glass,n,true,8)
		for z in [-3.75,-1.25,1.25,3.75]: box(Vector3(x,1.55,z),Vector3(.09,3.1,.09),frame,n)
		box(Vector3(x,1.55,0),Vector3(.09,.08,7.5),frame,n)
		box(Vector3(x,3.1,0),Vector3(.09,.1,7.5),frame,n)
	box(Vector3(0,1.55,-3.75),Vector3(5.3,3.1,.06),glass,n,true,8)
	for x in [-1.85,1.85]: box(Vector3(x,1.55,3.75),Vector3(1.6,3.1,.06),glass,n,true,8)
	for x in [-1.05,1.05]: box(Vector3(x,1.55,3.75),Vector3(.09,3.1,.1),frame,n)
	box(Vector3(0,3.1,3.75),Vector3(5.3,.11,.11),frame,n)
	for z in [-3.75,-1.25,1.25,3.75]:
		beam(Vector3(-2.65,3.1,z),Vector3(0,4.2,z),.055,frame,n)
		beam(Vector3(0,4.2,z),Vector3(2.65,3.1,z),.055,frame,n)
	box(Vector3(0,4.2,0),Vector3(.11,.11,7.5),frame,n)
	triangles([Vector3(-2.65,3.1,-3.75),Vector3(-2.65,3.1,3.75),Vector3(0,4.2,3.75),Vector3(-2.65,3.1,-3.75),Vector3(0,4.2,3.75),Vector3(0,4.2,-3.75),Vector3(0,4.2,-3.75),Vector3(0,4.2,3.75),Vector3(2.65,3.1,3.75),Vector3(0,4.2,-3.75),Vector3(2.65,3.1,3.75),Vector3(2.65,3.1,-3.75)],glass,n)
	sign_board("ТЕПЛИЦА",Vector3(11.7,1.5,7.2),2.3)

func build_tree(pos, scale_value, orchard):
	var n = group(pos)
	n.scale = Vector3.ONE * scale_value
	var trunk = mat("807054")
	cylinder(Vector3(0,1.5,0),.19,3,trunk,n,.12)
	beam(Vector3(0,1.8,0),Vector3(-.85,3.1,.2),.09,trunk,n)
	beam(Vector3(0,2.1,0),Vector3(.9,3.3,-.25),.09,trunk,n)
	var canopy = group(Vector3.ZERO,n)
	canopy.add_to_group("canopies")
	for v in [Vector3(-.8,3.3,.2),Vector3(.8,3.6,-.3),Vector3(0,4.1,0),Vector3(.2,3.4,.8)]:
		sphere(v,Vector3(1.12,1,1.1),seasonal_materials.get("leaves_light") if v.y>4 else seasonal_materials.get("leaves"),canopy)
	if orchard:
		var body = StaticBody3D.new()
		n.add_child(body)
		var shape = CollisionShape3D.new()
		var c = CylinderShape3D.new()
		c.radius = .3
		c.height = 2.3
		shape.shape = c
		shape.position.y = 1.15
		body.add_child(shape)
	return n

func build_garden():
	for i in range(12):
		var pos = Vector3(-4.8+(i%4)*2.65,0,0.2+int(i/4)*3.25) if i<8 else Vector3(6.5+((i-8)%2)*3,0,1.6+int((i-8)/2)*3.0)
		bed_positions.append(pos)
		var size = Vector3(1.9,.2,2.15)
		box(pos+Vector3(0,.15,0),size,mat("8d6d49"),null,true)
		for x in [-1.0,1.0]: box(pos+Vector3(x,.23,0),Vector3(.1,.24,2.3),mat("b69b6b"))
		for z in [-1.1,1.1]: box(pos+Vector3(0,.23,z),Vector3(2.1,.24,.1),mat("b69b6b"))
		add_target("bed",pos,"Грядка %d" % (i+1),"",i)
	build_tree(Vector3(-10,0,4.4),1.05,true)
	build_tree(Vector3(-9.1,0,8),.9,true)
	add_target("tree",Vector3(-9.5,0,6.1),"Яблони","E · Полить / собрать яблоки")
	box(Vector3(-7.5,.15,10.8),Vector3(5,.25,1.8),mat("86654c"))
	add_target("flowers",Vector3(-7.4,0,10.8),"Цветник","E · Полить цветы")
	sign_board("САД",Vector3(-11.8,1.3,10.9),1.5)
	crops_root = group()
	flower_root = group()
	apple_root = group()
	snow_root = group()
	var torus = TorusMesh.new()
	torus.inner_radius = 1.15
	torus.outer_radius = 1.21
	torus.rings = 40
	torus.ring_segments = 6
	var ring_mat = mat("f7dfa0")
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	focus_ring = mesh_node(torus,ring_mat,Vector3(0,.32,0))
	focus_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	focus_ring.visible = false
	weather_particles = make_particles(Vector3(0,13,0),false,false)

func make_particles(pos, snow, is_steam):
	var particles = GPUParticles3D.new()
	world.add_child(particles)
	particles.position = pos
	particles.amount = 25 if is_steam else 300
	particles.lifetime = 3.0 if is_steam else 5.0
	particles.visibility_aabb = AABB(Vector3(-30,-20,-30),Vector3(60,40,60))
	var process = ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(.15,.1,.15) if is_steam else Vector3(17,1,17)
	process.direction = Vector3.UP if is_steam else Vector3(0,-1,0)
	process.spread = 12
	process.initial_velocity_min = .4 if is_steam else 2
	process.initial_velocity_max = .8 if is_steam else 3
	process.gravity = Vector3(0,.1,0) if is_steam else Vector3(0,-.8,0)
	process.scale_min = .2 if is_steam else .025
	process.scale_max = .5 if is_steam else .055
	particles.process_material = process
	var particle_mesh = SphereMesh.new()
	particle_mesh.radius = 1
	particle_mesh.height = 2
	particle_mesh.radial_segments = 6
	particle_mesh.rings = 3
	var pm = mat("e6eeee" if is_steam else "e6f4f4")
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_mesh.material = pm
	particles.draw_pass_1 = particle_mesh
	particles.emitting = false
	return particles

func build_character():
	player = CharacterBody3D.new()
	player.name = "Grandfather67"
	player.collision_layer = 2
	player.collision_mask = 25
	player.floor_snap_length = .4
	player.floor_max_angle = deg_to_rad(46)
	add_child(player)
	player.position = Vector3(0,.1,9.3)
	if loaded_save and has_meta("saved_position"):
		var p = get_meta("saved_position")
		player.position = Vector3(clampf(float(p[0]),-13.5,13.5),.1,clampf(float(p[1]),-13.5,13.5))
	var shape = CollisionShape3D.new()
	var c = CapsuleShape3D.new()
	c.radius = .29
	c.height = 1.8
	shape.shape = c
	shape.position.y = .94
	player.add_child(shape)
	avatar = group(Vector3.ZERO,player)
	var trousers = mat("555d55")
	var skin = mat("d5b18c")
	var shirt = mat("9aa89a")
	var vest = mat("596c68")
	var hair = mat("dedbd0")
	var shoes = mat("54483c")
	sphere(Vector3(0,.82,0),Vector3(.28,.14,.20),trousers,avatar)
	left_leg = group(Vector3(-.14,.79,0),avatar)
	right_leg = group(Vector3(.14,.79,0),avatar)
	for leg in [left_leg,right_leg]:
		capsule(Vector3(0,-.34,0),.115,.72,trousers,leg)
		box(Vector3(0,-.71,-.07),Vector3(.23,.15,.4),shoes,leg)
	torso = group(Vector3(0,.91,0),avatar)
	torso.rotation_degrees.x = 7
	capsule(Vector3(0,.26,0),.32,.72,vest,torso).scale = Vector3(1,.95,.7)
	box(Vector3(0,.29,-.225),Vector3(.08,.47,.02),mat("b8bfaa"),torso)
	for y in [.13,.25,.37,.49]: sphere(Vector3(0,y,-.247),Vector3(.018,.018,.012),mat("d4cfb4"),torso)
	left_arm = group(Vector3(-.34,.49,0),torso)
	right_arm = group(Vector3(.34,.49,0),torso)
	for arm in [left_arm,right_arm]:
		capsule(Vector3(0,-.18,0),.09,.39,shirt,arm)
		capsule(Vector3(0,-.43,-.025),.075,.25,skin,arm)
		sphere(Vector3(0,-.57,-.03),Vector3(.077,.095,.07),skin,arm)
	cylinder(Vector3(0,.68,-.025),.095,.14,skin,torso)
	var head = group(Vector3(0,.86,-.055),torso)
	sphere(Vector3(0,0,0),Vector3(.225,.285,.205),skin,head)
	for side in [-1,1]:
		sphere(Vector3(.215*side,-.01,0),Vector3(.045,.085,.05),skin,head)
		sphere(Vector3(.19*side,.06,.02),Vector3(.044,.17,.14),hair,head)
		sphere(Vector3(.085*side,-.015,-.189),Vector3(.022,.021,.012),mat("3e4136"),head)
		box(Vector3(.085*side,.045,-.201),Vector3(.094,.021,.018),hair,head)
		var rim = TorusMesh.new()
		rim.inner_radius = .059
		rim.outer_radius = .07
		rim.rings = 12
		rim.ring_segments = 5
		var glasses = mesh_node(rim,mat("695f4a",.3),Vector3(.086*side,-.009,-.205),head)
		glasses.rotation_degrees.x = 90
		glasses.scale = Vector3(1,.9,.82)
		sphere(Vector3(.047*side,-.103,-.203),Vector3(.06,.029,.026),hair,head)
	box(Vector3(0,-.007,-.21),Vector3(.07,.012,.013),mat("695f4a"),head)
	box(Vector3(0,-.151,-.178),Vector3(.074,.012,.018),mat("8d6a53"),head)
	sphere(Vector3(0,-.048,-.218),Vector3(.043,.065,.044),skin,head)
	sphere(Vector3(0,.23,.015),Vector3(.255,.10,.245),mat("9b977c"),head)
	sphere(Vector3(0,.19,-.17),Vector3(.24,.028,.20),mat("8a896f"),head)
	# A short wooden cane and a watering can become part of the animation.
	beam(Vector3(-.03,-.57,-.04),Vector3(-.03,-1.34,.04),.024,mat("7c6449"),left_arm)
	beam(Vector3(-.03,-.57,-.04),Vector3(.07,-.57,-.04),.028,mat("7c6449"),left_arm)
	watering_can = group(Vector3(.1,-.56,-.1),right_arm)
	watering_can.rotation.y = PI/2
	var can_mesh = CylinderMesh.new()
	can_mesh.bottom_radius = .14
	can_mesh.top_radius = .14
	can_mesh.height = .25
	can_mesh.cap_top = false
	var can_material = mat("749c9e",.5).duplicate()
	can_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh_node(can_mesh,can_material,Vector3(0,-.03,0),watering_can)
	water_surface = cylinder(Vector3(0,-.13,0),.13,.006,mat("6aadb9",.2),watering_can)
	beam(Vector3(.1,0,0),Vector3(.35,.07,0),.035,mat("749c9e",.5),watering_can)
	cylinder(Vector3(.35,.07,0),.065,.03,mat("9ab6ae"),watering_can).rotation_degrees.z = -60
	var handle = TorusMesh.new()
	handle.inner_radius = .105
	handle.outer_radius = .13
	handle.rings = 12
	handle.ring_segments = 5
	mesh_node(handle,mat("749c9e",.5),Vector3(0,.13,0),watering_can).rotation_degrees.x = 90
	watering_can.visible = false
	water_stream = GPUParticles3D.new()
	world.add_child(water_stream)
	water_stream.amount = 65
	water_stream.lifetime = .55
	var process = ParticleProcessMaterial.new()
	process.direction = Vector3.DOWN
	process.spread = 12
	process.initial_velocity_min = .7
	process.initial_velocity_max = 1.3
	process.gravity = Vector3(0,-5,0)
	process.scale_min = .012
	process.scale_max = .023
	water_stream.process_material = process
	var droplet = SphereMesh.new()
	droplet.radius = 1
	droplet.height = 2
	droplet.radial_segments = 6
	droplet.rings = 3
	droplet.material = mat("93c9da",.25)
	water_stream.draw_pass_1 = droplet
	water_stream.emitting = false

func build_camera():
	camera = Camera3D.new()
	add_child(camera)
	camera.current = true
	camera.fov = 58
	camera.near = .08
	camera.far = 260
	update_camera(1.0, true)

func update_camera(delta, snap = false):
	interiors.update(delta)
	var look = player.position + Vector3(0,1.35,0)
	var inside = interiors.zone!="outside"
	weather_particles.visible = not inside
	var use_distance = minf(distance,4.2) if inside else distance
	var use_pitch = maxf(pitch,.61) if inside else pitch
	var offset = Vector3(sin(yaw)*cos(use_pitch),sin(use_pitch),cos(yaw)*cos(use_pitch))*use_distance
	var ideal = look+offset
	var query = PhysicsRayQueryParameters3D.create(look,ideal,1 if inside else 17,[player.get_rid()])
	var hit = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty(): ideal = hit.position - offset.normalized()*.32
	var desired = ideal if snap else camera.position.lerp(ideal,1-exp(-12*delta))
	query.to = desired
	hit = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty(): desired = hit.position-(desired-look).normalized()*.25
	camera.position = desired
	if camera.position.distance_to(look) > .05: camera.look_at(look)
	interiors.fade_walls(camera.position,look)

func _physics_process(delta):
	if player == null: return
	if not paused and not test_mode:
		var ix = float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
		var iz = float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))-float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))
		var forward = Vector3(-sin(yaw),0,-cos(yaw))
		var right = Vector3(cos(yaw),0,-sin(yaw))
		var motion = right*ix-forward*iz
		if motion.length() > 1: motion = motion.normalized()
		if not pending_action.is_empty() and motion.length()>.1: cancel_action()
		var speed = 3.2
		speed *= 1.0-.17*farm.can_water/State.CAN_CAPACITY
		if farm.season() == 3 and not farm.snow_cleared: speed *= .78
		if not pending_action.is_empty(): speed = 0
		player.velocity.x = move_toward(player.velocity.x,motion.x*speed,delta*15)
		player.velocity.z = move_toward(player.velocity.z,motion.z*speed,delta*15)
		if not player.is_on_floor(): player.velocity.y -= 18*delta
		else: player.velocity.y = -.5
		player.move_and_slide()
		farm.tick(delta)
		tick_action(delta)
		if motion.length() > .1:
			var facing = atan2(-motion.x,-motion.z)
			avatar.rotation.y = lerp_angle(avatar.rotation.y,facing,1-exp(-10*delta))
		update_camera(delta)
		animate_character(delta,Vector2(player.velocity.x,player.velocity.z).length())
		autosave_time += delta
		if autosave_time > 5:
			save_progress()
			autosave_time = 0
	update_interface()

func animate_character(delta, speed):
	animation_time += delta*(6 if speed>.1 else 1.5)
	action_time = maxf(0,action_time-delta)
	var stride = clampf(speed/3.2,0,1)
	left_leg.rotation.x = sin(animation_time)*.39*stride
	right_leg.rotation.x = -sin(animation_time)*.39*stride
	left_arm.rotation.x = -sin(animation_time)*.19*stride+.06
	right_arm.rotation.x = sin(animation_time)*.25*stride
	avatar.position.y = .035+abs(sin(animation_time))*.025*stride
	torso.rotation.x = deg_to_rad(-7)-(sin((1-action_time)*PI)*.2 if action_time>0 else 0)
	if not pending_action.is_empty() or action_time>0: right_arm.rotation.x = .65
	watering_can.visible = farm.can_equipped
	watering_can.rotation.z = -.45 if not pending_action.is_empty() and pending_action.kind=="pour" else 0.0
	water_surface.position.y = -.14+.22*farm.can_water/State.CAN_CAPACITY
	water_surface.visible = farm.can_water>.01
	water_stream.global_position = watering_can.to_global(Vector3(.35,.07,0))
	water_stream.emitting = not pending_action.is_empty() and pending_action.kind=="pour"

func nearest_target():
	var found = {}
	var best = 2.35
	for t in targets:
		var area = t.get("area","outside")
		if area!="any" and area!=interiors.locate(player.position): continue
		var dist = Vector2(player.position.x-t.pos.x,player.position.z-t.pos.z).length()
		if dist < minf(best,t.get("range",2.35)):
			var q = PhysicsRayQueryParameters3D.create(player.position+Vector3(0,1.1,0),t.pos+Vector3(0,1.1,0),16)
			var hit = get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty() and hit.collider.get_meta("door_key","")!=t.get("door_key","not-a-door"): continue
			best = dist
			found = t
	return found

func interact(alternate = false):
	if paused: return
	if not pending_action.is_empty():
		farm.message = "Действие выполняется. Движение или Esc — прервать."
		return
	var t = nearest_target()
	if t.is_empty():
		farm.message = "Подойдите к грядке, двери дома, бане, саду или калитке."
		return
	if t.id=="door":
		interiors.toggle_door(t.door_key)
		save_progress()
		return
	if t.id=="well":
		if farm.can_water>=State.CAN_CAPACITY-.01:
			farm.message = "Лейка уже полная — 8 литров."
			return
		if farm.spend(2): begin_action("fill",(State.CAN_CAPACITY-farm.can_water)*.55+.8,t,"Набираем воду из колодца")
		return
	if t.id in ["sleep","meal","rest","stove","bath","shower"]:
		if t.id=="bath" and (farm.bath_used or farm.bath_temperature<55 or farm.bath_water<2):
			farm.use("bath")
			return
		if t.id=="shower" and (farm.shower_used or farm.bath_water<10):
			farm.use("shower")
			return
		begin_action(t.id,4.0 if t.id in ["bath","shower","rest"] else 2.5,t,{"sleep":"Ложимся спать","meal":"Обедаем","rest":"Отдыхаем","stove":"Растапливаем печь","bath":"Паримся","shower":"Принимаем душ"}[t.id])
		return
	if t.id in ["tree","flowers","tank"]:
		if t.id=="tree" and farm.tree_growth>=3 and farm.season() in [1,2]: pass
		else:
			begin_pour(t)
			return
	water_action = t.id in ["tree","flowers"]
	if t.id == "bed":
		var b = farm.beds[t.bed]
		if b.kind>=0 and b.growth<State.GROW_DAYS[b.kind] and b.weeds==0 and not (t.bed<8 and farm.season()==3):
			begin_pour(t)
			return
		farm.work(t.bed,selected)
	else: farm.use(t.id,alternate)
	action_time = .85
	var direction = t.pos-player.position
	if direction.length()>.3: avatar.rotation.y = atan2(-direction.x,-direction.z)
	refresh_season()
	refresh_plants()
	save_progress()
	update_interface()

func begin_action(kind, duration, target, title):
	pending_action = {"kind":kind,"duration":duration,"elapsed":0.0,"target":target,"title":title,"litres":0.0,"done":0.0,"start":player.position}
	farm.can_equipped = true if kind in ["fill","pour"] else farm.can_equipped
	if kind in ["sleep","meal","rest","bath","shower"]: farm.can_equipped = false
	player.velocity = Vector3.ZERO
	var direction = target.pos-player.position
	if direction.length()>.1: avatar.rotation.y = atan2(-direction.x,-direction.z)
	farm.message = title+"… Движение — прервать."

func begin_pour(t):
	var needed = farm.water_needed(t.id,t.bed)
	if needed<.01:
		farm.message = "Влаги достаточно или полив сейчас не нужен."
		return
	if farm.can_water<.01:
		farm.message = "Лейка пустая. Подойдите к колодцу и нажмите E."
		return
	if not farm.spend(3): return
	var amount = minf(farm.can_water,needed)
	begin_action("pour",amount/.9+.4,t,"Переливаем воду в бак" if t.id=="tank" else "Поливаем")
	pending_action.litres = amount

func tick_action(delta):
	if pending_action.is_empty(): return
	var a = pending_action
	if player.position.distance_to(a.start)>.4:
		cancel_action()
		return
	a.elapsed = minf(a.duration,a.elapsed+delta)
	var fraction = a.elapsed/a.duration
	if a.kind=="pour":
		var used = farm.pour(a.target.id,a.target.bed,maxf(0,a.litres*fraction-a.done))
		a.done += used
		if a.done>0 and a.done-used<.0001: refresh_plants()
	if a.kind=="fill":
		well_bucket.position.y = 1.1-sin(fraction*PI)*1.15+fraction*.7
		well_rope.position.y = (2.2+well_bucket.position.y)/2
		well_rope.mesh.height = maxf(.1,2.2-well_bucket.position.y)
		well_wheel.rotation.x += delta*4
	if a.elapsed<a.duration: return
	pending_action = {}
	match a.kind:
		"fill":
			var added = farm.fill_can()
			farm.message = "Набрано %.1f л. Лейка: %.1f / 8 л." % [added,farm.can_water]
		"pour": farm.message = "Вылито %.1f л. Осталось %.1f / 8 л. Влага сохранена." % [a.done,farm.can_water]
		"sleep":
			farm.sleep()
			fade_day()
		"meal": farm.use("house",true)
		"stove": farm.light_bath()
		_: farm.use(a.kind)
	well_bucket.position.y = 1.1
	well_rope.position.y = 1.65
	well_rope.mesh.height = 1.1
	refresh_season()
	refresh_plants()
	save_progress()

func cancel_action():
	if pending_action.is_empty(): return
	farm.message = "Действие прервано. Вода уже впиталась, потраченный объём не возвращается." if pending_action.kind=="pour" else "Действие прервано."
	pending_action = {}
	water_stream.emitting = false
	well_bucket.position.y = 1.1
	well_rope.position.y = 1.65
	well_rope.mesh.height = 1.1
	refresh_plants()
	save_progress()

func fade_day():
	var rect = ColorRect.new()
	rect.color = Color(0.06,.10,.08,.92)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(rect)
	var tween = create_tween()
	tween.tween_property(rect,"modulate:a",0.0,1.2)
	tween.tween_callback(rect.queue_free)

func _unhandled_input(event):
	if event is InputEventMouseMotion and not paused:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			yaw -= event.relative.x*.004
			pitch = clampf(pitch+event.relative.y*.003, .13, 1.1)
	if event is InputEventMouseButton and event.pressed and not paused:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: distance = maxf(3.2,distance-.6)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: distance = minf(11,distance+.6)
		if event.button_index == MOUSE_BUTTON_LEFT and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not event is InputEventKey or not event.pressed or event.echo: return
	match event.physical_keycode:
		KEY_ESCAPE:
			if not pending_action.is_empty():
				cancel_action()
				return
			if help_layer.visible: show_help(false)
			elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else: toggle_pause()
		KEY_F1: show_help(not help_layer.visible)
		KEY_F11: toggle_maximize()
		KEY_TAB:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		KEY_E: interact()
		KEY_R: interact(true)
		KEY_Q: farm.can_equipped = not farm.can_equipped; save_progress()
		KEY_1: selected = 0
		KEY_2: selected = 1
		KEY_3: selected = 2
	update_interface()

func refresh_season():
	var s = farm.season()
	seasonal_materials.ground.albedo_color = Color(["8f9e70","7f9461","a49a69","dbe4e0"][s])
	seasonal_materials.leaves.albedo_color = Color(["7b9b57","5f8150","ad8748","b4c6bf"][s])
	seasonal_materials.leaves_light.albedo_color = Color(["a2b67a","819957","d1aa5c","dae3da"][s])
	seasonal_materials.path.albedo_color = Color("e4e9e3" if s==3 and not farm.snow_cleared else "b9a98b")
	seasonal_materials.tufts.albedo_color = Color(["8eaa6b","819858","b4a577","e0e9e3"][s])
	seasonal_materials.house_roof.albedo_color = Color("e0e6df" if s==3 else "9d705e")
	seasonal_materials.bath_roof.albedo_color = Color("dbe5e1" if s==3 else "74806b")
	sun.light_color = Color("e4edf3" if s==3 else "fff1dd")
	sun.light_energy = .42 if farm.rain() else .70
	for canopy in get_tree().get_nodes_in_group("canopies"): canopy.visible = s!=3
	weather_particles.emitting = s==3 or farm.rain()
	var process = weather_particles.process_material as ParticleProcessMaterial
	process.initial_velocity_min = 1.3 if s==3 else 7
	process.initial_velocity_max = 2.0 if s==3 else 9
	process.scale_min = .018 if s!=3 else .03
	process.scale_max = .028 if s!=3 else .065
	process.gravity = Vector3(.1,-.4,0) if s==3 else Vector3(.1,-2,0)
	steam.emitting = farm.bath_temperature>45 and farm.bath_fuel>0

func clear_children(node):
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func refresh_plants():
	clear_children(crops_root)
	clear_children(flower_root)
	clear_children(apple_root)
	clear_children(snow_root)
	for i in range(12):
		var b = farm.beds[i]
		farm.normalize_bed(b)
		var pos = bed_positions[i]
		box(pos+Vector3(0,.265,0),Vector3(1.9,.025,2.1),mat("e0e8e1" if farm.season()==3 and i<8 else "584c38" if b.water else "7a6148"),crops_root)
		if b.kind < 0: continue
		for p in range(6):
			var base = pos+Vector3(-.48+(p%2)*.96,.29,-.68+int(p/2)*.67)
			var height = .16+float(b.growth)*.13
			cylinder(base+Vector3(0,height*.5,0),.025,height,mat("637347"),crops_root)
			for side in [-1,1]:
				var leaf = sphere(base+Vector3(.11*side,height*.75,0),Vector3(.19,.035,.10),mat("7c9a53"),crops_root)
				leaf.rotation_degrees.z = 24*side
			if b.growth >= State.GROW_DAYS[b.kind]:
				if b.kind == 0:
					sphere(base+Vector3(0,.05,.08),Vector3(.11,.06,.08),mat("c7a86c"),crops_root)
				elif b.kind == 1:
					sphere(base+Vector3(.07,height*.8,-.08),Vector3(.09,.09,.09),mat("c95b43"),crops_root)
					sphere(base+Vector3(-.08,height*.65,.08),Vector3(.08,.08,.08),mat("d5754a"),crops_root)
				else:
					capsule(base+Vector3(.08,height*.65,0),.045,.24,mat("66894b"),crops_root).rotation_degrees.z = 20
		if b.weeds>0:
			for p in range(3): cylinder(pos+Vector3(-.7+p*.6,.43,.84),.07,.3,mat("b9b06a"),crops_root,0)
	if farm.season()!=3:
		for i in range(18):
			var p = Vector3(-9.7+(i%9)*.54,.28,10.45+int(i/9)*.7)
			var h = .2+farm.flowers*.065
			cylinder(p+Vector3(0,h/2,0),.018,h,mat("6b8249"),flower_root)
			if farm.flowers>0:
				for j in range(5):
					var v = Vector3(cos(j*TAU/5)*.09,h,sin(j*TAU/5)*.09)
					sphere(p+v,Vector3(.08,.033,.08),mat("e9bb86" if i%2==0 else "d99a96"),flower_root)
				sphere(p+Vector3(0,h+.01,0),Vector3(.05,.035,.05),mat("e3c36d"),flower_root)
	if farm.tree_growth>=3 and farm.season() in [1,2]:
		for center in [Vector3(-10,0,4.4),Vector3(-9.1,0,8)]:
			for i in range(8): sphere(center+Vector3(sin(i*2.7)*1.1,3+float(i%3)*.4,cos(i*2.7)*1.1),Vector3(.12,.12,.12),mat("c3684d"),apple_root)
	if farm.season()==3 and not farm.snow_cleared:
		for i in range(8): sphere(Vector3(4.5+i*.6,.12,10.8+sin(i)*.35),Vector3(.52,.25,.5),mat("edf0e7"),snow_root)

func flat_style(color, radius = 16):
	var s = StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s

func ui_panel(pos, size_value, parent = null):
	var panel = Panel.new()
	(parent if parent != null else ui_root).add_child(panel)
	panel.position = pos
	panel.size = size_value
	ui_panels.append(panel)
	return panel

func ui_label(text, pos, size_value, font_size, parent = null, muted = false):
	var label = Label.new()
	(parent if parent != null else ui_root).add_child(label)
	label.text = text
	label.position = pos
	label.size = size_value
	label.add_theme_font_size_override("font_size",font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	label.set_meta("muted",muted)
	ui_labels.append(label)
	return label

func ui_button(text, pos, size_value, callback, parent = null):
	var b = Button.new()
	(parent if parent != null else ui_root).add_child(b)
	b.text = text
	b.position = pos
	b.size = size_value
	b.add_theme_font_size_override("font_size",15)
	b.pressed.connect(callback)
	ui_buttons.append(b)
	return b

func build_interface():
	var layer = CanvasLayer.new()
	add_child(layer)
	ui_root = Control.new()
	layer.add_child(ui_root)
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_bar = ui_panel(Vector2.ZERO,Vector2(1440,36))
	title_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title_bar.offset_bottom = 36
	title_bar.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.double_click: toggle_maximize()
			elif not was_maximized:
				dragging = event.pressed
				drag_offset = DisplayServer.mouse_get_position()-DisplayServer.window_get_position()
	)
	for i in range(3):
		var b = WindowDot.new()
		b.dot_color = Color(["ff5f57","febc2e","28c840"][i])
		b.glyph = ["×","−","⤢"][i]
		b.position = Vector2(10+i*29,4)
		b.size = Vector2(28,28)
		for state in ["normal","hover","pressed","focus"]: b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		title_bar.add_child(b)
		if i==0: b.pressed.connect(quit_game)
		elif i==1: b.pressed.connect(func(): save_progress(); DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED))
		else: b.pressed.connect(toggle_maximize)
	var title = ui_label("Симулятор пенсионера · 3D",Vector2(110,5),Vector2(1110,26),13,title_bar,true)
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_left = 110
	title.offset_right = -110
	title.offset_top = 5
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var info = ui_panel(Vector2(22,57),Vector2(382,139))
	ui_label("ТИХАЯ ЖИЗНЬ НА СВОЕЙ ЗЕМЛЕ",Vector2(18,13),Vector2(344,20),11,info,true)
	ui_label("Дедушка · 67 лет",Vector2(18,36),Vector2(340,32),24,info)
	day_label = ui_label("",Vector2(18,74),Vector2(348,24),14,info,true)
	energy_bar = ProgressBar.new()
	info.add_child(energy_bar)
	energy_bar.position = Vector2(18,112)
	energy_bar.size = Vector2(248,7)
	energy_bar.show_percentage = false
	energy_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for pair in [["background",Color("526255")],["fill",Color("a7b98b")]]:
		var style = flat_style(pair[1],4)
		style.content_margin_top = 0
		style.content_margin_bottom = 0
		energy_bar.add_theme_stylebox_override(pair[0],style)
	energy_bar.size = Vector2(248,7)
	energy_label = ui_label("",Vector2(281,100),Vector2(86,24),13,info)
	var water_panel = ui_panel(Vector2(22,207),Vector2(382,83))
	water_label = ui_label("",Vector2(16,9),Vector2(351,25),15,water_panel)
	water_bar = ProgressBar.new()
	water_panel.add_child(water_bar)
	water_bar.show_percentage = false
	water_bar.max_value = State.CAN_CAPACITY
	water_bar.step = .01
	water_bar.position = Vector2(16,45)
	for pair in [["background",Color("526255")],["fill",Color("70b7cb")]]:
		var style = flat_style(pair[1],4)
		style.content_margin_top = 0
		style.content_margin_bottom = 0
		water_bar.add_theme_stylebox_override(pair[0],style)
	water_bar.size = Vector2(232,7)
	ui_button("Лейка · Q",Vector2(263,35),Vector2(102,34),func(): farm.can_equipped=not farm.can_equipped; save_progress(),water_panel)
	var place_panel = ui_panel(Vector2(-190,57),Vector2(380,49))
	place_panel.anchor_left = .5
	place_panel.anchor_right = .5
	location_label = ui_label("",Vector2(12,10),Vector2(356,30),15,place_panel)
	location_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var seasons = ui_panel(Vector2(-258,57),Vector2(236,134))
	seasons.anchor_left = 1
	seasons.anchor_right = 1
	season_label = ui_label("",Vector2(17,12),Vector2(204,30),22,seasons)
	money_label = ui_label("",Vector2(17,48),Vector2(203,30),24,seasons)
	ui_button("Тема",Vector2(17,88),Vector2(83,32),func(): dark=not dark; apply_theme(); save_progress(),seasons)
	ui_button("Помощь",Vector2(109,88),Vector2(110,32),func(): show_help(true),seasons)
	var seed_panel = ui_panel(Vector2(22,-132),Vector2(426,108))
	seed_panel.anchor_top = 1
	seed_panel.anchor_bottom = 1
	ui_label("ЧТО ПОСАДИМ?",Vector2(15,9),Vector2(397,20),11,seed_panel,true)
	for i in range(3):
		var index = i
		seed_buttons.append(ui_button("",Vector2(12+i*136,34),Vector2(130,38),func(): selected=index; update_interface(),seed_panel))
	inventory_label = ui_label("",Vector2(15,77),Vector2(397,24),11,seed_panel,true)
	var action_panel = ui_panel(Vector2(-426,-132),Vector2(404,108))
	action_panel.anchor_left = 1
	action_panel.anchor_right = 1
	action_panel.anchor_top = 1
	action_panel.anchor_bottom = 1
	action_label = ui_label("",Vector2(16,12),Vector2(372,26),17,action_panel)
	status = ui_label("",Vector2(16,42),Vector2(372,56),13,action_panel,true)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var controls = ui_label("WASD · ходить     Мышь · камера     E · действие     Q · лейка     1–3 · семена     Esc · отменить / курсор     F1 · помощь",Vector2(22,-22),Vector2(1388,20),11,null,true)
	controls.anchor_top = 1
	controls.anchor_bottom = 1
	help_layer = Control.new()
	ui_root.add_child(help_layer)
	help_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var overlay = ColorRect.new()
	help_layer.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color(.05,.08,.07,.8)
	pause_panel = ui_panel(Vector2(-365,-312),Vector2(730,624),help_layer)
	pause_panel.anchor_left = .5
	pause_panel.anchor_right = .5
	pause_panel.anchor_top = .5
	pause_panel.anchor_bottom = .5
	ui_label("Своя дача. Свой ритм.",Vector2(32,25),Vector2(668,48),32,pause_panel)
	ui_label("Симулятор пенсионера · 3D · вид от третьего лица",Vector2(34,80),Vector2(666,28),16,pause_panel,true)
	var text = "WASD / стрелки — ходить; мышь — камера; колесо — масштаб.\nЩелчок по миру — захватить курсор; Esc / Tab — освободить.\nE — действие рядом, 1–3 — овощи, Q — взять / убрать лейку.\n\nЛейка вмещает 8 л и сначала пуста. У колодца E — набрать воду.\nНа грядке E — поливать. Вода уходит постепенно, влага остаётся.\nДвижение или Esc прерывает действие; вылитая вода не вернётся.\nТяжёлая лейка замедляет ходьбу. Пустая не поливает.\n\nУ двери E — открыть / закрыть. Внутри можно ходить по комнатам.\nСпальня: E у кровати — сон. Кухня: E у стола — обед, 20 ₽.\nВ зале и банной комнате отдыха можно присесть и восстановить силы.\nБаня: растопите печь за 30 ₽; парная нагревается около минуты.\nПариться можно от 55 °C. Душ тратит 10 л, парная — 2 л из бака.\nБак пополняется из лейки: подойдите к нему и нажмите E.\n\nКалитка: E — продать урожай, R — семена. Сон меняет день.\nЧетыре сезона по 7 дней. F1 — помощь, F11 — развернуть окно."
	ui_label(text,Vector2(34,124),Vector2(666,395),16,pause_panel)
	ui_button("На участок",Vector2(34,534),Vector2(432,47),func(): show_help(false); Input.mouse_mode=Input.MOUSE_MODE_CAPTURED,pause_panel)
	ui_button("Сохранить и выйти",Vector2(481,534),Vector2(215,47),quit_game,pause_panel)
	help_layer.visible = false

func apply_theme():
	var bg = Color(.10,.16,.135,.94) if dark else Color(.98,.97,.92,.95)
	var fg = Color("f1f0df") if dark else Color("2b4133")
	var muted = Color("b7c8b1") if dark else Color("67775e")
	for p in ui_panels: p.add_theme_stylebox_override("panel",flat_style(bg))
	for l in ui_labels: l.add_theme_color_override("font_color",muted if l.get_meta("muted") else fg)
	for b in ui_buttons:
		b.add_theme_stylebox_override("normal",flat_style(Color("354b3c") if dark else Color("e4e6d8"),10))
		b.add_theme_stylebox_override("hover",flat_style(Color("526c4e") if dark else Color("cdd8bc"),10))
		b.add_theme_stylebox_override("pressed",flat_style(Color("42664c"),10))
		var focused = flat_style(Color("52724f"),10)
		focused.border_color = Color("e4ce96")
		focused.set_border_width_all(2)
		b.add_theme_stylebox_override("focus",focused)
		b.add_theme_color_override("font_color",fg)
	update_interface()

func update_interface():
	if status == null or player == null: return
	day_label.text = "%s · День %d из 7 · %s" % [State.SEASONS[farm.season()],farm.season_day(),farm.weather()]
	energy_bar.value = farm.energy
	energy_label.text = "Силы  %d" % farm.energy
	water_label.text = "Лейка: %.1f / 8 л · %.1f кг%s" % [farm.can_water,.7+farm.can_water," · в руке" if farm.can_equipped else ""]
	water_bar.value = farm.can_water
	location_label.text = interiors.location_name(player.position)
	if interiors.locate(player.position)=="bath": location_label.text += " · %d °C · бак %.0f л" % [farm.bath_temperature,farm.bath_water]
	money_label.text = "%d ₽" % farm.money
	season_label.text = "%s · Год %d" % [State.SEASONS[farm.season()],farm.year()]
	inventory_label.text = "Корзина: %d / %d / %d овощей · %d яблок  |  Собрано: %d" % [farm.produce[0],farm.produce[1],farm.produce[2],farm.apples,farm.harvest]
	for i in range(3):
		seed_buttons[i].text = "%d · %s  %d" % [i+1,State.CROPS[i],farm.seeds[i]]
		seed_buttons[i].add_theme_font_size_override("font_size",12)
		seed_buttons[i].add_theme_stylebox_override("normal",flat_style(Color("4c7151") if i==selected else Color("354b3c") if dark else Color("e4e6d8"),10))
		seed_buttons[i].add_theme_color_override("font_color",Color("fff8e6") if i==selected or dark else Color("304732"))
	var target = nearest_target()
	focus_ring.visible = not target.is_empty() and not paused
	if target.is_empty(): action_label.text = "Исследуйте участок"
	else:
		focus_ring.position = target.pos+Vector3(0,.32,0)
		if target.id=="bed":
			var b = farm.beds[target.bed]
			farm.normalize_bed(b)
			if target.bed<8 and farm.season()==3: action_label.text = "Грядка замёрзла · пора в теплицу"
			elif b.kind<0: action_label.text = "E · Посадить: "+State.CROPS[selected]
			elif b.growth>=State.GROW_DAYS[b.kind]: action_label.text = "E · Собрать урожай"
			elif b.weeds>0: action_label.text = "E · Прополоть грядку"
			elif b.moisture<99.9: action_label.text = "E · Полить · Влажность %d %%" % b.moisture
			else: action_label.text = "Грядка полита · Влажность 100 %"
		elif target.id=="door": action_label.text = "E · Закрыть дверь" if interiors.doors[target.door_key].open else "E · Открыть дверь"
		else: action_label.text = target.hint
	if not pending_action.is_empty(): action_label.text = "%s · %d %%" % [pending_action.title,100*pending_action.elapsed/pending_action.duration]
	status.text = farm.message

func show_help(value):
	help_layer.visible = value
	paused = value
	player.velocity = Vector3.ZERO
	if value:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		water_stream.emitting = false

func toggle_pause(): show_help(not paused)

func toggle_maximize():
	if not was_maximized:
		restore_rect = Rect2i(DisplayServer.window_get_position(),DisplayServer.window_get_size())
		var work = DisplayServer.screen_get_usable_rect()
		DisplayServer.window_set_position(work.position)
		DisplayServer.window_set_size(work.size)
	else:
		DisplayServer.window_set_size(restore_rect.size)
		DisplayServer.window_set_position(restore_rect.position)
	was_maximized = not was_maximized
	save_progress()

func _input(event):
	if test_mode: return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if not event.pressed:
			dragging = false
			resizing = false
		elif Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED and not was_maximized:
			var mouse = DisplayServer.mouse_get_position()-DisplayServer.window_get_position()
			var size_value = DisplayServer.window_get_size()
			resize_edge = Vector2i(-1 if mouse.x<6 else 1 if mouse.x>size_value.x-6 else 0,-1 if mouse.y<6 else 1 if mouse.y>size_value.y-6 else 0)
			if resize_edge!=Vector2i.ZERO:
				resizing = true
				resize_start_mouse = DisplayServer.mouse_get_position()
				resize_start_rect = Rect2i(DisplayServer.window_get_position(),size_value)
				get_viewport().set_input_as_handled()

func _process(_delta):
	if dragging and not resizing and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): DisplayServer.window_set_position(DisplayServer.mouse_get_position()-drag_offset)
	if resizing and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		var movement = DisplayServer.mouse_get_position()-resize_start_mouse
		var origin = resize_start_rect.position
		var size_value = resize_start_rect.size
		if resize_edge.x!=0:
			size_value.x = maxi(1000,resize_start_rect.size.x+movement.x*resize_edge.x)
			if resize_edge.x<0: origin.x += resize_start_rect.size.x-size_value.x
		if resize_edge.y!=0:
			size_value.y = maxi(650,resize_start_rect.size.y+movement.y*resize_edge.y)
			if resize_edge.y<0: origin.y += resize_start_rect.size.y-size_value.y
		DisplayServer.window_set_size(size_value)
		DisplayServer.window_set_position(origin)

func load_progress(source_override = ""):
	var source = source_override if not source_override.is_empty() else SAVE if FileAccess.file_exists(SAVE) else "user://save-3d.json"
	if FileAccess.file_exists(source):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(source))
		if parsed is Dictionary and farm.restore(parsed.get("farm",{})):
			if parsed.get("version",2)<3:
				var backup = ProjectSettings.globalize_path(source)+".v2-backup.json"
				if not FileAccess.file_exists(backup) and DirAccess.copy_absolute(ProjectSettings.globalize_path(source),backup)!=OK: set_meta("save_blocked",true)
			loaded_save = true
			dark = bool(parsed.get("dark",true))
			yaw = float(parsed.get("yaw",0))
			pitch = clampf(float(parsed.get("pitch",.39)),.13,1.1)
			distance = clampf(float(parsed.get("distance",7.3)),3.2,11)
			var pos = parsed.get("position",[0,9.3])
			if pos is Array and pos.size()==2: set_meta("saved_position",pos)
			set_meta("saved_doors",parsed.get("doors",{}))
			var size_value = parsed.get("window_size",[1440,900])
			if size_value is Array and size_value.size()==2:
				var usable = DisplayServer.screen_get_usable_rect()
				DisplayServer.window_set_size(Vector2i(clampi(int(size_value[0]),mini(1000,usable.size.x),usable.size.x),clampi(int(size_value[1]),mini(650,usable.size.y),usable.size.y)))
			if parsed.get("maximized",false): call_deferred("toggle_maximize")
		else:
			var backup = ProjectSettings.globalize_path(source)+".backup-"+str(Time.get_unix_time_from_system())
			var err = DirAccess.copy_absolute(ProjectSettings.globalize_path(source),backup)
			if err!=OK: set_meta("save_blocked",true)
			farm.message = "Сохранение не прочитано. Исходный файл сохранён отдельно."
	else:
		var legacy_path = OS.get_environment("LOCALAPPDATA").path_join("PensionerSimulator/save.json")
		if FileAccess.file_exists(legacy_path):
			var old = JSON.parse_string(FileAccess.get_file_as_string(legacy_path))
			if old is Dictionary and farm.import_legacy(old):
				loaded_save = true
				dark = old.get("Dark",true)
				farm.message = "Прогресс из 2D-версии перенесён. Добро пожаловать в 3D!"

func save_progress():
	if test_mode or has_meta("save_blocked"): return
	var current_size = DisplayServer.window_get_size()
	if not was_maximized and DisplayServer.window_get_mode()!=DisplayServer.WINDOW_MODE_MINIMIZED: saved_window_size = current_size
	elif was_maximized: saved_window_size = restore_rect.size
	var d = {"version":3,"farm":farm.data(),"doors":interiors.door_data(),"dark":dark,"position":[player.position.x,player.position.z],"yaw":yaw,"pitch":pitch,"distance":distance,"window_size":[saved_window_size.x,saved_window_size.y],"maximized":was_maximized}
	if not write_save_file(SAVE,d): farm.message = "Не удалось сохранить прогресс; проверьте папку сохранений."

func write_save_file(path, d):
	var file = FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(d,"\t"))
	file.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))==OK

func quit_game():
	save_progress()
	get_tree().quit()

func validate_spawn():
	await get_tree().physics_frame
	var q = PhysicsShapeQueryParameters3D.new()
	var capsule_shape = CapsuleShape3D.new()
	capsule_shape.radius = .29
	capsule_shape.height = 1.7
	q.shape = capsule_shape
	q.transform = Transform3D(Basis.IDENTITY,player.position+Vector3(0,.96,0))
	q.collision_mask = 25
	q.exclude = [player.get_rid()]
	if not get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():
		var zone = interiors.locate(player.position)
		player.position = Vector3(-7.3,.1,-2.8) if zone=="house" else Vector3(9,.1,-3.3) if zone=="bath" else Vector3(0,.1,9.3)
		farm.message = "Планировка обновлена. Дедушка перемещён на свободную дорожку; прогресс сохранён."
	update_camera(1,true)

func check(value, title):
	if not value: test_errors.append(title)
	return value

func output_directory():
	var args = OS.get_cmdline_user_args()
	var index = args.find("--output")
	var path = args[index+1] if index>=0 and index+1<args.size() else OS.get_executable_path().get_base_dir().path_join("test-results")
	DirAccess.make_dir_recursive_absolute(path)
	return path

func run_runtime_checks():
	var suite = preload("res://checks.gd").new()
	var report = await suite.run(self)
	test_errors = report.failures
	var file = FileAccess.open(output_directory().path_join("checks-3d.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(report,"\t"))
	file.close()
	print("PENSIONER_3D_TESTS: ",report.passed," / ",report.checks," Failures: ",test_errors)
	if not smoke_mode: get_tree().quit(0 if test_errors.is_empty() else 1)

func screenshot(path):
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image = get_viewport().get_texture().get_image()
	image.save_png(path)

func run_smoke():
	await run_runtime_checks()
	var output = output_directory()
	farm = State.new()
	for key in interiors.doors: interiors.set_door(key,false)
	action_time = 0
	water_action = false
	animate_character(0,0)
	player.position = Vector3(0,.1,8.7)
	avatar.rotation.y = 0
	yaw = -.30
	pitch = .39
	distance = 7.3
	show_help(false)
	for s in range(4):
		farm.day = 1+s*7
		farm.flowers = 0 if s==3 else 4
		farm.tree_growth = 3 if s in [1,2] else 0
		for i in range(12):
			farm.beds[i] = farm.empty_bed() if s==3 and i<8 else {"kind":i%3,"growth":State.GROW_DAYS[i%3],"water":i%2==0,"weeds":0}
		refresh_season()
		refresh_plants()
		update_camera(1,true)
		for theme in range(2):
			dark = theme==1
			apply_theme()
			await get_tree().create_timer(.25).timeout
			await screenshot(output.path_join("season-%d-theme-%d.png" % [s,theme]))
	farm.day = 8
	farm.flowers = 4
	for i in range(12): farm.beds[i] = {"kind":i%3,"growth":State.GROW_DAYS[i%3],"water":true,"weeds":0}
	refresh_season()
	refresh_plants()
	yaw = PI
	pitch = .16
	distance = 3.2
	update_camera(1,true)
	await screenshot(output.path_join("grandfather-front.png"))
	yaw = -.4
	pitch = .92
	distance = 11
	player.position = Vector3(0,.1,3)
	update_camera(1,true)
	await screenshot(output.path_join("plot-overview.png"))
	var views = [
		["house","hall",Vector2(0,2.7),-.9],
		["house","kitchen",Vector2(-1.6,2.4),1.1],
		["house","living",Vector2(-1.7,-1.9),1.1],
		["house","bedroom",Vector2(1.7,-2.1),-.9],
		["house","bathroom",Vector2(1.65,.6),-1.0],
		["house","toilet",Vector2(4.5,.9),0.0],
		["bath","rest-room",Vector2(.7,2.5),1.0],
		["bath","shower",Vector2(-2.8,-1.7),0.0],
		["bath","steam-room",Vector2(1.5,-.4),-.7]
	]
	for view in views:
		player.position = interiors.buildings[view[0]].root.position+Vector3(view[2].x,.1,view[2].y)
		yaw = view[3]
		pitch = .7
		distance = 4.2
		await get_tree().physics_frame
		update_camera(1,true)
		update_interface()
		await screenshot(output.path_join("interior-"+view[1]+".png"))
	player.position = Vector3(2,.1,-6.45)
	farm.can_water = 8
	farm.can_equipped = true
	yaw = 0
	pitch = .39
	distance = 5.5
	update_camera(1,true)
	animate_character(0,0)
	await screenshot(output.path_join("well-full-can.png"))
	player.position = Vector3(-6.5,.1,.2)
	farm.beds[0].growth = 0
	farm.beds[0].moisture = 25
	farm.beds[0].water = false
	begin_pour({"id":"bed","bed":0,"pos":bed_positions[0]})
	tick_action(1)
	animate_character(.1,0)
	update_camera(1,true)
	update_interface()
	await get_tree().create_timer(.25).timeout
	await screenshot(output.path_join("watering-in-progress.png"))
	cancel_action()
	show_help(true)
	await screenshot(output.path_join("help.png"))
	show_help(false)
	DisplayServer.window_set_size(Vector2i(1000,650))
	await get_tree().create_timer(.3).timeout
	await screenshot(output.path_join("small-window.png"))
	var f = FileAccess.open(output.path_join("smoke-finished.json"),FileAccess.WRITE)
	f.store_string(JSON.stringify({"success":test_errors.is_empty(),"screenshots":23,"failures":test_errors}))
	f.close()
	get_tree().quit(0 if test_errors.is_empty() else 1)
