extends ColorRect

const V = preload("res://scripts/ui/visual_profile.gd")
var selectors := {}
const PANORAMA_FOV := 80.0
var values := {"gain":1.0,"deadzone":0.16,"fov":PANORAMA_FOV,"volume":0.68,"warning":0.68,"hd":false,"fullscreen":false,
	"seams":false,"hud_brightness":1.0,"style":0,"world":0,"mfd_brightness":1.0,"master":1.0,"ui":0.68,"coordinates":false,"guides":true}
var flight
var path: String
var resume: Button
var reset: Button
var hot: Button

func configure(host, dir: String, testing: bool, hd: bool) -> void:
	flight = host
	path = dir.path_join("settings.cfg")
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color("070e17ed")
	visible = false
	var ini := ConfigFile.new()
	if not testing and ini.load(path)==OK:
		for key in values:
			var stored = ini.get_value("flight",key,values[key])
			if typeof(stored)==typeof(values[key]):
				values[key] = stored
		# Upgrade only the old factory presets. Subsequent choices, including 60°, persist.
		if not ini.has_section_key("flight","panorama") and values.fov in [60.0,63.0]:
			values.fov = PANORAMA_FOV
		if not ini.has_section_key("flight","style") and ini.get_value("flight","hud_night",false):
			values.style = 2
	if hd:
		values.hd = true
	var row := HBoxContainer.new()
	row.position = Vector2(44,45)
	row.add_theme_constant_override("separation",40)
	add_child(row)
	var guide := VBoxContainer.new()
	row.add_child(guide)
	_label(guide, "TERN    /    操縦早見表", 24)
	var help_text := """
1  バッテリー     2  発電機（2.6 秒待機）
3  主母線            4  冷却 AUTO      5  推進 ARM

W A S D    移動       Q E    旋回
Space / C    上昇・降下       矢印    ピッチ・ロール
G    脚       H    高度保持       T    姿勢保持
X    支援解除       M    警報確認
右短押し 見回し切替 ・ 右長押し MFD     F1 正面   F2 MFD   F3 機外
F4 HUD ページ    F12 撮影    V 照明   B HUD（プレビュー）

パッド    十字 視線 ／ 左 前後・旋回 ／ 右 ピッチ・ロール
RB / LB    上下      L 自動照準切替
G    脚       Y    視点       B    自動照準切替
RT    ビーム       LT    機銃       F5    対機訓練

接地・停止後  5 → 3 → 2 → 1 で電源 OFF
橙の標柱の間を抜け、北の B パッドへ。""".replace("\r","")
	if host.get("mk2")==true:
		help_text=help_text.replace("G    脚       H    高度保持       T    姿勢保持","G 屈伸   自動着地緩衝   H 制動板   T 姿勢補助")
		help_text=help_text.replace("X    支援解除","X    姿勢補助ON")
		help_text=help_text.replace("橙の標柱の間を抜け、北の B パッドへ。","Mk.II   Space で離陸。離すと滞空、C で着陸。横移動は微調整用。")
	if host.get("ship") and host.ship.get("flare")!=null:
		help_text=help_text.replace("Space で離陸。離すと滞空、C で着陸。横移動は微調整用。","Space / RB で跳躍。着地直前に押し直して再跳躍。V で着地支援。")
		help_text=help_text.replace("Space / C    上昇・降下","Space / C    跳躍・下降").replace("RB / LB    上下","RB / LB    跳躍・下降")
		help_text=help_text.replace("W A S D    移動       Q E    旋回","WASD 移動   Q/E 旋回（空中のみ）").replace("V 照明   B HUD（プレビュー）","V 着地支援")
	if host.get("sfs")==true:
		help_text="""SFS   /   KESTREL
1 BATT    2 GEN    ONLINE 後 3 BUS   4 COOL   5 ARM
V 昇降率補助    Space / C 上昇・下降    G 脚
V/S AUTO は上下速度を補助。高速時はバンクで旋回
補助 OFF では Space / C で揚力出力を増減
WASD / 左スティック前後    SPD SET 0 で低速移動
I / K 速度増減    P 速度 / 手動推力
Z 手動中立    R 逆噴射    H 緊急制動
矢印 姿勢    Q / E 旋回    T 姿勢補助    [ ] トリム
F1 正面    F2 計器    F3 機外    右長押しで計器操作
RT / LT 巡航増減    B 自動照準    RB / LB 上下
J 故障を追加    M 警報確認    接地停止後 5 → 3 → 2 → 1"""
	if host.partner:
		help_text="""MS / SFS   共通操縦
1 BATT    2 GEN    ONLINE 後 3 BUS   4 COOL   5 ARM
X 機体切替    Y 視点切替    B / L 自動照準
十字キー 視線    WASD 並進    RB / LB・Space / C 上下
左押込 水平復帰・MS着地制動    右押込 正面復帰
MS 左 前後・ヨー / 右 ピッチ・ヨー（左押込で制動解除）
SFS 左 前後・ヨー / 右 ピッチ・ロール
矢印 姿勢    Q / E 旋回    H 制動    T 姿勢補助
F1 正面    F2 計器    F3 機外    右長押しで計器操作

MS    RT ビーム    LT 機銃    F5 対機訓練
G 屈伸    V 着地支援    RB 跳躍
SFS    RT / LT 巡航増減    V 昇降率補助
G 脚    I / K 速度増減    P 速度 / 手動推力
接地・停止後 5 → 3 → 2 → 1 で電源 OFF"""
	elif host.mk2: help_text+="\n左 前後・ヨー / 押込 水平復帰    右 ピッチ・ロール / 押込 正面\nX 機体切替    十字キー 視線"
	if host.trial:
		help_text = help_text.get_slice("G    脚       Y",0) if not host.sfs else help_text
		help_text = help_text.replace("L 自動照準切替","左押込 着地制動").replace("B 自動照準","").replace("X 機体切替","")
		if not host.sfs:
			help_text = help_text.replace("右 ピッチ・ロール","右 ピッチ・ヨー")
			help_text += "左押込で制動解除   右押込で視点復帰"
		help_text += "\n\n"+host.trial.course.spec.brief.replace(" → ","\n")
	_label(guide,help_text,16)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 285
	row.add_child(box)
	_label(box,"PAUSE    /    設定",24)
	for spec in [["gain","入力感度",0.5,1.5],["deadzone","デッドゾーン",0.05,0.4],["fov","全天周視野角",52,94],
		["master","総合音量",0.0,1.0],["ui","UI・情報音",0.0,1.0],["volume","機内・推進・機械音",0.0,1.0],["warning","警報音",0.0,1.0],["hud_brightness","HUD 輝度",V.MIN_LIGHT,V.MAX_LIGHT],["mfd_brightness","MFD 輝度",V.MIN_LIGHT,V.MAX_LIGHT]]:
		var label := _label(box,spec[1],16)
		var slider := HSlider.new()
		slider.min_value = spec[2]
		slider.max_value = spec[3]
		slider.step = 1.0 if spec[0]=="fov" else 0.01
		slider.value = values[spec[0]]
		values[spec[0]] = slider.value
		label.text = "%s     %.2f" % [spec[1],slider.value]
		slider.value_changed.connect(func(v):
			values[spec[0]] = v
			label.text = "%s     %.2f" % [spec[1],v])
		box.add_child(slider)
	box = VBoxContainer.new()
	box.custom_minimum_size.x = 250
	row.add_child(box)
	for name_key in ["world","style"]:
		_label(box,"LIGHTING   /   外界" if name_key=="world" else "HUD STYLE",17)
		var choice := OptionButton.new()
		for entry in V.STYLE:
			choice.add_item(entry)
		values[name_key] = clampi(values[name_key],0,2)
		choice.select(values[name_key])
		choice.item_selected.connect(func(index): values[name_key] = index)
		box.add_child(choice)
		selectors[name_key] = choice
	var toggles := {"hd":"1920 × 1080   /   60 fps","fullscreen":"全画面",
		"seams":"全天周モニターの分割線","coordinates":"座標ラベル E / N / Y","guides":"操作ガイド"}
	for key in toggles:
		var cb := CheckBox.new()
		cb.text = toggles[key]
		cb.button_pressed = values[key]
		selectors[key] = cb
		cb.toggled.connect(func(v): values[key] = v)
		box.add_child(cb)
	resume = _button(box,"再開・設定保存    Esc",close_menu)
	if host.trial:
		reset = _button(box,"中断して結果を表示",host.trial.abort)
		_button(box,"同じ条件で再試行",host.trial.leave.bind(true))
		flight.apply_preferences()
		return
	reset = _button(box,"冷間状態へリセット",_reset)
	if not host.preview_scene and not host.link:
		hot=_button(box,"ホットスタート",_hot)
	_button(box,"試験を終了",func(): get_tree().quit())
	flight.apply_preferences()

