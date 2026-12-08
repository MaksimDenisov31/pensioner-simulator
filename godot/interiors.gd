extends RefCounted

var g
var buildings = {}
var doors = {}
var zone = "outside"
var faded = {}
var fade_materials = {}
var lights = []

func _init(game): g = game

func wall(n, pos, size, material):
	return g.box(pos,size,material,n,true,16)

func target(id, local, title, hint, building, extra = {}):
	var t = {"id":id,"pos":buildings[building].root.position+local,"title":title,"hint":hint,"bed":-1,"area":building,"range":1.8}
	t.merge(extra,true)
	g.targets.append(t)

func label(text, pos, n):
	var l = Label3D.new()
	l.text = text
	l.position = pos
	l.font_size = 40
	l.pixel_size = .004
	l.modulate = Color("fff3d4")
	l.outline_size = 5
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	n.add_child(l)
	return l

func room(building, name, rect, tint):
	var b = buildings[building]
	b.rooms.append({"name":name,"rect":rect})
	g.box(Vector3(rect.get_center().x,.056,rect.get_center().y),Vector3(rect.size.x,.02,rect.size.y),g.mat(tint),b.root)
	label(name,Vector3(rect.get_center().x,2.5,rect.get_center().y),b.room_labels)

func shell(id, pos, width, depth, is_bath):
	var n = g.group(pos)
	var cover = g.group(Vector3.ZERO,n)
	var b = {"root":n,"cover":cover,"width":width,"depth":depth,"rooms":[],"room_labels":g.group(Vector3.ZERO,n),"roof_bodies":[]}
	buildings[id] = b
	var plaster = g.mat("cbbd9e" if is_bath else "dfd4b8")
	var wood = g.mat("a88c62" if is_bath else "ceb382")
	g.box(Vector3(0,-.045,0),Vector3(width+.3,.2,depth+.3),g.mat("8a8c7d"),n)
	# Full-height walls have an actual opening at the front door.
	wall(n,Vector3(-width/2,1.5,0),Vector3(.22,3,depth),plaster)
	wall(n,Vector3(width/2,1.5,0),Vector3(.22,3,depth),plaster)
	wall(n,Vector3(0,1.5,-depth/2),Vector3(width,3,.22),plaster)
	for side in [-1,1]:
		var span = (width-1.6)/2
		wall(n,Vector3(side*(.8+span/2),1.5,depth/2),Vector3(span,3,.22),wood)
	wall(n,Vector3(0,2.75,depth/2),Vector3(1.6,.5,.22),wood)
	var roof_mat = g.seasonal("bath_roof" if is_bath else "house_roof","74806b" if is_bath else "9d705e")
	var w = width/2+.5
	var z = depth/2+.5
	var y = 3.04
	var peak = 5.0
	var roof = g.triangles([Vector3(-w,y,-z),Vector3(-w,y,z),Vector3(0,peak,z),Vector3(-w,y,-z),Vector3(0,peak,z),Vector3(0,peak,-z),Vector3(0,peak,-z),Vector3(0,peak,z),Vector3(w,y,z),Vector3(0,peak,-z),Vector3(w,y,z),Vector3(w,y,-z)],roof_mat,cover)
	roof.create_convex_collision()
	for child in roof.get_children():
		if child is StaticBody3D: b.roof_bodies.append(child)
	g.triangles([Vector3(-width/2,y,depth/2),Vector3(width/2,y,depth/2),Vector3(0,peak-.1,depth/2),Vector3(width/2,y,-depth/2),Vector3(-width/2,y,-depth/2),Vector3(0,peak-.1,-depth/2)],wood,cover)
	g.box(Vector3(0,3.0,0),Vector3(width,.10,depth),g.mat("eee1c3"),cover)
	g.box(Vector3(width*.28,4.6,-1.7),Vector3(.6,2,.6),g.mat("907d69"),cover)
	g.box(Vector3(width*.28,5.63,-1.7),Vector3(.78,.12,.78),g.mat("695d50"),cover)
	for side in [-1,1]:
		window(n,Vector3(side*(width*.31),1.75,depth/2+.14),false)
		window(n,Vector3(side*(width/2-.14),1.75,-depth*.25),true)
	for i in range(12):
		for side in [-1,1]:
			var span = (width-1.65)/2
			g.box(Vector3(side*(.825+span/2),.2+i*.24,depth/2+.125),Vector3(span,.025,.02),g.mat("ac9470"),n)
	door(id+"_front",id,Vector3(-.8,0,depth/2),1.6,false)
	g.sign_board("БАНЯ" if is_bath else "ДОМ",pos+Vector3(-width/2+.9,1.2,depth/2+1),1.6)
	for offset in [-2.7,2.7]:
		var light = OmniLight3D.new()
		light.position = Vector3(offset if not is_bath else offset*.55,2.65,0)
		light.light_color = Color("ffdfaa")
		light.light_energy = .8
		light.omni_range = 8
		light.shadow_enabled = false
		n.add_child(light)
		lights.append({"light":light,"zone":id})
		g.sphere(light.position,Vector3(.18,.08,.18),g.mat("e4d8ac"),cover)
	return n

