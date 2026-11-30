## Przeciwnik „Cień”: sylwetka w kapturze, czarna jak smoła, z żarzącym się konturem i oczami.
## Nie ma nóg — unosi się nad ziemią, spowity dymem, z którego sypią się czerwone drobiny.
## Wałęsa się wokół gracza; gdy go zobaczy, goni (szybciej niż marsz, wolniej niż bieg).
## Atak: zamach z ugiętym łokciem i rozbłyskiem oczu, potem błyskawiczne cięcie szponami
## z czerwonym śladem (na zmianę lewą i prawą ręką). Trafienie przerywa zamach.
extends CharacterBody3D

signal died(enemy: Node)

const Figure = preload("res://scripts/figure.gd")
const BODY_SHADER = preload("res://shaders/shadow_body.gdshader")

enum State { WANDER, CHASE, WINDUP, STRIKE, RECOVER, STAGGER, DEAD }

const MAX_HP := 70.0
const SIGHT := 22.0
## wałęsając się, Cień wybiera cele w tym promieniu od gracza: krąży w okolicy i powoli się zbliża
const PROWL_RADIUS := 12.0
const LOSE_SIGHT := 32.0
const WALK_SPEED := 1.5
const CHASE_SPEED := 4.4
const ATTACK_RANGE := 1.8
const STRIKE_REACH := 2.1
const DAMAGE := 15.0
const WINDUP_TIME := 0.5
const STRIKE_TIME := 0.16
const RECOVER_TIME := 0.55
const UPPER_ARM := 0.3
const FOREARM := 0.3
const CLAW_LEN := 0.32
## unoszenie nad ziemią (zamiast nóg)
const HOVER := 0.16
const TRAIL_LIFE := 0.2
const TRAIL_SUBSTEPS := 5

# Pozy prawej ręki: [obrót barku (x, y, z), zgięcie łokcia]; lewa jest lustrzana (y, z odwrócone).
const POSE_READY := [Vector3(0.75, 0.05, 0.15), 1.0]
const POSE_WINDUP := [Vector3(2.55, -0.65, 0.75), 1.5]
const POSE_SLASH := [Vector3(0.95, 1.05, -0.25), 0.08]
const POSE_STAGGER := [Vector3(-0.35, 0.0, 0.35), 0.4]

var target: Node3D  # gracz
var hp := MAX_HP
var state := State.WANDER
var visual: Node3D
var agent: NavigationAgent3D

