extends RefCounted

const State = preload("res://farm_state.gd")
var g
var names = []
var failures = []

func check(value, title):
	names.append(title)
	if not value: failures.append(title)

func finish_action():
	if not g.pending_action.is_empty(): g.tick_action(g.pending_action.duration+1)

func travel(points):
	for point in points:
		var arrived = false
		for i in range(120):
			await g.get_tree().physics_frame
			var difference = point-g.player.position
			difference.y = 0
			if difference.length()<.13:
				arrived = true
				break
			g.player.velocity = difference.normalized()*minf(8,difference.length()*30)
			g.player.velocity.y = -1
			g.player.move_and_slide()
			g.interiors.update(.05)
		if not arrived:
			print("TRAVEL_BLOCKED ",g.player.position," -> ",point)
			return false
	return true

func local_points(id, points):
	var result = []
	for point in points: result.append(g.interiors.buildings[id].root.position+Vector3(point.x,.1,point.y))
	return result

func run(game):
	g = game
	await g.get_tree().physics_frame
	var f = State.new()
	f.work(0,0)
	check(f.beds[0].kind==0 and f.seeds[0]==7 and f.energy==94,"Plant consumes a seed and energy")
	f.work(0,0)
	check(f.can_water==0 and f.beds[0].moisture==25,"Empty can cannot water a bed")
	f.fill_can(100)
	check(is_equal_approx(f.can_water,8),"Well filling clamps to 8 litres")
	f.fill_can()
	check(f.can_water==8,"Full can cannot overflow")
	var before = f.can_water
	var used = f.pour("bed",0,1)
	check(is_equal_approx(used,1) and is_equal_approx(f.can_water,before-1) and is_equal_approx(f.beds[0].moisture,50),"Partial watering conserves one litre and increases soil moisture")
	f.pour("bed",0,100)
	check(is_equal_approx(f.beds[0].moisture,100) and is_equal_approx(f.can_water,5),"Potatoes require four litres from completely dry soil")
	before = f.can_water
	f.pour("bed",0,5)
	check(is_equal_approx(f.can_water,before),"Already saturated soil does not waste water")
	f.sleep()
	check(f.beds[0].growth==1 and f.beds[0].moisture<100,"Watered plants grow and moisture evaporates overnight")
	for i in range(2):
		f.beds[0].weeds = 0
		f.fill_can()
		f.pour("bed",0,8)
		f.sleep()
	f.work(0,0)
	check(f.produce[0]==3 and f.beds[0].kind==-1,"Potato harvest gives three vegetables")
	var money = f.money
	f.use("gate")
	f.use("gate")
	check(f.money==money+75,"Sale cannot duplicate produce")
	f.beds[0] = {"kind":1,"growth":0,"water":true,"weeds":1,"moisture":100,"dry_days":0}
	f.sleep()
	check(f.beds[0].growth==0,"Weeds block plant growth")
	f.energy = 0
	f.work(1,1)
	check(f.beds[1].kind==-1,"Exhaustion blocks planting")
	f.day = 21
	f.beds[8] = {"kind":2,"growth":0,"water":true,"weeds":0,"moisture":100,"dry_days":0}
	f.beds[1] = {"kind":0,"growth":0,"water":true,"weeds":0,"moisture":100,"dry_days":0}
	f.sleep()
	check(f.season()==3 and f.beds[1].kind==-1 and f.beds[8].growth==1,"Winter clears outdoor beds but preserves greenhouse crops")
	f.work(1,0)
	check(f.beds[1].kind==-1,"Winter outdoor planting is blocked")
	f.work(9,1)
	check(f.beds[9].kind==1,"Greenhouse supports winter planting")
	f.energy = 20
	f.use("bath")
	check(f.energy==20 and not f.bath_used,"Cold steam room cannot restore energy")
	money = f.money
	check(f.light_bath() and f.money==money-30 and f.bath_fuel==600,"Lighting stove buys finite firewood")
	f.tick(50)
	check(f.bath_temperature>=55 and f.bath_fuel==550,"Stove heats gradually and consumes fuel")
	f.energy = 20
	before = f.bath_water
	f.use("bath")
	check(f.energy==65 and f.bath_used and f.bath_water==before-2,"Hot steam room consumes two litres and restores energy")
	f.use("bath")
	check(f.energy==65 and f.bath_water==before-2,"Steam bath reward cannot repeat on the same day")
	f.use("shower")
	check(f.bath_water==before-12 and f.shower_used,"Shower consumes ten litres from finite tank")
	f.bath_water = 1
	f.shower_used = false
	f.use("shower")
	check(not f.shower_used and f.bath_water==1,"Empty shower tank blocks use")
	f.can_water = 4
	f.bath_water = 58
	f.pour("tank",-1,8)
	check(f.bath_water==60 and f.can_water==2,"Tank transfer conserves water and cannot overflow")
	f.tick(1000)
	check(f.bath_fuel==0 and f.bath_temperature<=85,"Finite fuel cannot burn forever")
	f.day = 28
	before = f.can_water
	f.sleep()
	check(f.year()==2 and f.season()==0 and f.energy==100,"Free sleep advances calendar and restores energy")
	check(f.can_water==before,"Sleeping never refills the can")
	f.day = 8
	f.tree_growth = 3
	f.use("tree")
	check(f.apples==4 and f.tree_growth==0,"Summer orchard harvest works")
	f.fill_can()
	f.pour("flowers",-1,8)
	f.sleep()
	check(f.flowers==1,"Flowers bloom after actual watering")
	f.money = 0
	var seeds = f.seeds.duplicate()
	f.use("gate",true)
	check(f.seeds==seeds,"Unaffordable seed purchase cannot create seeds")
	var copy = State.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(f.data()))) and is_equal_approx(copy.can_water,f.can_water) and copy.bath_water==f.bath_water,"Save restores can, soil and bath resources")
	var old = {"day":3,"energy":74,"money":900,"seeds":[3,4,5],"produce":[0,1,2],"beds":[]}
	for i in range(12): old.beds.append({"kind":0 if i==0 else -1,"growth":1,"water":i==0,"weeds":0})
	check(copy.restore(old) and copy.money==900 and copy.beds[0].moisture==100,"Version 0.2 save migration preserves plants and derives moisture")
	check(not State.new().restore({"day":1,"beds":[]}),"Corrupt model is rejected")
	var path = g.output_directory().path_join("test-save.json")
	var first = g.write_save_file(path,{"version":3,"farm":f.data(),"doors":{"house_front":true},"dark":true})
	var second = g.write_save_file(path,{"version":3,"farm":f.data(),"doors":{"house_front":false},"dark":false})
	var saved = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(first and second and not saved.dark and not saved.doors.house_front,"Atomic file replacement preserves door and game state")
	var migration_path = g.output_directory().path_join("legacy-v2.json")
	g.write_save_file(migration_path,{"version":2,"farm":old,"dark":false,"position":[2,8],"yaw":.4,"window_size":[1440,900],"maximized":false})
	var legacy_original = FileAccess.get_file_as_string(migration_path)
	g.load_progress(migration_path)
	check(g.loaded_save and g.farm.money==900 and g.farm.day==3 and g.farm.can_water==0,"Full version-2 load imports gameplay and initializes empty can")
	check(FileAccess.file_exists(migration_path+".v2-backup.json") and FileAccess.get_file_as_string(migration_path)==legacy_original,"Full migration backs up legacy save without rewriting original")
	# Actual 3D interaction and cancellation, through the same methods as keyboard E.
	g.farm = State.new()
	g.player.position = Vector3(2,.1,-6.45)
	g.interact()
	check(not g.pending_action.is_empty() and g.pending_action.kind=="fill" and g.farm.can_water==0,"Well starts timed filling instead of instant infinite water")
	g.tick_action(1)
	g.cancel_action()
	check(g.farm.can_water==0,"Interrupted well drawing does not create water")
	g.interact()
	finish_action()
	check(g.farm.can_water==8,"Completing well action fills the can")
	g.player.position = Vector3(-6.5,.1,.2)
	g.selected = 2
	g.interact()
	check(g.farm.beds[0].kind==2,"3D bed plants selected cucumbers")
	g.interact()
	g.tick_action(1)
	before = g.farm.can_water
	var moisture = g.farm.beds[0].moisture
	g.cancel_action()
	check(before<8 and before>0 and moisture>25 and moisture<100 and g.farm.can_water==before,"Cancelling a pour preserves partially watered soil and spent litres")
	g.interact()
	finish_action()
	check(g.farm.beds[0].moisture>=99.9 and g.farm.can_water<8,"Resuming pour completes only the missing moisture")
	# Walk into every room using physics, rather than teleporting through walls.
	g.player.position = Vector3(-7.3,.1,-2.5)
	check(await travel([Vector3(-7.3,.1,-2.9)]),"Reach cottage front door")
	for i in range(15):
		await g.get_tree().physics_frame
		g.player.velocity = Vector3(0,-1,-8)
		g.player.move_and_slide()
	check(g.player.position.z> -3.8,"Closed exterior door blocks the character")
	g.interact()
	g.interiors.update(1)
	check(g.interiors.doors.house_front.open,"E opens actual cottage door")
	check(await travel(local_points("house",[Vector2(0,3),Vector2(0,2.5),Vector2(-1.6,2.5),Vector2(-1.5,3.6)])),"Walk into hall and kitchen through doorway")
	check(g.interiors.location_name(g.player.position).contains("Кухня"),"Kitchen room is detected")
	g.interact()
	finish_action()
	check(g.farm.ate,"Meal is served at the kitchen table")
	check(await travel(local_points("house",[Vector2(-1.6,2.5),Vector2(0,2.5),Vector2(0,-1.9),Vector2(-1.6,-1.9)])),"Walk from kitchen into living room")
	check(g.interiors.location_name(g.player.position).contains("Зал"),"Living room is detected")
	check(await travel(local_points("house",[Vector2(0,-1.9),Vector2(1.7,-2.2)])),"Walk through corridor into bedroom")
	g.interact()
	finish_action()
	check(g.farm.day==2,"Sleep occurs at bedroom bed")
	check(await travel(local_points("house",[Vector2(0,-2.2),Vector2(0,.6)])),"Reach bathroom door from corridor")
	g.interact()
	g.interiors.update(1)
	check(g.interiors.doors.house_bathroom.open,"Bathroom door opens")
	check(await travel(local_points("house",[Vector2(1.65,.6)])),"Walk into bathroom beside bathtub")
	check(g.interiors.location_name(g.player.position).contains("Ванная"),"Separate bathroom is detected")
	check(await travel(local_points("house",[Vector2(0,.6),Vector2(0,2.5),Vector2(4.5,2.5)])),"Reach separate toilet from entry hall")
	g.interact()
	g.interiors.update(1)
	check(g.interiors.doors.house_toilet.open,"Toilet door opens")
	check(await travel(local_points("house",[Vector2(4.5,.85)])),"Walk into toilet without crossing a wall")
	check(g.interiors.location_name(g.player.position).contains("Туалет"),"Separate toilet room is detected")
	g.update_camera(1,true)
	check(not g.interiors.buildings.house.cover.visible and g.camera.position.distance_to(g.player.position)>1.5,"Interior camera hides roof and keeps a usable third-person distance")
	# Bathhouse: visit rest room, steam room and shower via real doors.
	g.player.position = Vector3(9,.1,-3.0)
	g.interact()
	g.interiors.update(1)
	check(g.interiors.doors.bath_front.open,"Bathhouse front door opens")
	check(await travel(local_points("bath",[Vector2(0,2.6),Vector2(2,1.8)])),"Walk into bathhouse rest room")
	g.interact()
	g.interiors.update(1)
	check(g.interiors.doors.bath_steam.open,"Steam room door opens")
	check(await travel(local_points("bath",[Vector2(2,.1),Vector2(1.4,-1.6)])),"Walk into steam room and approach stove")
	g.interact()
	finish_action()
	check(g.farm.bath_fuel>0,"Stove is lit by interacting inside steam room")
	g.farm.tick(50)
	g.farm.energy = 20
	check(await travel(local_points("bath",[Vector2(1.4,-.4)])),"Reach steam-room bench")
	g.interact()
	finish_action()
	check(g.farm.bath_used and g.farm.energy==65,"Heated steam-room bench restores energy")
	check(await travel(local_points("bath",[Vector2(2,.1),Vector2(2,1.4),Vector2(-2.2,1.4)])),"Return to rest room and approach shower door")
	g.interact()
	g.interiors.update(1)
	check(g.interiors.doors.bath_shower.open,"Shower room door opens")
	check(await travel(local_points("bath",[Vector2(-2.2,-.5),Vector2(-2.8,-1.7)])),"Walk into shower room")
	before = g.farm.bath_water
	g.interact()
	finish_action()
	check(g.farm.shower_used and is_equal_approx(before-g.farm.bath_water,10),"Actual shower interaction consumes tank water")
	var door_copy = g.interiors.door_data()
	g.interiors.restore_doors(door_copy)
	check(g.interiors.doors.bath_shower.open,"Open door states survive a save round trip")
	g.player.position = Vector3(0,.1,8.7)
	g.yaw = .7
	g.update_camera(1,true)
	var cam = g.camera.position
	g.yaw += PI/2
	g.update_camera(1,true)
	check(cam.distance_to(g.camera.position)>3,"Outdoor orbit camera remains functional")
	g.animate_character(.13,3.2)
	check(abs(g.left_leg.rotation.x)>.05,"Walking animation remains functional")
	g.show_help(true)
	check(g.paused and g.help_layer.visible,"Help pauses game")
	g.show_help(false)
	g.dark = false
	g.apply_theme()
	check(g.status.get_theme_color("font_color").r<.6,"Light interface remains readable")
	g.dark = true
	g.apply_theme()
	check(g.status.get_theme_color("font_color").r>.6,"Dark interface remains readable")
	return {"checks":names.size(),"passed":names.size()-failures.size(),"failures":failures,"names":names}