func window(n, pos, side):
	var root = g.group(pos,n)
	if side: root.rotation.y = PI/2
	g.box(Vector3.ZERO,Vector3(1.4,1.4,.08),g.mat("ece2c6"),root)
	for sign_value in [-1,1]:
		g.box(Vector3(0,0,.052*sign_value),Vector3(1.2,1.2,.03),g.mat("86a4aa",.25),root)
		g.box(Vector3(0,0,.075*sign_value),Vector3(.055,1.25,.04),g.mat("ebe0c2"),root)
		g.box(Vector3(0,0,.075*sign_value),Vector3(1.25,.055,.04),g.mat("ebe0c2"),root)
		g.box(Vector3(0,-.76,.12*sign_value),Vector3(1.6,.10,.35),g.mat("c9b895"),root)

func door(key, building, hinge, width, side, color = "82684d"):
	var n = buildings[building].root
	var pivot = g.group(hinge,n)
	var leaf = g.box(Vector3(width/2,1.2,0),Vector3(width-.04,2.4,.09),g.mat(color),pivot,true,16)
	for body in leaf.get_children(): body.set_meta("door_key",key)
	for z in [-.09,.09]:
		g.sphere(Vector3(width-.18,1.12,z),Vector3(.045,.045,.045),g.mat("cbb475",.35),pivot)
	var base_angle = PI/2 if side else 0.0
	pivot.rotation.y = base_angle
	var center = hinge+Vector3(0,0,-width/2) if side else hinge+Vector3(width/2,0,0)
	doors[key] = {"pivot":pivot,"open":false,"base":base_angle,"swing":-1 if side else 1,"zone":building,"center":n.position+center}
	target("door",center,"Дверь","E · Открыть дверь",building,{"area":"any","door_key":key,"range":1.9})

func toggle_door(key):
	var d = doors[key]
	var p = g.player.position
	if d.open and Vector2(p.x-d.center.x,p.z-d.center.z).length()<.7:
		g.farm.message = "Отойдите от проёма, чтобы закрыть дверь."
		return
	d.open = not d.open
	g.farm.message = "Дверь открывается. Проходите." if d.open else "Дверь закрыта."

func set_door(key, opened):
	doors[key].open = opened
	doors[key].pivot.rotation.y = doors[key].base+(deg_to_rad(100)*doors[key].swing if opened else 0)

func door_data():
	var data = {}
	for key in doors: data[key] = doors[key].open
	return data

func restore_doors(data):
	if not data is Dictionary: return
	for key in data:
		if doors.has(key): set_door(key,bool(data[key]))

func table(n, pos, size_value):
	g.box(pos+Vector3(0,.78,0),Vector3(size_value.x,.12,size_value.y),g.mat("997951"),n,true)
	for x in [-1,1]:
		for z in [-1,1]: g.box(pos+Vector3(x*(size_value.x/2-.12),.4,z*(size_value.y/2-.12)),Vector3(.09,.8,.09),g.mat("816548"),n)
	for x in [-.22,.22]:
		g.cylinder(pos+Vector3(x,.86,0),.10,.025,g.mat("e5ddc8"),n)
		g.cylinder(pos+Vector3(x,.92,.16),.055,.12,g.mat("d9d4c2"),n)

