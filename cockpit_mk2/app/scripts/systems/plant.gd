extends RefCounted

# All rates are watts. Storage is integrated in joules. Temperature is in K.
const WARNINGS := ["IMPACT","GEN FAULT","HEAT TRIP","DERATE","PWR LIMIT","GEAR JAM"]
const START_S := 2.6
const INSTRUMENT_W := 650.0
const STARTER_W := 12000.0
const GEAR_W := 4500.0
const MODES := ["OFF", "AUTO", "HIGH"]
var cfg: Dictionary
var fixture := "none"
var battery := false
var energy: float
var instruments := false
var generator := "OFF"
var startup := 0.0
var bus := false
var cooling := "OFF"
var flow := 0.0
var arm := false
var gear_power := false
var temperature: float
var thermal := 0
var generated := 0.0
var capacity := 0.0
var discharge := 0.0
var charge := 0.0
var load_w := 0.0
var drive_w := 0.0
var pump_w := 0.0
var alarms: Array[String] = []
var acknowledged: Array[String] = []
var limit := "OFF"
var gear_warning := false

func _init(spec: Dictionary) -> void:
	cfg = spec
	energy = cfg.battery_j * 0.82
	temperature = cfg.ambient_k

func available() -> bool:
	return bus and generator == "ONLINE" and instruments

func toggle(key: String, landed: bool) -> String:
	match key:
		"BATTERY":
			if battery and (generator != "OFF" or bus):
				return "発電機を停止"
			if not battery and energy <= 0:
				return "バッテリー残量なし"
			battery = not battery
		"GEN":
			if generator == "OFF":
				if not instruments or energy < START_S * (INSTRUMENT_W + STARTER_W):
					return "バッテリーを確認"
				if thermal == 3:
					return "冷却待ち"
				generator = "STARTING"
				startup = 0
			else:
				if bus or arm:
					return "主母線を切断"
				generator = "OFF"
				startup = 0
		"BUS":
			if not bus and generator != "ONLINE":
				return "発電機 ONLINE 待ち"
			if bus and arm:
				return "推進を解除"
			bus = not bus
			if not bus:
				cooling = "OFF"
		"COOL":
			if not available():
				return "主母線を接続"
			cooling = MODES[(MODES.find(cooling) + 1) % MODES.size()]
		"ARM":
			if arm and not landed:
				return "接地後に解除"
			if not arm:
				if not available():
					return "主母線を確認"
				if cooling == "OFF" or flow <= 0:
					return "冷却ポンプを確認"
				if thermal >= 2:
					return "推進器の冷却待ち"
			arm = not arm
		"ACK":
			acknowledged = alarms.duplicate()
		_:
			return "未登録のスイッチ"
	return ""

func tick(dt: float, request_w: float, moving: bool, jammed: bool, damage: bool) -> void:
	var on := generator == "ONLINE"
	capacity = cfg.generator_w * (0.43 if fixture == "supply" else 1.0) if on else 0.0
	var reserve := minf(cfg.max_discharge_w, energy / dt) if battery else 0.0
	# Only the instruments and starter can draw from the battery.
	instruments = battery and (capacity + reserve >= INSTRUMENT_W)
	var aux := INSTRUMENT_W if instruments else 0.0
	if generator == "STARTING":
		if not instruments or reserve < aux + STARTER_W:
			generator = "FAULT"
		else:
			aux += STARTER_W
			startup += dt
			if startup >= START_S:
				generator = "ONLINE"
	if not instruments:
		bus = false
	if not available():
		arm = false
	flow = 0.0
	if available() and cooling != "OFF":
		flow = 1.0 if cooling == "HIGH" else clampf(0.35 + (temperature - 310.0) / 48.0, 0.35, 1.0)
		if fixture == "pump":
			flow *= 0.08
	pump_w = flow * 5500.0
	if capacity < aux + pump_w:
		flow = 0.0
		pump_w = 0.0
	aux += pump_w
	gear_power = available() and moving and not jammed and capacity >= aux + GEAR_W
	if gear_power:
		aux += GEAR_W
	var budget := maxf(0.0, capacity - aux) if available() and arm else 0.0
	if thermal >= 2:
		budget = minf(budget, 115000.0 if thermal == 2 else 0.0)
	drive_w = minf(budget, request_w)
	limit = "NORMAL" if arm else "OFF"
	if arm and drive_w + 0.01 < request_w:
		limit = "POWER"
	if thermal >= 2:
		limit = "THERMAL"
	load_w = aux + drive_w
	discharge = maxf(0, load_w - capacity)
	charge = minf(minf(cfg.max_charge_w, (cfg.battery_j - energy)/dt), maxf(0, capacity - load_w)) if available() else 0.0
	generated = load_w + charge - discharge
	energy = clampf(energy + (charge - discharge)*dt, 0.0, cfg.battery_j)
	var heat := drive_w * 0.13 + generated * 0.04 + aux * 0.06
	var rejected: float = (55.0 + 680.0 * flow) * (temperature - cfg.ambient_k)
	temperature += dt * (heat - rejected) / 18000.0
	if temperature >= 385.0:
		thermal = 3
		arm = false
	elif temperature >= 365.0 and thermal < 2:
		thermal = 2
	elif temperature >= 350.0 and thermal < 1:
		thermal = 1
	elif (thermal == 3 and temperature <= 373.0) or (thermal == 2 and temperature <= 356.0) or (thermal == 1 and temperature <= 342.0):
		thermal -= 1
	_alerts(jammed, damage)

func _alerts(jammed: bool, damage: bool) -> void:
	alarms.clear()
	if damage:
		alarms.append("IMPACT")
	if generator == "FAULT":
		alarms.append("GEN FAULT")
	if thermal >= 2:
		alarms.append("HEAT TRIP" if thermal == 3 else "DERATE")
	elif thermal == 1:
		alarms.append("HOT")
	if limit == "POWER":
		alarms.append("PWR LIMIT")
	if jammed:
		alarms.append("GEAR JAM")
	if gear_warning:
		alarms.append("GEAR LOW")
	if arm and cooling == "OFF":
		alarms.append("COOL OFF")
	if available() and cooling != "OFF" and flow < 0.2:
		alarms.append("LOW FLOW")
	if instruments and fixture == "sensor":
		alarms.append("ALT FAIL")
	if battery and energy < cfg.battery_j * 0.12:
		alarms.append("LOW BAT")
	for code in acknowledged.duplicate():
		if not alarms.has(code):
			acknowledged.erase(code)

func severity(unconfirmed := false) -> int:
	var level := 0
	for code in alarms:
		if not unconfirmed or code not in acknowledged:
			if code in WARNINGS:
				return 2
			level = 1
	return level
