class_name FarmState
extends RefCounted

const SEASONS = ["Весна", "Лето", "Осень", "Зима"]
const CROPS = ["Картофель", "Помидоры", "Огурцы"]
const GROW_DAYS = [3, 4, 3]
const CAN_CAPACITY = 8.0
const BED_LITRES = [4.0, 5.0, 6.0]
var can_water = 0.0
var can_equipped = false
var tree_moisture = 25.0
var flower_moisture = 25.0
var bath_water = 40.0
var bath_temperature = 15.0
var bath_fuel = 0.0
var shower_used = false
var rest_used = false
var day = 1
var energy = 100
var money = 500
var seeds = [8, 8, 8]
var produce = [0, 0, 0]
var harvest = 0
var apples = 0
var tree_growth = 0
var tree_water = false
var flowers = 0
var flower_water = false
var bath_used = false
var ate = false
var snow_cleared = false
var beds = []
var message = "Добро пожаловать на дачу! Подойдите к грядке и нажмите E."

func _init():
	for i in range(12): beds.append(empty_bed())

func empty_bed():
	return {"kind": -1, "growth": 0, "water": false, "weeds": 0, "moisture":25.0, "dry_days":0}

func normalize_bed(b):
	if not b.has("moisture"): b.moisture = 100.0 if b.get("water",false) else 25.0
	if not b.has("dry_days"): b.dry_days = 0
	b.moisture = clampf(float(b.moisture),0,100)
	b.water = b.moisture >= 60

func water_needed(id, index = -1):
	match id:
		"bed":
			var b = beds[index]
			normalize_bed(b)
			if b.kind<0 or (index<8 and season()==3): return 0.0
			return BED_LITRES[b.kind]*(100.0-b.moisture)/100.0
		"tree": return 0.0 if season()==3 else 8.0*(100.0-tree_moisture)/100.0
		"flowers": return 0.0 if season()==3 else 3.0*(100.0-flower_moisture)/100.0
		"tank": return maxf(0,60.0-bath_water)
	return 0.0

func fill_can(litres = CAN_CAPACITY):
	var added = minf(maxf(0,litres),CAN_CAPACITY-can_water)
	can_water += added
	can_equipped = true
	return added

func pour(id, index, litres):
	var amount = minf(minf(maxf(litres,0),can_water),water_needed(id,index))
	if amount<=0.00001: return 0.0
	can_water = maxf(0,can_water-amount)
	match id:
		"bed":
			var b = beds[index]
			b.moisture = minf(100,b.moisture+100.0*amount/BED_LITRES[b.kind])
			b.water = b.moisture>=60
		"tree":
			tree_moisture = minf(100,tree_moisture+100.0*amount/8.0)
			tree_water = tree_moisture>=60
		"flowers":
			flower_moisture = minf(100,flower_moisture+100.0*amount/3.0)
			flower_water = flower_moisture>=60
		"tank": bath_water += amount
	return amount

func water_instant(id, index = -1):
	if water_needed(id,index)<.01:
		message = "Влаги достаточно. Воду зря не расходуем."
		return
	if can_water<.01:
		message = "Лейка пустая. Наберите воду у колодца — E."
		return
	if not spend(3): return
	var used = pour(id,index,can_water)
	can_equipped = true
	message = "Израсходовано %.1f л. В лейке осталось %.1f / 8 л." % [used,can_water]

func tick(seconds):
	if bath_fuel>0:
		var burned = minf(seconds,bath_fuel)
		bath_fuel -= burned
		bath_temperature = minf(85,bath_temperature+burned*.9)
	else: bath_temperature = maxf(15,bath_temperature-seconds*.035)

func light_bath():
	if bath_fuel>0:
		message = "Дрова ещё горят. Температура парной: %d °C." % bath_temperature
		return false
	if money<30:
		message = "На дрова нужно 30 ₽."
		return false
	if not spend(3): return false
	money -= 30
	bath_fuel = 600.0
	message = "Печь растоплена. Парная прогреется примерно за минуту. −30 ₽."
	return true

func season(): return int((day - 1) / 7) % 4
func season_day(): return (day - 1) % 7 + 1
func year(): return int((day - 1) / 28) + 1
func rain(): return season() != 3 and day % 4 == 0
func weather():
	if season() == 3: return "Тихий снег · −8 °C"
	if rain(): return "Дождь · +14 °C"
	return ["Солнечно · +17 °C", "Солнечно · +25 °C", "Свежо · +11 °C", ""][season()]

func spend(amount):
	if energy < amount:
		message = "Устал… Пора домой: поесть или поспать."
		return false
	energy -= amount
	return true