var _t := 0.0
var _phase := 0.0
var _repath := 0.0
var _knock := Vector3.ZERO
var _flash := 0.0
var _struck := false
var _side := 1.0  # ręka bieżącego ataku: 1 = prawa, -1 = lewa
var _clock := 0.0
var _hover_t := 0.0
var _trail: Array = []
var _trail_mesh: ImmediateMesh
var _body_mat: ShaderMaterial
var _aura: Array[GPUParticles3D] = []
var _eye_mat: StandardMaterial3D
var _glow: OmniLight3D
var _overlay: StandardMaterial3D
var _meshes: Array[MeshInstance3D] = []


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 8
	collision_mask = 1 | 8
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.85
	shape.shape = cap
	shape.position.y = 0.92
	add_child(shape)

	visual = Figure.build(Color(0.05, 0.04, 0.055), null, false, true)
	visual.scale = Vector3.ONE * randf_range(1.02, 1.1)
	add_child(visual)
	_side = 1.0 if randf() < 0.5 else -1.0
	visual.set_meta("custom_arms", true)
	# bez nóg: unosi się, a dół płaszcza rozmywa się w dymie
	for leg in ["LegL", "LegR"]:
		(visual.get_node("Body/Pelvis/" + leg) as Node3D).visible = false
	for arm in ["ArmL", "ArmR"]:
		_build_claw_arm(visual.get_node("Body/Chest/" + arm) as Node3D)
	_body_mat = ShaderMaterial.new()
	_body_mat.shader = BODY_SHADER
	for n in visual.find_children("*", "MeshInstance3D", true, false):
		if not n.has_meta("claw"):
			(n as MeshInstance3D).material_override = _body_mat
	_build_aura()
	_build_trail()
	# oczy pod kapturem
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(0, 0, 0)
	_eye_mat.emission_enabled = true
	# czysta czerwień i umiarkowana jasność, żeby po palecie nie zrobiła się pomarańczowa
	_eye_mat.emission = Color(1.0, 0.04, 0.04)
	_eye_mat.emission_energy_multiplier = 2.2
	var chest := visual.get_node("Body/Chest") as Node3D
	for x in [-0.055, 0.055]:
		var eye := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.08, 0.045, 0.02)
		eye.mesh = bm
		eye.material_override = _eye_mat
		eye.position = Vector3(x * 1.2, 1.74, -0.17)
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chest.add_child(eye)
	# czerwona poświata: widać Cienia w ciemnym zaułku, a przy zamachu rozbłyska
	_glow = OmniLight3D.new()
	_glow.position = Vector3(0, 1.2, -0.5)
	_glow.light_color = Color(1.0, 0.08, 0.06)
	_glow.light_energy = 0.9
	_glow.omni_range = 3.2
	_glow.light_specular = 0.2
	visual.add_child(_glow)
	# wszystkie meshe postaci, żeby móc je rozbłysnąć na biało przy trafieniu
	_overlay = StandardMaterial3D.new()
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.albedo_color = Color(1, 1, 1, 0)
	for n in visual.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(n)

	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 0.5
	agent.radius = 0.5
	add_child(agent)
	_t = randf_range(0.5, 2.0)


## Trafienie: obrażenia, odrzut w kierunku `dir` i przerwanie ataku.
func hit(damage: float, dir: Vector3, knockback: float) -> void:
	if state == State.DEAD:
		return
	hp -= damage
	dir.y = 0.0
	_knock = dir.normalized() * knockback
	_flash = 1.0
	if hp <= 0.0:
		_die()
		return
	state = State.STAGGER
	_t = 0.22 + knockback * 0.03


func is_alive() -> bool:
	return state != State.DEAD


func _die() -> void:
	state = State.DEAD
	_t = 0.0
	collision_layer = 0
	collision_mask = 1
	for p in _aura:
		p.emitting = false
	# rozwianie: czarny dym z kilkoma czerwonymi iskrami
	for k in 2:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 0.85
		p.amount = 26 if k == 0 else 10
		p.lifetime = 0.9 if k == 0 else 0.6
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.3, 0.8, 0.3)
		p.direction = Vector3.UP
		p.spread = 60.0
		p.initial_velocity_min = 0.6
		p.initial_velocity_max = 2.4 if k == 0 else 4.0
		p.gravity = Vector3(0, 1.5 if k == 0 else -6.0, 0)
		var q := QuadMesh.new()
		q.size = Vector2(0.22, 0.22) if k == 0 else Vector2(0.06, 0.06)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		q.material = m
		p.mesh = q
		var g := Gradient.new()
		if k == 0:
			g.set_color(0, Color(0.02, 0.02, 0.03, 0.9))
			g.set_color(1, Color(0.02, 0.02, 0.03, 0.0))
		else:
			g.set_color(0, Color(1.0, 0.25, 0.1, 1.0))
			g.set_color(1, Color(0.6, 0.05, 0.02, 0.0))
		p.color_ramp = g
		p.position = Vector3(0, 0.9, 0)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		p.emitting = true