func chair(n, pos, angle = 0):
	var c = g.group(pos,n)
	c.rotation.y = angle
	g.box(Vector3(0,.48,0),Vector3(.55,.12,.55),g.mat("ab8c5e"),c,true)
	g.box(Vector3(0,.85,.25),Vector3(.55,.64,.08),g.mat("ab8c5e"),c,true)
	for x in [-.2,.2]:
		for z in [-.2,.2]: g.box(Vector3(x,.22,z),Vector3(.06,.45,.06),g.mat("7c654a"),c)

func sofa(n, pos, color = "7e9789"):
	g.box(pos+Vector3(0,.39,0),Vector3(2.7,.55,.95),g.mat(color),n,true)
	g.box(pos+Vector3(0,.91,-.45),Vector3(2.7,.65,.24),g.mat(color),n,true)
	for x in [-1.25,1.25]: g.box(pos+Vector3(x,.69,0),Vector3(.21,.5,1.0),g.mat(color),n)
	for x in [-.78,0,.78]: g.box(pos+Vector3(x,.7,-.12),Vector3(.7,.14,.60),g.mat("b0bba6"),n)

func cabinet(n, pos, width, height, depth, color = "a78d65"):
	g.box(pos+Vector3(0,height/2,0),Vector3(width,height,depth),g.mat(color),n,true)
	for side in [-1,1]:
		g.box(pos+Vector3(side*width*.25,height*.52,depth/2+.015),Vector3(width*.46,height*.9,.025),g.mat(color),n)
		g.box(pos+Vector3(side*.07,height*.52,depth/2+.05),Vector3(.025,.16,.03),g.mat("d9c39a",.4),n)

func tub(n, pos):
	g.box(pos+Vector3(0,.35,0),Vector3(.85,.65,1.75),g.mat("e5e9e1"),n,true)
	g.box(pos+Vector3(0,.69,0),Vector3(.64,.025,1.47),g.mat("91afad",.3),n)
	for side in [-1,1]: g.box(pos+Vector3(side*.38,.7,0),Vector3(.1,.14,1.75),g.mat("f2f1e7"),n)
	g.beam(pos+Vector3(.27,.75,-.7),pos+Vector3(.27,1,-.7),.025,g.mat("acb8b2",.25),n)
	g.beam(pos+Vector3(.27,1,-.7),pos+Vector3(.08,1,-.7),.025,g.mat("acb8b2",.25),n)

func basin(n, pos):
	g.box(pos+Vector3(0,.75,0),Vector3(.65,.2,.48),g.mat("e6e5d8"),n,true)
	g.sphere(pos+Vector3(0,.86,0),Vector3(.24,.018,.16),g.mat("8dafa9"),n)
	g.beam(pos+Vector3(0,.86,-.15),pos+Vector3(0,1.12,-.15),.022,g.mat("b3c1b6",.3),n)
	g.beam(pos+Vector3(0,1.12,-.15),pos+Vector3(0,1.12,.03),.022,g.mat("b3c1b6",.3),n)
	g.box(pos+Vector3(0,1.58,-.2),Vector3(.65,.7,.035),g.mat("a0b7b7",.2),n)

