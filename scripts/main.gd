## Punkt wejścia: buduje miasto, piecze nawigację, tworzy gracza, kamerę, pogodę i HUD.
extends Node3D

const CityGenerator = preload("res://scripts/city_generator.gd")
const Player = preload("res://scripts/player.gd")
const CameraRig = preload("res://scripts/camera_rig.gd")
const Weather = preload("res://scripts/weather.gd")
const Npc = preload("res://scripts/npc.gd")
const PixelView = preload("res://scripts/pixel_view.gd")
const Figure = preload("res://scripts/figure.gd")
const EnemyDirector = preload("res://scripts/enemy_director.gd")

const CITY_SEED := 7331
const NPC_COUNT := 28

var env: Environment
var moon: DirectionalLight3D
var city: CityGenerator
var player: CharacterBody3D
var rig: Node3D
var view: CanvasLayer
var hud: Label
var help: Label
var marker_mat: StandardMaterial3D
var director: Node3D
var hp_fill: ColorRect
var hp_back: ColorRect
var vignette: ColorRect
var _hitstop_until := 0
var _toast := ""
var _toast_time := 0.0

# tryb testowy: --shot=ścieżka.png --frames=N --walk=x,z
var _shot_path := ""
var _shot_frames := 0
var _frame := 0


func _ready() -> void:
	_parse_args()
	_setup_input()
	_setup_environment()

	var nav := NavigationRegion3D.new()
	add_child(nav)
	var deco := Node3D.new()
	add_child(deco)

	var t0 := Time.get_ticks_msec()
	city = CityGenerator.new()
	city.build(nav, deco, CITY_SEED)
	var t1 := Time.get_ticks_msec()
	_bake_navigation(nav)
	print("Miasto: %d ms, nawigacja: %d ms" % [t1 - t0, Time.get_ticks_msec() - t1])

	player = Player.new()
	player.position = city.player_spawn
	player.add_to_group("walkers")
	add_child(player)
	player.connect("avatar_changed", _show_toast)
	if has_meta("weapon"):
		player.weapon = get_meta("weapon")
		Figure.set_weapon(player.visual, player.weapon)

	var rng := RandomNumberGenerator.new()
	rng.seed = CITY_SEED + 1
	for i in mini(NPC_COUNT, city.spawn_points.size()):
		var npc := Npc.new()
		npc.setup(rng)
		npc.position = city.spawn_points[rng.randi() % city.spawn_points.size()] + Vector3(0, 0.1, 0)
		npc.add_to_group("walkers")
		add_child(npc)

	view = PixelView.new()
	add_child(view)

	rig = CameraRig.new()
	rig.view = view
	rig.target = player
	add_child(rig)
	rig.snap()
	if has_meta("dist"):
		rig.distance = get_meta("dist")
		rig.distance_target = get_meta("dist")
	if has_meta("yaw"):
		rig.yaw_target = get_meta("yaw")
		rig.rotation.y = get_meta("yaw")
	rig.ground_clicked.connect(_on_ground_clicked)
	player.camera = rig.camera
	rig.attack_clicked.connect(func(point) -> void:
		if not player.attack_at(point):
			_show_toast("atak: wybierz miecz (1) albo pistolet (2)"))
	player.combat.impact.connect(rig.shake)
	player.gun.impact.connect(rig.shake)
	player.combat.hit_landed.connect(_on_hit_landed)
	player.gun.hit_landed.connect(_on_hit_landed)

	director = EnemyDirector.new()
	director.player = player
	if has_meta("no_enemies"):
		director.max_enemies = 0
	add_child(director)

	var weather := Weather.new()
	weather.moon = moon
	weather.environment = env
	weather.follow = player
	add_child(weather)

	_setup_hud()
	player.connect("health_changed", _on_health_changed)
	player.connect("died", func() -> void: _show_toast("Cienie cię dopadły…"))
	player.connect("respawned", func() -> void: _show_toast("wracasz na ulicę"))
	marker_mat = StandardMaterial3D.new()
	marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	marker_mat.albedo_color = Color(0.5, 0.9, 1.0, 0.9)


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot_path = a.substr(7)
		elif a.begins_with("--frames="):
			_shot_frames = int(a.substr(9))
		elif a.begins_with("--dist="):
			set_meta("dist", float(a.substr(7)))
		elif a.begins_with("--yaw="):
			set_meta("yaw", deg_to_rad(float(a.substr(6))))
		elif a.begins_with("--seq="):
			set_meta("seq", int(a.substr(6)))
		elif a.begins_with("--seq-step="):
			set_meta("seq_step", int(a.substr(11)))
		elif a.begins_with("--combo="):
			# zrzut w trakcie combo: klatki kliknięć oddzielone przecinkami, "s" = Wir
			set_meta("combo", a.substr(8).split(","))
		elif a.begins_with("--enemy-near="):
			# przeciwnicy od razu obok gracza (do testów walki)
			set_meta("enemy_near", int(a.substr(13)))
		elif a == "--stats":
			set_meta("stats", true)
		elif a == "--procedural":
			# gracz jako proceduralna sylwetka, nawet jeśli jest model z Mixamo
			get_tree().root.set_meta("procedural_player", true)
		elif a == "--clean":
			# zrzuty do README: bez pomocy i HUD-u
			set_meta("clean", true)
		elif a == "--no-enemies":
			set_meta("no_enemies", true)
		elif a == "--run":
			set_meta("run", true)
		elif a.begins_with("--weapon="):
			set_meta("weapon", int(a.substr(9)))
		elif a.begins_with("--walk="):
			var parts := a.substr(7).split(",")
			set_meta("walk", Vector3(float(parts[0]), 0, float(parts[1])))