func _physics_process(delta: float) -> void:
	_t -= delta
	_flash = maxf(_flash - delta * 9.0, 0.0)
	_update_flash()

	_clock += delta
	if state == State.DEAD:
		_draw_trail()
		# kurczy się i zapada, potem znika
		var k := clampf(-_t / 0.45, 0.0, 1.0)
		visual.scale = Vector3(1.0 - k * 0.6, 1.0 - k, 1.0 - k * 0.6) * 1.05
		_eye_mat.emission_energy_multiplier = 2.2 * (1.0 - k)
		_glow.light_energy = 2.5 * (1.0 - k)
		_knock *= exp(-8.0 * delta)
		velocity = _knock
		move_and_slide()
		if _t < -1.0:
			died.emit(self)
			queue_free()
		return

	var to_player := Vector3.ZERO
	var dist := 999.0
	var player_ok: bool = target != null and target.get("alive") != false
	if player_ok:
		to_player = target.global_position - global_position
		to_player.y = 0.0
		dist = to_player.length()

	var move_dir := Vector3.ZERO
	var speed := 0.0
	match state:
		State.WANDER:
			if player_ok and dist < SIGHT:
				state = State.CHASE
			elif agent.is_navigation_finished() or _t <= 0.0:
				if _t <= 0.0:
					if player_ok:
						var a := randf() * TAU
						var r := randf_range(3.0, PROWL_RADIUS)
						agent.target_position = target.global_position + Vector3(sin(a), 0, cos(a)) * r
					else:
						var map := get_world_3d().navigation_map
						if NavigationServer3D.map_get_iteration_id(map) > 0:
							agent.target_position = NavigationServer3D.map_get_random_point(map, 1, true)
					_t = randf_range(2.5, 5.0)
			else:
				move_dir = _nav_dir()
				speed = WALK_SPEED
		State.CHASE:
			if not player_ok or dist > LOSE_SIGHT:
				state = State.WANDER
				_t = 0.0
			elif dist < ATTACK_RANGE:
				state = State.WINDUP
				_t = WINDUP_TIME
			else:
				_repath -= delta
				if _repath <= 0.0:
					_repath = 0.25
					agent.target_position = target.global_position
				move_dir = _nav_dir()
				# na wprost, gdy jest blisko (nawigacja omija zakręty zbyt ostrożnie)
				if dist < 4.0:
					move_dir = to_player.normalized()
				speed = CHASE_SPEED
		State.WINDUP:
			_face(to_player, delta, 10.0)
			if _t <= 0.0:
				state = State.STRIKE
				_t = STRIKE_TIME
				_struck = false
		State.STRIKE:
			move_dir = _forward()
			speed = 7.0
			# obrażenia w połowie cięcia, gdy szpony przechodzą przed Cieniem
			if not _struck and player_ok and _t < STRIKE_TIME * 0.6:
				_struck = true
				if dist < STRIKE_REACH and _forward().dot(to_player.normalized()) > 0.45:
					target.call("take_damage", DAMAGE, to_player.normalized())
			if _t <= 0.0:
				state = State.RECOVER
				_t = RECOVER_TIME
				_side = -_side
		State.RECOVER:
			if _t <= 0.0:
				state = State.CHASE
		State.STAGGER:
			if _t <= 0.0:
				state = State.CHASE if player_ok else State.WANDER

	_knock *= exp(-9.0 * delta)
	var want := move_dir * speed
	velocity.x = lerpf(velocity.x, want.x, 1.0 - exp(-10.0 * delta)) + _knock.x * (1.0 - exp(-10.0 * delta))
	velocity.z = lerpf(velocity.z, want.z, 1.0 - exp(-10.0 * delta)) + _knock.z * (1.0 - exp(-10.0 * delta))
	if state == State.STAGGER:
		velocity.x = _knock.x
		velocity.z = _knock.z
	velocity.y = -0.5 if is_on_floor() else velocity.y - 20.0 * delta
	move_and_slide()

	var flat := Vector2(velocity.x, velocity.z)
	if state == State.CHASE or state == State.WANDER:
		if flat.length() > 0.3:
			_face(Vector3(flat.x, 0, flat.y), delta, 10.0)
	var anim_speed := flat.length() if state in [State.WANDER, State.CHASE] else 0.0
	_phase = Figure.animate(visual, _phase, anim_speed, delta, 2.0, 5.0)
	_pose(delta)
	_draw_trail()


