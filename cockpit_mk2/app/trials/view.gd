extends CanvasLayer

const TEAL := Color("82f4df")

var session
var world
var banner := Label.new()
var marker := MeshInstance3D.new()
var notes: LineEdit
var status: Label
var part_buttons := {}
var other: Button
var retry: Button
var back: Button


func attach(owner_session) -> void:
	session = owner_session
	world = session.world
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS
	world.add_child(marker)
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(banner)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner.position.y -= 90
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_font_size_override("font_size",17)
	banner.add_theme_color_override("font_color",TEAL)
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color("081321df")
	plate.set_content_margin_all(7)
	banner.add_theme_stylebox_override("normal",plate)
	RenderingServer.frame_post_draw.connect(frame)

func frame() -> void:
	if session.final or get_tree().paused:
		session.logbook.last_us = 0
	else: session.logbook.render(get_viewport())

# A segmented ring follows the surveyed ground. The elevated gate is horizontal,
# showing the actual minimum height. These meshes have no collision shapes.
func mark(g: Dictionary) -> void:
	world.cockpit.displays[1].page.waypoint = g
	var mesh := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = TEAL
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,mat)
	var center := Vector3(g.at.x,0,-g.at.y)
	var height: float = g.get("agl",0.15)
	for i in 96:
		if i%4 == 3: continue
		var corners := []
		for j in [i,i+1]:
			var u := Vector3.FORWARD.rotated(Vector3.UP,j*TAU/96.0)
			for r in [g.r,g.r*0.975]:
				var point: Vector3 = center+u*r
				point.y = 30.0 if g.get("observe",false) else world.art.field.surface(point)+height
				corners.append(point)
		for k in [0,1,2,2,1,3]: mesh.surface_add_vertex(corners[k])
	mesh.surface_end()
	marker.mesh = mesh
	var label := Label3D.new()
	for old in marker.get_children(): old.queue_free()
	marker.add_child(label)
	world.panel.trial_marker=label
	label.text = "◇  "+g.name
	label.modulate = TEAL
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.00125
	label.position = center+Vector3.UP*(30.0 if g.get("observe",false) else world.art.field.surface(center)+height+6)

func refresh() -> void:
	var c = session.course
	var g: Dictionary = c.goal()
	var obs: Dictionary = world.display_observation()
	visible = not world.menu.visible
	var ready: bool = obs.indications.live and world.Data.valid(obs,"east",world.ship.sim_time) and world.Data.valid(obs,"north",world.ship.sim_time)
	marker.visible = ready
	var info := "始動   1 → 2 → ONLINE 後 3 → 4 → 5"
	if ready:
		var delta: Vector2 = g.at-Vector2(obs.sensors.east.value,obs.sensors.north.value)
		var hdg := posmod(roundi(rad_to_deg(atan2(delta.x,delta.y))),360)
		var rule := "停止  %.1f / %.1f s" % [c.stable,c.spec.hold]
		if g.has("agl"): rule = "AGL ≥ %d m   %s" % [g.agl,g.get("mode","")]
		info = "%s   %03d°   %.0f m   R%d    /    %s" % [g.name,hdg,delta.length(),g.r,rule]
		if g.get("observe",false):
			info = "%s  方位 %03d°   %s %.1f°   ±9°  %.2f / 0.35 s   AGL ≥ 3 m" % [g.name,hdg,"左" if c.bearing_error>0 else "右",absf(c.bearing_error),c.stable]
			if not c.visible_target: info += "   遮蔽 / 圏外"
		# Nominal distance only, not a promise of an attainable landing.
		if not g.get("observe",false) and not world.sfs and not obs.indications.contact and world.Data.valid(obs,"speed",world.ship.sim_time):
			var speed: float = obs.sensors.speed.value
			var cfg: Dictionary = world.ship.cfg
			var distance: float = speed*cfg.thrust_tau_s+speed*speed*cfg.mass_kg/(2*cfg.recovery_n)
			if obs.has("landing"):
				var prediction:Dictionary=world.Data.landing(obs,world.ship.sim_time)
				if not prediction.is_empty():
					info+="   LEVEL %.0f ±%.0f m" % [prediction.distance_m,prediction.spread_m]
			else: info += "   制動目安 %.0f m" % distance
	if ready and obs.has("landing"):
		var heat:float=obs.mk2.legs_m4.thermal
		if heat<1.0: info+="    THR HOT %.0f%%" % (heat*100)
	if world.waist_enabled():
		info += "    腰 %+d°  %s" % [roundi(rad_to_deg(world.ship.rig.yaw)),"上体" if world.ship.rig.waist_mode else "機体"]
		info += "  X / Tab"
	if not world.sfs and world.ship.rig and world.ship.rig.surface_id=="ROOF" and world.ship.firing:
		info += "   ROOF"
	if session.encounter and c.index==1:
		info+="   "+session.encounter.hint(obs,world.ship.sim_time)
	var warn: String = session.logbook.error
	if session.logbook.limited: warn = "記録上限"
	banner.text = "  %s   %d/%d    |    %s    |    %03d s   %s" % [c.spec.id+"  "+profile_name(),c.index+1,c.spec.goals.size(),info,ceili(c.spec.limit-world.ship.sim_time),warn]