func _add_key(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _setup_input() -> void:
	_add_key("move_up", [KEY_W, KEY_UP])
	_add_key("move_down", [KEY_S, KEY_DOWN])
	_add_key("move_left", [KEY_A, KEY_LEFT])
	_add_key("move_right", [KEY_D, KEY_RIGHT])
	_add_key("run", [KEY_SHIFT])
	_add_key("rotate_left", [KEY_Q])
	_add_key("rotate_right", [KEY_E])
	_add_key("flashlight", [KEY_F])
	_add_key("toggle_help", [KEY_H, KEY_F1])
	_add_key("toggle_fog", [KEY_V])
	_add_key("toggle_palette", [KEY_P])
	_add_key("umbrella_color", [KEY_U])
	_add_key("skill", [KEY_SPACE])
	_add_key("weapon_1", [KEY_1])
	_add_key("weapon_2", [KEY_2])
	_add_key("fullscreen", [KEY_F11])


func _setup_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.012, 0.016, 0.03)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.32, 0.5)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	env.ssr_enabled = true
	# render jest w niskiej rozdzielczości (pixel art), więc efekty ekranowe są tanie;
	# SSR zostaje dla mokrych odbić, SSAO przy tej skali tylko brudzi obraz
	env.ssr_max_steps = 32
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.3
	env.ssao_enabled = false
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.2
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.set_glow_level(0, 1.0)
	env.set_glow_level(2, 1.0)
	env.set_glow_level(4, 0.6)
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.065, 0.1)
	env.fog_density = 0.004
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_albedo = Color(0.8, 0.85, 0.95)
	env.volumetric_fog_anisotropy = 0.5
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_detail_spread = 1.5
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	moon = DirectionalLight3D.new()
	moon.rotation = Vector3(deg_to_rad(-55), deg_to_rad(25), 0)
	moon.light_color = Color(0.55, 0.65, 1.0)
	moon.light_energy = 0.25
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 90.0
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.light_volumetric_fog_energy = 0.3
	add_child(moon)


func _bake_navigation(region: NavigationRegion3D) -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.5
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.25
	nm.filter_baking_aabb = city.walk_bounds()
	region.navigation_mesh = nm
	region.bake_navigation_mesh(false)