func _label(parent: Control, text: String, px: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_constant_override("line_spacing",1)
	parent.add_child(label)
	return label

func _button(parent: Control, text: String, call: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(call)
	parent.add_child(b)
	return b

func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("mk_menu") or event.is_action_pressed("mk_cancel")):
		get_viewport().set_input_as_handled()
		close_menu()

func open_menu() -> void:
	for key in ["world","style"]:
		selectors[key].select(values[key])
	selectors.coordinates.set_pressed_no_signal(values.coordinates)
	visible = true
	flight.look(false)
	flight.ship.pilot.clear_input()
	get_tree().paused = true
	if flight.trial: flight.trial.view.hide()
	if not flight.trial: reset.text = "冷間状態へリセット"
	if hot: hot.text="ホットスタート"
	resume.grab_focus()

func save_settings() -> void:
	if not flight.test and not flight.preview_scene:
		var ini := ConfigFile.new()
		for key in values:
			ini.set_value("flight",key,values[key])
		ini.set_value("flight","panorama",true)
		ini.save(path)

func close_menu() -> void:
	save_settings()
	visible = false
	flight.apply_preferences()
	flight.sync_mouse_mode()
	get_tree().paused = false
	if flight.trial: flight.trial.view.show()

func _hot() -> void:
	if hot.text=="もう一度押してホットスタート":
		close_menu()
		get_tree().set_meta("tern_start","hot")
		get_tree().reload_current_scene()
	else:
		reset.text="冷間状態へリセット"
		hot.text="もう一度押してホットスタート"

func _reset() -> void:
	if hot: hot.text="ホットスタート"
	if reset.text == "もう一度押してリセット":
		close_menu()
		get_tree().reload_current_scene()
	else:
		reset.text = "もう一度押してリセット"
