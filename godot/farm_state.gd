class_name FarmState
extends RefCounted

const SEASONS = ["Весна", "Лето", "Осень", "Зима"]
const CROPS = ["Картофель", "Помидоры", "Огурцы"]
const GROW_DAYS = [3, 4, 3]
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
	return {"kind": -1, "growth": 0, "water": false, "weeds": 0}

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
		b.water = rain() and index < 8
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
	elif not b.water:
		if not spend(3): return
		b.water = true
		message = "Грядка полита. Рост происходит после сна дома."
	else:
		message = "Грядка в порядке. Пусть растёт до следующего дня."

func sleep():
	var old = season()
	for b in beds:
		if b.kind < 0: continue
		if b.water and b.weeds == 0: b.growth = mini(GROW_DAYS[b.kind], b.growth + 1)
		if day % 3 == 0 and b.growth < GROW_DAYS[b.kind]: b.weeds = 1
	if tree_water and season() in [1, 2]: tree_growth = mini(3, tree_growth + 1)
	if flower_water and season() != 3: flowers = mini(5, flowers + 1)
	elif season() != 3: flowers = maxi(0, flowers - 1)
	day += 1
	energy = 100
	bath_used = false
	ate = false
	snow_cleared = false
	tree_water = false
	flower_water = false
	for i in range(12):
		if season() == 3 and i < 8: beds[i] = empty_bed()
		else: beds[i].water = rain() and i < 8
	if season() == 3:
		flowers = 0
		tree_growth = 0
	if season_day() == 1: money += 350
	message = "Доброе утро! %s, день %d. Силы восстановлены." % [SEASONS[season()], season_day()]
	if old != season(): message = "Пришла %s! Пенсия +350 ₽. %s" % [SEASONS[season()].to_lower(), "Огород ушёл на зимовку; теплица работает." if season() == 3 else "Впереди новые дачные заботы."]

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
			if money < 30:
				message = "На дрова для бани нужно 30 ₽."
				return
			money -= 30
			energy = mini(100, energy + 45)
			bath_used = true
			message = "Баня протоплена! +45 сил. Хорошо-то как…"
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
			if not spend(4): return
			tree_water = true
			message = "Сад полит. Летом и осенью яблокам нужно три дня ухода."
		"flowers":
			if season() == 3:
				message = "Цветник отдыхает до весны."
				return
			if flower_water:
				message = "Цветы уже политы. Любуюсь!"
				return
			if not spend(3): return
			flower_water = true
			message = "Цветник полит. Завтра цветы станут пышнее."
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
	return {"day": day, "energy": energy, "money": money, "seeds": seeds, "produce": produce, "harvest": harvest, "apples": apples, "tree_growth": tree_growth, "tree_water": tree_water, "flowers": flowers, "flower_water": flower_water, "bath_used": bath_used, "ate": ate, "snow_cleared": snow_cleared, "beds": beds}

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
		b.kind = int(b.kind)
		b.growth = int(b.growth)
		b.weeds = int(b.weeds)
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