func _setup_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(6, 4)
	hud.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.8))
	hud.add_theme_font_size_override("font_size", 10)
	layer.add_child(hud)
	help = Label.new()
	help.position = Vector2(6, 20)
	help.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0, 0.85))
	help.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	help.add_theme_font_size_override("font_size", 10)
	help.add_theme_constant_override("line_spacing", -2)
	help.text = "LPM – idź (przytrzymaj, by prowadzić)\nPPM – cięcie (combo 3 cięć) / strzał\nSpacja – Wir (obrót z mieczem)\nWASD / strzałki – ruch\nShift – bieg\nQ / E – obrót kamery\nKółko – przybliżenie\nF – latarka\n1 / 2 – miecz / pistolet\nU – kolor parasola\nV – mgła wolumetryczna\nP – paleta kolorów\nF11 – pełny ekran\nH – ukryj pomoc"
	layer.add_child(help)
	if has_meta("clean"):
		hud.visible = false
		help.visible = false

	# pasek życia w lewym dolnym rogu
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	hp_back = ColorRect.new()
	hp_back.color = Color(0.05, 0.05, 0.08, 0.8)
	hp_back.anchor_top = 1.0
	hp_back.anchor_bottom = 1.0
	hp_back.offset_left = 8
	hp_back.offset_right = 110
	hp_back.offset_top = -14
	hp_back.offset_bottom = -8
	hp_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hp_back)
	hp_fill = ColorRect.new()
	hp_fill.color = Color(0.85, 0.12, 0.15)
	hp_fill.position = Vector2(1, 1)
	hp_fill.size = Vector2(100, 4)
	hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_back.add_child(hp_fill)
	# czerwony błysk przy obrażeniach
	vignette = ColorRect.new()
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.color = Color(0.7, 0.0, 0.05, 0.0)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vignette)


func _on_health_changed(hp: float, max_hp: float, damaged: bool) -> void:
	hp_fill.size.x = 100.0 * hp / max_hp
	if damaged:
		vignette.color.a = 0.35
		var tw := vignette.create_tween()
		tw.tween_property(vignette, "color:a", 0.0, 0.4)
		rig.shake(0.6)


## Trafienie przeciwnika: na ułamek sekundy zatrzymuje grę (hitstop), żeby cios „siadł”.
func _on_hit_landed(strength: float) -> void:
	rig.shake(0.25 + strength * 0.4)
	# zegar systemowy, bo czas gry jest właśnie prawie zatrzymany
	_hitstop_until = maxi(_hitstop_until, Time.get_ticks_msec() + int(30.0 + 40.0 * strength))
	Engine.time_scale = 0.05


func _show_toast(msg: String) -> void:
	_toast = msg
	_toast_time = 2.0


func _on_ground_clicked(pos: Vector3, is_new: bool) -> void:
	player.set_destination(pos)
	if is_new:
		_spawn_marker(pos)


func _spawn_marker(pos: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.3
	tm.outer_radius = 0.38
	ring.mesh = tm
	var m := marker_mat.duplicate() as StandardMaterial3D
	ring.material_override = m
	ring.position = pos + Vector3(0, 0.08, 0)
	ring.scale = Vector3(1, 0.2, 1)
	add_child(ring)
	var tw := ring.create_tween().set_parallel()
	tw.tween_property(ring, "scale", Vector3(2.2, 0.2, 2.2), 0.5)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.5)
	tw.chain().tween_callback(ring.queue_free)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("flashlight"):
		player.toggle_flashlight()
	elif event.is_action_pressed("toggle_help"):
		help.visible = not help.visible
	elif event.is_action_pressed("toggle_fog"):
		env.volumetric_fog_enabled = not env.volumetric_fog_enabled
	elif event.is_action_pressed("skill"):
		var point = rig.mouse_to_ground(get_viewport().get_mouse_position())
		if player.weapon != Figure.Weapon.SWORD:
			_show_toast("Wir: wybierz miecz (1)")
		elif not player.skill_at(point):
			_show_toast("Wir: odnowienie")
	elif event.is_action_pressed("umbrella_color"):
		player.cycle_umbrella_color()
	elif event.is_action_pressed("weapon_1"):
		player.select_weapon(Figure.Weapon.SWORD)
	elif event.is_action_pressed("weapon_2"):
		player.select_weapon(Figure.Weapon.PISTOL)
	elif event.is_action_pressed("toggle_palette"):
		view.palette_enabled = not view.palette_enabled
	elif event.is_action_pressed("fullscreen"):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_tree().quit()