func build_house(pos):
	var n = shell("house",pos,11.6,9.0,false)
	var partition = g.mat("d8cdb2")
	room("house","Зал",Rect2(-5.65,-4.35,4.6,4.8),"a79775")
	room("house","Кухня",Rect2(-5.65,.6,4.6,3.75),"b6af95")
	room("house","Спальня",Rect2(1.05,-4.35,4.6,3.65),"b6a48b")
	room("house","Ванная",Rect2(1.05,-.5,2.1,2.15),"a3bab4")
	room("house","Туалет",Rect2(3.35,-.5,2.3,2.15),"b1bdb5")
	room("house","Прихожая",Rect2(-.85,1.9,6.5,2.45),"bdaa88")
	for span in [[-4.4,-2.6],[-1.3,1.9],[3.2,4.4]]: wall(n,Vector3(-.95,1.45,(span[0]+span[1])/2),Vector3(.16,2.9,span[1]-span[0]),partition)
	for span in [[-4.4,-2.7],[-1.4,-.05],[1.25,1.8]]: wall(n,Vector3(.95,1.45,(span[0]+span[1])/2),Vector3(.16,2.9,span[1]-span[0]),partition)
	wall(n,Vector3(-3.3,1.45,.5),Vector3(4.6,2.9,.16),partition)
	wall(n,Vector3(3.3,1.45,-.6),Vector3(4.6,2.9,.16),partition)
	wall(n,Vector3(3.25,1.45,.58),Vector3(.16,2.9,2.35),partition)
	wall(n,Vector3(2.1,1.45,1.75),Vector3(2.3,2.9,.16),partition)
	wall(n,Vector3(3.6,1.45,1.75),Vector3(.7,2.9,.16),partition)
	wall(n,Vector3(5.45,1.45,1.75),Vector3(.5,2.9,.16),partition)
	door("house_bathroom","house",Vector3(.95,0,1.25),1.3,true,"b3a78a")
	door("house_toilet","house",Vector3(3.95,0,1.75),1.25,false,"b3a78a")
	# Hall: storage, coat hooks, shoe rack and a mirror.
	cabinet(n,Vector3(4.9,0,3.9),1.4,2.4,.6)
	g.box(Vector3(2.8,.22,4),Vector3(1.1,.4,.5),g.mat("947a54"),n,true)
	for x in [2.4,2.8,3.2]:
		g.sphere(Vector3(x,1.7,4.32),Vector3(.04,.04,.06),g.mat("594e40"),n)
		g.box(Vector3(x,1.3,4.28),Vector3(.28,.65,.09),g.mat("788b7d"),n)
	g.box(Vector3(1.5,1.45,4.32),Vector3(.65,1.35,.04),g.mat("b3c6c1",.2),n)
	# Bedroom: a bed, pillows, blanket, bedside table, lamp and wardrobe.
	var bed = Vector3(3.65,0,-2.9)
	g.box(bed+Vector3(0,.25,0),Vector3(1.8,.45,2.15),g.mat("8e7351"),n,true)
	g.box(bed+Vector3(0,.54,0),Vector3(1.85,.22,2.12),g.mat("e4dfcd"),n)
	g.box(bed+Vector3(0,.68,.28),Vector3(1.83,.08,1.45),g.mat("82948c"),n)
	g.box(bed+Vector3(0,.8,-1.05),Vector3(1.95,1.25,.12),g.mat("8e7351"),n)
	for x in [-.45,.45]: g.box(bed+Vector3(x,.72,-.65),Vector3(.7,.15,.45),g.mat("f0eadc"),n)
	cabinet(n,Vector3(2.3,0,-3.65),.55,.65,.55)
	g.cylinder(Vector3(2.3,.85,-3.65),.04,.4,g.mat("b7aa8b"),n)
	g.cylinder(Vector3(2.3,1.1,-3.65),.18,.27,g.mat("dfcfaa"),n,.12)
	cabinet(n,Vector3(5.12,0,-3.9),.85,2.4,.7)
	target("sleep",Vector3(2.1,0,-2.7),"Кровать","E · Спать до завтра","house")
	# Living room: sofa, coffee table, TV, bookcase and a rug.
	sofa(n,Vector3(-3.9,0,-3.3))
	g.box(Vector3(-3.8,.075,-1.8),Vector3(3.1,.025,2.3),g.mat("7b927f"),n)
	table(n,Vector3(-3.8,0,-1.75),Vector2(1.2,.7))
	cabinet(n,Vector3(-4,0,.13),2.1,.65,.45)
	g.box(Vector3(-4,1.15,.06),Vector3(1.7,.95,.08),g.mat("333c39"),n)
	g.box(Vector3(-4,1.15,.115),Vector3(1.53,.8,.01),g.mat("637a79"),n)
	cabinet(n,Vector3(-5.15,0,-3.7),.75,2.2,.45)
	for i in range(9): g.box(Vector3(-5.4+i*.06,1.48,-3.45),Vector3(.05,.4-(i%3)*.035,.13),g.mat(["8f6755","728371","b2a079"][i%3]),n)
	target("rest",Vector3(-2.2,0,-3),"Диван","E · Присесть и отдохнуть","house")
	# Kitchen: fridge, cabinets, sink, hob, oven and a dining table.
	cabinet(n,Vector3(-5.15,0,1.05),.82,1.95,.72,"d4d8c9")
	for z in [2.0,2.8,3.6]:
		cabinet(n,Vector3(-5.15,0,z),.85,.85,.75,"b3a27c")
		g.box(Vector3(-5.15,.91,z),Vector3(.9,.08,.78),g.mat("9b9f8c"),n)
	basin(n,Vector3(-5.15,.1,2.0))
	for x in [-.2,.2]:
		for z in [-.2,.2]: g.cylinder(Vector3(-5.15+x,.97,2.8+z),.12,.012,g.mat("454e46"),n)
	g.box(Vector3(-4.70,.47,2.8),Vector3(.025,.45,.55),g.mat("586c6a"),n)
	table(n,Vector3(-2.7,0,3),Vector2(1.25,1.15))
	chair(n,Vector3(-2.7,0,3.95))
	chair(n,Vector3(-2.7,0,2.05),PI)
	target("meal",Vector3(-1.75,0,3.6),"Обеденный стол","E · Пообедать, 20 ₽","house")
	tub(n,Vector3(2.65,0,.5))
	basin(n,Vector3(1.6,0,-.3))
	# Separate toilet, cistern, paper roll and a small basin.
	g.cylinder(Vector3(4.5,.30,-.03),.23,.5,g.mat("e9e9dc"),n)
	g.sphere(Vector3(4.5,.52,.06),Vector3(.3,.06,.36),g.mat("f2eee0"),n)
	g.box(Vector3(4.5,.8,-.25),Vector3(.6,.65,.22),g.mat("e3e5da"),n,true)
	g.cylinder(Vector3(5.35,.65,.35),.08,.15,g.mat("ece8d6"),n).rotation.z = PI/2
	basin(n,Vector3(5.15,0,1.3))