func _nav_dir() -> Vector3:
	if agent.is_navigation_finished():
		return Vector3.ZERO
	var d := agent.get_next_path_position() - global_position
	d.y = 0.0
	return d.normalized() if d.length() > 0.05 else Vector3.ZERO


func _forward() -> Vector3:
	return Vector3(-sin(visual.rotation.y), 0, -cos(visual.rotation.y))


func _face(dir: Vector3, delta: float, rate: float) -> void:
	if dir.length() < 0.01:
		return
	visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-rate * delta))


## Pozy rąk nakładane na animację „chodu” (unoszenia): gotowość ze szponami do przodu,
## zamach, cięcie (z próbkowaniem śladu kilka razy na klatkę), odrzut przy trafieniu.
func _pose(delta: float) -> void:
	var body := visual.get_node("Body") as Node3D
	var chest := body.get_node("Chest") as Node3D
	var eye := 1.0
	var k := 1.0 - exp(-14.0 * delta)
	# unoszenie się i lekkie kołysanie zamiast kroków
	_hover_t += delta
	body.position.y = HOVER + sin(_hover_t * 2.3) * 0.04
	var active := "ArmR" if _side > 0.0 else "ArmL"
	var idle := "ArmL" if _side > 0.0 else "ArmR"

	match state:
		State.WINDUP:
			var f := 1.0 - _t / WINDUP_TIME
			var e := 1.0 - pow(1.0 - clampf(f * 1.6, 0.0, 1.0), 3.0)
			_set_arm(active, _lerp_pose(POSE_READY, POSE_WINDUP, e))
			_blend_arm(idle, POSE_READY, k)
			body.rotation.x = lerpf(body.rotation.x, 0.12, k)
			chest.rotation.y = lerpf(chest.rotation.y, -0.5 * _side, k)
			# oczy rozbłyskują, ostatnie 0,15 s migają — sygnał do uniku
			eye = 1.0 + 2.0 * f
			if _t < 0.15 and fmod(_t, 0.06) < 0.03:
				eye = 0.4
		State.STRIKE:
			var t_prev := clampf(1.0 - (_t + delta) / STRIKE_TIME, 0.0, 1.0)
			var t_now := clampf(1.0 - _t / STRIKE_TIME, 0.0, 1.0)
			for i in TRAIL_SUBSTEPS:
				var f := lerpf(t_prev, t_now, float(i + 1) / TRAIL_SUBSTEPS)
				# rwane: gwałtowny start, ostre hamowanie
				var e := 1.0 - pow(1.0 - f, 4.0)
				_set_arm(active, _lerp_pose(POSE_WINDUP, POSE_SLASH, e))
				chest.rotation.y = lerpf(-0.5 * _side, 0.55 * _side, e)
				_push_trail(active, _clock - delta * (1.0 - float(i + 1) / TRAIL_SUBSTEPS))
			_blend_arm(idle, POSE_READY, k)
			body.rotation.x = lerpf(body.rotation.x, -0.25, k)
			eye = 3.0
		State.RECOVER:
			_blend_arm(active, POSE_READY, 1.0 - exp(-5.0 * delta))
			_blend_arm(idle, POSE_READY, k)
			chest.rotation.y = lerpf(chest.rotation.y, 0.0, 1.0 - exp(-5.0 * delta))
		State.STAGGER:
			_blend_arm("ArmL", POSE_STAGGER, k)
			_blend_arm("ArmR", POSE_STAGGER, k)
			body.rotation.x = lerpf(body.rotation.x, 0.3, k)
		_:
			# w ruchu: szpony wysunięte przed siebie, lekko drgają
			var tw := sin(_clock * 9.0) * 0.06
			_blend_arm("ArmL", [POSE_READY[0] + Vector3(tw, 0, 0), POSE_READY[1]], k)
			_blend_arm("ArmR", [POSE_READY[0] - Vector3(tw, 0, 0), POSE_READY[1]], k)
	_eye_mat.emission_energy_multiplier = 2.2 * minf(eye, 2.0)
	_glow.light_energy = 0.9 * eye
	_body_mat.set_shader_parameter("boost", (eye - 1.0) * 1.2)