func work(index, crop):
	var b = beds[index]
	normalize_bed(b)
	if index < 8 and season() == 3:
		message = "Земля промёрзла. Зимой выращиваем только в теплице."
		return
	if b.kind < 0:
		if seeds[crop] == 0:
			message = "Семена закончились. У калитки R — набор за 60 ₽."
			return
		if not spend(6): return
		seeds[crop] -= 1
		b.kind = crop
		b.growth = 0
		b.moisture = 100.0 if rain() and index<8 else b.moisture
		b.water = b.moisture>=60
		b.weeds = 0
		message = "Посажено: %s. Теперь полейте грядку." % CROPS[crop].to_lower()
	elif b.growth >= GROW_DAYS[b.kind]:
		if not spend(5): return
		produce[b.kind] += 3
		harvest += 3
		message = "Урожай собран: %s +3. Продать можно у калитки." % CROPS[b.kind].to_lower()
		beds[index] = empty_bed()
	elif b.weeds > 0:
		if not spend(4): return
		b.weeds = 0
		message = "Сорняки убраны. Проверьте, достаточно ли воды."
	elif b.moisture<99.9:
		water_instant("bed",index)
	else:
		message = "Грядка в порядке. Пусть растёт до следующего дня."

func sleep():
	var old = season()
	var lost = 0
	for b in beds:
		normalize_bed(b)
		if b.kind < 0: continue
		if b.water and b.weeds == 0: b.growth = mini(GROW_DAYS[b.kind], b.growth + 1)
		if day % 3 == 0 and b.growth < GROW_DAYS[b.kind]: b.weeds = 1
		b.dry_days = b.dry_days+1 if b.moisture<20 else 0
		if b.dry_days>=4:
			b.kind = -1
			b.growth = 0
			lost += 1
	if tree_water and season() in [1, 2]: tree_growth = mini(3, tree_growth + 1)
	if flower_water and season() != 3: flowers = mini(5, flowers + 1)
	elif season() != 3: flowers = maxi(0, flowers - 1)
	day += 1
	energy = 100
	bath_used = false
	ate = false
	shower_used = false
	rest_used = false
	snow_cleared = false
	var loss = [25.0,40.0,25.0,15.0][season()]
	tree_moisture = clampf(tree_moisture-loss+(65 if rain() else 0),0,100)
	flower_moisture = clampf(flower_moisture-loss+(65 if rain() else 0),0,100)
	tree_water = tree_moisture>=60
	flower_water = flower_moisture>=60
	bath_temperature = 15
	bath_fuel = 0
	for i in range(12):
		if season() == 3 and i < 8: beds[i] = empty_bed()
		else:
			beds[i].moisture = clampf(beds[i].moisture-loss-(10 if i>=8 else 0)+(65 if rain() and i<8 else 0),0,100)
			beds[i].water = beds[i].moisture>=60
	if season() == 3:
		flowers = 0
		tree_growth = 0
	if season_day() == 1: money += 350
	message = "Доброе утро! %s, день %d. Силы восстановлены." % [SEASONS[season()], season_day()]
	if old != season(): message = "Пришла %s! Пенсия +350 ₽. %s" % [SEASONS[season()].to_lower(), "Огород ушёл на зимовку; теплица работает." if season() == 3 else "Впереди новые дачные заботы."]
	if lost>0: message += " Засохших грядок: %d." % lost