func build_bath(pos):
	var n = shell("bath",pos,7.2,8.0,true)
	var wood = g.mat("b9a17c")
	room("bath","Комната отдыха",Rect2(-3.4,.85,6.8,2.95),"aa9873")
	room("bath","Душевая",Rect2(-3.4,-3.8,3.25,4.45),"a3b5ac")
	room("bath","Парная",Rect2(.15,-3.8,3.25,4.45),"b29972")
	for span in [[-3.5,-2.8],[-1.5,1.35],[2.65,3.5]]: wall(n,Vector3((span[0]+span[1])/2,1.45,.75),Vector3(span[1]-span[0],2.9,.16),wood)
	wall(n,Vector3(0,1.45,-1.6),Vector3(.16,2.9,4.7),wood)
	door("bath_shower","bath",Vector3(-2.8,0,.75),1.3,false,"b3aa8b")
	door("bath_steam","bath",Vector3(1.35,0,.75),1.3,false,"ac9270")
	table(n,Vector3(-1.9,0,2.5),Vector2(1.5,1.1))
	chair(n,Vector3(-1.9,0,3.4))
	chair(n,Vector3(-.7,0,2.5),PI/2)
	cabinet(n,Vector3(2.6,0,3.5),1.5,1.9,.5)
	g.box(Vector3(3.15,.45,2.2),Vector3(.58,.18,1.65),g.mat("9e855b"),n,true)
	target("rest",Vector3(.9,0,2.5),"Комната отдыха","E · Отдохнуть за столом","bath")
	# Shower tray, translucent screen, mixer and shower head.
	g.box(Vector3(-2.6,.07,-2.9),Vector3(1.3,.08,1.5),g.mat("d9e1d7"),n)
	var glass = StandardMaterial3D.new()
	glass.albedo_color = Color(.65,.82,.8,.23)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	g.box(Vector3(-1.95,1.15,-3),Vector3(.035,2.2,1.55),glass,n)
	g.beam(Vector3(-2.85,1.1,-3.75),Vector3(-2.85,2.15,-3.75),.03,g.mat("a7b6ac",.3),n)
	g.beam(Vector3(-2.85,2.15,-3.75),Vector3(-2.85,2.15,-3.35),.035,g.mat("a7b6ac",.3),n)
	g.cylinder(Vector3(-2.85,2.12,-3.35),.13,.05,g.mat("c5ccc1",.25),n)
	basin(n,Vector3(-2.9,0,-.1))
	var tank = g.cylinder(Vector3(-.65,.9,-2.9),.43,1.6,g.mat("9aa79d",.45),n)
	g.box(Vector3(-.65,.4,-2.45),Vector3(.08,.6,.04),g.mat("82b8bd"),n)
	target("shower",Vector3(-2.8,0,-1.7),"Душ","E · Принять душ, 10 л из бака","bath")
	target("tank",Vector3(-.7,0,-1.8),"Бак для воды","E · Перелить воду из лейки в бак","bath")
	# Steam room has two-level benches, a hot stove, stones and a thermometer.
	for y in [.43,.85]:
		g.box(Vector3(2.65,y,-2.0),Vector3(1.25,.15,3.4),g.mat("c5ac7e"),n,true)
		for z in [-3.4,-.6]: g.box(Vector3(2.65,y/2,z),Vector3(.15,y, .15),wood,n)
	g.box(Vector3(.8,.65,-3.0),Vector3(.85,1.2,.9),g.mat("4f5751"),n,true)
	g.box(Vector3(.8,.57,-2.53),Vector3(.6,.55,.04),g.mat("8f6c43"),n)
	for i in range(7): g.sphere(Vector3(.5+(i%3)*.24,1.35,-3.2+int(i/3)*.22),Vector3(.15,.12,.15),g.mat("929384"),n)
	g.box(Vector3(3.4,1.65,-.7),Vector3(.06,.7,.2),g.mat("e1cf9f"),n)
	target("stove",Vector3(.85,0,-1.9),"Печь","E · Растопить печь, 30 ₽","bath")
	target("bath",Vector3(1.65,0,-.5),"Полок в парной","E · Попариться, от 55 °C и 2 л воды","bath")
	g.steam = g.make_particles(pos+Vector3(2,5.8,-1.7),false,true)