func _lerp_pose(a: Array, b: Array, f: float) -> Array:
	return [(a[0] as Vector3).lerp(b[0], f), lerpf(a[1], b[1], f)]


## Ustawia pozę ręki (prawej wprost, lewej w lustrze).
func _set_arm(arm_name: String, pose: Array) -> void:
	var arm := visual.get_node("Body/Chest/" + arm_name) as Node3D
	var r: Vector3 = pose[0]
	if arm_name == "ArmL":
		r = Vector3(r.x, -r.y, -r.z)
	arm.rotation = r
	(arm.get_node("End/Elbow") as Node3D).rotation.x = pose[1]


func _blend_arm(arm_name: String, pose: Array, k: float) -> void:
	var arm := visual.get_node("Body/Chest/" + arm_name) as Node3D
	var r: Vector3 = pose[0]
	if arm_name == "ArmL":
		r = Vector3(r.x, -r.y, -r.z)
	arm.rotation = arm.rotation.lerp(r, k)
	var elbow := arm.get_node("End/Elbow") as Node3D
	elbow.rotation.x = lerpf(elbow.rotation.x, pose[1], k)


## Ręka z łokciem: ramię, przedramię i trzy żarzące się szpony.
func _build_claw_arm(arm: Node3D) -> void:
	for c in arm.get_children():
		arm.remove_child(c)
		c.free()
	var tmp := StandardMaterial3D.new()
	Figure._mesh(arm, Figure._cyl(0.06, 0.05, UPPER_ARM, 6), tmp, Vector3(0, -UPPER_ARM * 0.5, 0))
	var end := Node3D.new()
	end.name = "End"
	end.position.y = -UPPER_ARM
	arm.add_child(end)
	var elbow := Node3D.new()
	elbow.name = "Elbow"
	end.add_child(elbow)
	Figure._mesh(elbow, Figure._cyl(0.05, 0.035, FOREARM, 6), tmp, Vector3(0, -FOREARM * 0.5, 0))
	var hand := Node3D.new()
	hand.name = "Hand"
	hand.position.y = -FOREARM
	elbow.add_child(hand)
	var claw_mat := StandardMaterial3D.new()
	claw_mat.albedo_color = Color(0.25, 0.02, 0.03)
	claw_mat.emission_enabled = true
	claw_mat.emission = Color(1.0, 0.08, 0.06)
	claw_mat.emission_energy_multiplier = 0.9
	for i in 3:
		var x := (i - 1) * 0.035
		var claw := Figure._mesh(hand, Figure._box(Vector3(0.018, CLAW_LEN, 0.025)), claw_mat,
			Vector3(x, -CLAW_LEN * 0.5, -0.01), Vector3(0.12, 0, (i - 1) * -0.18))
		claw.set_meta("claw", true)
		claw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Dym wokół postaci (zostaje w świecie, więc w ruchu ciągnie się za Cieniem) i żarzące się drobiny.