func profile_name() -> String:
	if session.encounter: return "EXP M5.5"
	if world.sfs: return "V/S+" if world.ship.adaptive_descent else "REF"
	if not session.options.experimental: return "REF"
	if not world.ship.rig: return "M2.4"
	if world.ship.drive.bank.cone: return world.ship.drive.bank.cone.label()
	var tags := PackedStringArray()
	for key in ["surface","legs","ankle","vector"]:
		if world.ship.rig.enabled.has(key): tags.append("M5.2" if key=="legs" else key[0].to_upper())
	return "EXP "+"/".join(tags)

func debrief() -> void:
	visible = true
	banner.hide()
	marker.hide()
	var r: Dictionary = session.logbook.result
	var bg := ColorRect.new()
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color("060d19f5")
	var center := CenterContainer.new()
	bg.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	center.add_child(box)
	box.custom_minimum_size.x = 880
	box.add_theme_constant_override("separation",10)
	var head := Label.new()
	box.add_child(head)
	head.add_theme_font_size_override("font_size",26)
	head.modulate = TEAL
	head.text = "%s    /    %s       %s    %s    %.2f s" % [r.mission_id,r.machine_profile+"  "+profile_name(),r.outcome,r.failure_reason,r.elapsed_s]
	var text := RichTextLabel.new()
	box.add_child(text)
	text.custom_minimum_size = Vector2(880,255)
	text.add_theme_font_size_override("normal_font_size",17)
	var lines := PackedStringArray()
	if not world.sfs: lines.append("操縦ゲイン  %.1f     %s" % [r.active_features.gain,r.configuration_id])
	for item in r.objectives:
		var line := "%7.2f s      OK      %s" % [item.s,item.name]
		if item.has("error_deg"): line += "    観測誤差 %+.1f°   機体ヨー %+.1f°" % [item.error_deg,item.heading_deg]
		lines.append(line)
	if r.next!="": lines.append("%7.2f s      未達    %s" % [r.elapsed_s,r.next])
	lines.append("最高 AGL  %.1f m    最高速度  %.1f m/s    BATT  %.1f → %.1f MJ    最高温度  %.1f K" % [r.peak_agl,r.peak_speed,r.battery_j.front()/1e6,r.battery_j.back()/1e6,r.peak_k])
	lines.append("操縦入力   並進 %.1f s    姿勢 %.1f s    速度指令 %.1f s    /    離脱なし" % [r.input_ticks.get("move",0)/float(r.physics_rate),r.input_ticks.get("turn",0)/float(r.physics_rate),r.input_ticks.get("throttle_axis",0)/float(r.physics_rate)])
	lines.append("──────────────────────────────────────────")
	for a in r.landings:
		var flare := "%.2f s" % a.flare_lead_s if a.flare_lead_s!=null else "OFF"
		var stand := "%.2f s" % a.stand_s if a.stand_s!=null else "未復帰"
		lines.append("%7.2f s    接地前  水平 %.2f   降下 %.2f m/s    FLARE %s 前    STAND %s" % [a.contact_s,a.horizontal_mps,a.sink_mps,flare,stand])
	for e in r.events:
		if session.encounter and e.kind in ["pulse_start","pulse_end","isolate_request","isolation_result","panel_restored","part"]:
			var message:String=e.value.get("result",e.value.get("state",e.value.get("reason","")))
			if e.kind=="isolate_request" and message=="": message="ACCEPTED"
			lines.append("%7.2f s    %s   %s   %s" % [e.s,e.kind,e.value.get("part","ECHO"),message])
			continue
		if e.tick>1 and e.kind not in ["objective","outcome"] and not session.encounter:
			lines.append("%7.2f s      %-12s    %s" % [e.s,e.kind,str(e.value)])
	text.text = "\n".join(lines)
	notes = LineEdit.new()
	status = Label.new()
	retry = Button.new()
	back = Button.new()
	box.add_child(notes)
	notes.placeholder_text = "操縦負荷・重量感・失敗の理由・次回変えたいことを記入"
	notes.max_length = 1000
	notes.text_changed.connect(func(_s): save_notes())
	box.add_child(status)
	status.text = session.logbook.directory + "/result.json" + ("    詳細ログ上限到達" if r.truncated else "")
	if session.logbook.error!="": status.text = session.logbook.error
	for button in [retry,back]:
		box.add_child(button)
		button.custom_minimum_size.y = 42
		button.text = "同じ条件で再試行" if button==retry else "試験一覧へ戻る"
		button.pressed.connect(session.leave.bind(button==retry))
	if not world.sfs and not session.encounter:
		other = Button.new()
		box.add_child(other)
		other.custom_minimum_size.y = 40
		other.text = "同条件で比較    →    "+("基準機  BASELINE" if session.options.experimental else "実験機  EXPERIMENTAL")
		other.pressed.connect(session.compare)
		if session.options.experimental:
			var toggles := HBoxContainer.new()
			box.add_child(toggles)
			var labels := preload("res://scripts/physics/articulation.gd").LABELS
			for key in labels:
				var button := Button.new()
				part_buttons[key] = button
				button.text = labels[key]+(" を外して再試験" if session.options.features.has(key) else " を追加して再試験")
				button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				toggles.add_child(button)
				button.pressed.connect(session.compare_part.bind(key))
	var folder := Button.new()
	box.add_child(folder)
	folder.text = "この試験の記録フォルダーを開く"
	folder.pressed.connect(func(): OS.shell_open(ProjectSettings.globalize_path(session.logbook.directory)))
	retry.grab_focus()

func save_notes() -> void:
	if not is_instance_valid(notes): return
	if session.logbook.result.user_notes!=notes.text:
		session.logbook.save_result(notes.text)
		if session.logbook.error!="": status.text = session.logbook.error