func locate(point):
	for id in buildings:
		var b = buildings[id]
		var p = point-b.root.position
		if abs(p.x)<b.width/2-.05 and abs(p.z)<b.depth/2-.05: return id
	return "outside"

func location_name(point):
	var id = locate(point)
	if id=="outside": return "Участок"
	var b = buildings[id]
	var p = Vector2(point.x-b.root.position.x,point.z-b.root.position.z)
	for r in b.rooms:
		if r.rect.has_point(p): return ("Дом · " if id=="house" else "Баня · ")+r.name
	return "Дом · Коридор" if id=="house" else "Баня"

func update(delta):
	zone = locate(g.player.position)
	for key in doors:
		var d = doors[key]
		d.pivot.rotation.y = lerp_angle(d.pivot.rotation.y,d.base+(deg_to_rad(100)*d.swing if d.open else 0),1-exp(-8*delta))
	for id in buildings:
		var b = buildings[id]
		b.cover.visible = zone!=id
		b.room_labels.visible = zone==id
		for body in b.roof_bodies: body.collision_layer = 0 if zone==id else 1
	for light in lights: light.light.visible = zone==light.zone

func fade_walls(from, to):
	for mesh in faded:
		mesh.material_override = faded[mesh]
	faded.clear()
	if zone=="outside": return
	var right = g.camera.global_transform.basis.x*.4
	for endpoint in [to,to+Vector3(0,.5,0),to-Vector3(0,1.1,0),to+right,to-right]:
		var excludes: Array[RID] = []
		for i in range(12):
			var q = PhysicsRayQueryParameters3D.create(from,endpoint,16,excludes)
			var hit = g.get_world_3d().direct_space_state.intersect_ray(q)
			if hit.is_empty(): break
			excludes.append(hit.rid)
			var mesh = hit.collider.get_parent()
			if mesh is MeshInstance3D and not faded.has(mesh):
				var original = mesh.material_override
				if not fade_materials.has(original):
					var m = original.duplicate()
					m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					m.albedo_color.a = .13
					fade_materials[original] = m
				faded[mesh] = original
				mesh.material_override = fade_materials[original]