func use(place, alternate = false):
	match place:
		"house":
			if not alternate:
				sleep()
				return
			if ate:
				message = "Обед уже был. Следующий — завтра."
				return
			if money < 20:
				message = "Обед стоит 20 ₽. Сон дома всегда бесплатный."
				return
			money -= 20
			energy = mini(100, energy + 35)
			ate = true
			message = "Горячий суп и чай. +35 сил, −20 ₽."
		"bath":
			if bath_used:
				message = "Сегодня уже попарились. Приходите завтра."
				return
			if bath_temperature<55:
				message = "Парная холодная: %d °C. Растопите печь, нужно от 55 °C." % bath_temperature
				return
			if bath_water<2:
				message = "В баке мало воды. Принесите воду из колодца в лейке."
				return
			bath_water -= 2
			energy = mini(100, energy + 45)
			bath_used = true
			message = "Баня протоплена! +45 сил. Хорошо-то как…"
		"shower":
			if shower_used:
				message = "Сегодня душ уже принимали."
				return
			if bath_water<10:
				message = "Душу нужно 10 л. Долейте воду в бак из лейки."
				return
			bath_water -= 10
			shower_used = true
			energy = mini(100,energy+(20 if bath_temperature>=35 else 8))
			message = "Освежились в душе. Из бака ушло 10 л."
		"rest":
			if rest_used:
				message = "Уже отдохнули. Для полного восстановления можно поспать."
				return
			rest_used = true
			energy = mini(100,energy+15)
			message = "Посидели, перевели дух. +15 сил."
		"tree":
			if season() == 3:
				message = "Яблони спят под снегом. Весной снова зазеленеют."
				return
			if tree_growth >= 3 and season() in [1, 2]:
				if not spend(5): return
				apples += 4
				harvest += 4
				tree_growth = 0
				message = "Собрано 4 яблока. Ароматные, свои!"
				return
			if tree_water:
				message = "Сад уже полит. Яблоки созревают летом и осенью."
				return
			water_instant("tree")
		"flowers":
			if season() == 3:
				message = "Цветник отдыхает до весны."
				return
			if flower_water:
				message = "Цветы уже политы. Любуюсь!"
				return
			water_instant("flowers")
		"gate":
			if alternate:
				if money < 60:
					message = "Семена стоят 60 ₽. В начале сезона приходит пенсия."
					return
				money -= 60
				for i in range(3): seeds[i] += 6
				message = "Куплено по 6 семян каждого овоща. −60 ₽."
			else:
				var amount = produce[0] * 25 + produce[1] * 40 + produce[2] * 30 + apples * 20
				money += amount
				produce = [0, 0, 0]
				apples = 0
				message = "Соседи купили урожай. +%d ₽. Спасибо!" % amount if amount > 0 else "Пока нечего продавать. R — семена за 60 ₽."
		"snow":
			if season() != 3:
				message = "Дорожка чистая. Зимой здесь понадобится лопата."
				return
			if snow_cleared:
				message = "Дорожка уже расчищена. Соседи благодарны!"
				return
			if not spend(12): return
			snow_cleared = true
			money += 25
			message = "Снег убран. Соседка угостила чаем и дала 25 ₽."

func data():
	return {"day":day,"energy":energy,"money":money,"seeds":seeds,"produce":produce,"harvest":harvest,"apples":apples,"tree_growth":tree_growth,"tree_water":tree_water,"flowers":flowers,"flower_water":flower_water,"bath_used":bath_used,"ate":ate,"snow_cleared":snow_cleared,"beds":beds,"can_water":can_water,"can_equipped":can_equipped,"tree_moisture":tree_moisture,"flower_moisture":flower_moisture,"bath_water":bath_water,"bath_temperature":bath_temperature,"bath_fuel":bath_fuel,"shower_used":shower_used,"rest_used":rest_used}

func restore(d):
	if not d is Dictionary: return false
	if not d.get("day") is float and not d.get("day") is int: return false
	if int(d.day) < 1 or int(d.day) > 1000000: return false
	for key in ["seeds", "produce", "beds"]:
		if not d.get(key) is Array: return false
	if d.seeds.size() != 3 or d.produce.size() != 3 or d.beds.size() != 12: return false
	for b in d.beds:
		if not b is Dictionary or not b.has_all(["kind", "growth", "water", "weeds"]): return false
		if int(b.kind) < -1 or int(b.kind) > 2 or int(b.growth) < 0 or int(b.growth) > 4: return false
	for key in data():
		if d.has(key): set(key, d[key])
	day = int(day)
	energy = clampi(int(energy), 0, 100)
	money = maxi(0, int(money))
	for i in range(3):
		seeds[i] = maxi(0, int(seeds[i]))
		produce[i] = maxi(0, int(produce[i]))
	for b in beds:
		normalize_bed(b)
		b.kind = int(b.kind)
		b.growth = int(b.growth)
		b.weeds = int(b.weeds)
	can_water = clampf(float(can_water),0,CAN_CAPACITY)
	tree_moisture = clampf(float(tree_moisture),0,100)
	flower_moisture = clampf(float(flower_moisture),0,100)
	bath_water = clampf(float(bath_water),0,60)
	bath_temperature = clampf(float(bath_temperature),15,85)
	bath_fuel = clampf(float(bath_fuel),0,600)
	return true

func import_legacy(d):
	var converted = data()
	var names = {"day": "Day", "energy": "Energy", "money": "Money", "seeds": "Seeds", "produce": "Produce", "harvest": "Harvest", "apples": "Apples", "tree_growth": "TreeGrowth", "tree_water": "TreeWater", "flowers": "Flowers", "flower_water": "FlowerWater", "bath_used": "BathUsed", "ate": "Ate", "snow_cleared": "SnowCleared"}
	for key in names:
		if d.has(names[key]): converted[key] = d[names[key]]
	if d.get("Beds") is Array:
		converted.beds = []
		for b in d.Beds:
			if not b is Dictionary: return false
			converted.beds.append({"kind": b.get("Kind", -1), "growth": b.get("Growth", 0), "water": b.get("Water", false), "weeds": b.get("Weeds", 0)})
	return restore(converted)