func _process(delta: float) -> void:
	if Engine.time_scale < 1.0 and Time.get_ticks_msec() >= _hitstop_until:
		Engine.time_scale = 1.0
	RenderingServer.global_shader_parameter_set("player_position", player.global_position + Vector3(0, 1.0, 0))
	_toast_time -= delta
	hud.text = "FPS %d   ·   pokonane Cienie: %d" % [Engine.get_frames_per_second(), director.killed]
	if player.weapon == Figure.Weapon.SWORD:
		var cd: float = player.combat.spin_cooldown
		hud.text += "   ·   Wir: " + ("gotowy" if cd <= 0.0 else "%.1f s" % cd)
	if _toast_time > 0.0:
		hud.text += "   ·   " + _toast

	_frame += 1
	if _frame == 30 and has_meta("walk"):
		player.set_destination(get_meta("walk"))
		if has_meta("run"):
			Input.action_press("run")
	# --stats: co 5 s ilu Cieni jest blisko gracza
	if has_meta("stats") and _frame % 500 == 0:
		var near := 0
		var mid := 0
		var all := 0
		for e in get_tree().get_nodes_in_group("enemies"):
			all += 1
			var d: float = e.global_position.distance_to(player.global_position)
			if d < 15.0:
				near += 1
			elif d < 30.0:
				mid += 1
		print("t=%ds Cienie: <15 m %d, 15–30 m %d, razem %d, HP %d" % [_frame / 100, near, mid, all, player.hp])
	if _frame == 20 and has_meta("enemy_near"):
		for i in int(get_meta("enemy_near")):
			var ang := TAU * i / maxf(get_meta("enemy_near"), 1.0)
			var e: Node = director.spawn(player.global_position + Vector3(sin(ang), 0, -cos(ang)) * 4.5)
			e.set("state", 1)  # od razu w pościgu
	if has_meta("combo"):
		for c in get_meta("combo"):
			# w teście celujemy w najbliższego przeciwnika, jeśli jest
			var aim = null
			var best := 1e9
			for e in get_tree().get_nodes_in_group("enemies"):
				var d: float = e.global_position.distance_to(player.global_position)
				if d < best:
					best = d
					aim = e.global_position
			if c.begins_with("s") and _frame == int(c.substr(1)):
				player.skill_at(aim)
			elif c.is_valid_int() and _frame == int(c):
				player.attack_at(aim)
	# --seq=N: N kolejnych zrzutów co 3 klatki (podgląd cyklu animacji)
	if _shot_path != "" and has_meta("seq"):
		var i := _frame - maxi(_shot_frames, 5)
		if i >= 0 and i % int(get_meta("seq_step", 3)) == 0:
			var path := _shot_path.replace(".png", "_%02d.png" % (i / int(get_meta("seq_step", 3))))
			get_viewport().get_texture().get_image().save_png(path)
			if i / int(get_meta("seq_step", 3)) >= int(get_meta("seq")) - 1:
				get_tree().quit()
		return
	if _shot_path != "" and _frame == maxi(_shot_frames, 5):
		var img := get_viewport().get_texture().get_image()
		img.save_png(_shot_path)
		print("Zapisano zrzut: ", _shot_path, "  gracz: ", player.global_position)
		get_tree().quit()