func _build_aura() -> void:
	# 0: dym wokół całej postaci, 1: gęsty dym u dołu (płaszcz rozpływa się w ciemności), 2: drobiny
	for k in 3:
		var p := GPUParticles3D.new()
		var smoke := k < 2
		p.amount = [30, 22, 8][k]
		p.lifetime = [1.2, 0.9, 0.9][k]
		p.preprocess = 1.0
		p.local_coords = false
		p.position = Vector3(0, [0.95, 0.3, 0.9][k], 0)
		p.visibility_aabb = AABB(Vector3(-3, -2, -3), Vector3(6, 5, 6))
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ParticleProcessMaterial.new()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		m.emission_box_extents = [Vector3(0.3, 0.7, 0.3), Vector3(0.38, 0.15, 0.38), Vector3(0.35, 0.7, 0.35)][k]
		m.direction = Vector3.UP
		m.spread = 35.0
		m.initial_velocity_min = 0.2
		m.initial_velocity_max = 0.7 if smoke else 1.2
		m.gravity = Vector3(0, 0.4 if smoke else 0.8, 0)
		m.damping_min = 0.5
		m.damping_max = 1.0
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.6 if smoke else 1.0))
		curve.add_point(Vector2(1, 1.8 if smoke else 0.0))
		var ct := CurveTexture.new()
		ct.curve = curve
		m.scale_curve = ct
		var g := Gradient.new()
		if smoke:
			g.set_color(0, Color(0.01, 0.0, 0.015, 0.0))
			g.add_point(0.15, Color(0.01, 0.0, 0.015, 0.9))
			g.add_point(0.6, Color(0.02, 0.0, 0.03, 0.6))
			g.set_color(g.get_point_count() - 1, Color(0.02, 0.0, 0.03, 0.0))
		else:
			g.set_color(0, Color(1.0, 0.15, 0.1, 1.0))
			g.set_color(1, Color(0.5, 0.02, 0.05, 0.0))
		var gt := GradientTexture1D.new()
		gt.gradient = g
		m.color_ramp = gt
		p.process_material = m
		var q := QuadMesh.new()
		q.size = Vector2(0.7, 0.7) if smoke else Vector2(0.05, 0.05)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		if smoke:
			var tex := GradientTexture2D.new()
			tex.fill = GradientTexture2D.FILL_RADIAL
			tex.fill_from = Vector2(0.5, 0.5)
			tex.fill_to = Vector2(1.0, 0.5)
			var g2 := Gradient.new()
			g2.set_color(0, Color(1, 1, 1, 1))
			g2.set_color(1, Color(1, 1, 1, 0))
			tex.gradient = g2
			mat.albedo_texture = tex
		else:
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		q.material = mat
		p.draw_pass_1 = q
		add_child(p)
		_aura.append(p)


func _build_trail() -> void:
	_trail_mesh = ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _trail_mesh
	mi.top_level = true
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	mi.material_override = m
	add_child(mi)


func _push_trail(arm_name: String, time: float) -> void:
	var hand := visual.get_node("Body/Chest/" + arm_name + "/End/Elbow/Hand") as Node3D
	var xf := hand.global_transform
	# ślad sięga trochę dalej niż szpony, jak podmuch cięcia
	_trail.append([xf * Vector3(0, -0.05, 0), xf * Vector3(0, -CLAW_LEN - 0.35, 0), time])


func _draw_trail() -> void:
	while _trail.size() > 0 and _clock - float(_trail[0][2]) > TRAIL_LIFE:
		_trail.pop_front()
	_trail_mesh.clear_surfaces()
	if _trail.size() < 2:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for s in _trail:
		var life := 1.0 - clampf((_clock - float(s[2])) / TRAIL_LIFE, 0.0, 1.0)
		var tip: Vector3 = s[1]
		var base: Vector3 = tip.lerp(s[0], life)
		_trail_mesh.surface_set_color(Color(0.9, 0.02, 0.03, life * life * 0.2))
		_trail_mesh.surface_add_vertex(base)
		_trail_mesh.surface_set_color(Color(1.0, 0.04, 0.04, life * life * 0.9))
		_trail_mesh.surface_add_vertex(tip)
	_trail_mesh.surface_end()


func _update_flash() -> void:
	if _flash > 0.0:
		_overlay.albedo_color.a = _flash * 0.85
		for m in _meshes:
			m.material_overlay = _overlay
	elif _meshes.size() > 0 and _meshes[0].material_overlay != null:
		for m in _meshes:
			m.material_overlay = null
