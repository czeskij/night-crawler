## Serduszko upuszczone przez pokonanego Cienia: pikselowe (z sześcianików) serce, które
## unosi się chwilę nad ziemią, obraca i pulsuje. Pod koniec miga i rozwiewa się.
## Gracz podnosi je, podchodząc blisko — o ile nie ma pełnego zdrowia.
extends Node3D

## ułamek maksymalnego zdrowia, który odnawia serduszko
const HEAL := 0.25
const LIFETIME := 9.0
## ostatnie sekundy: miganie, ostatnia: zanikanie
const BLINK_TIME := 2.5
const FADE_TIME := 0.8
const PICKUP_DIST := 1.5
const HOVER := 1.0
const VOXEL := 0.1
const PATTERN := [
	".XX.XX.",
	"XXXXXXX",
	"XXXXXXX",
	".XXXXX.",
	"..XXX..",
	"...X...",
]

var player: Node3D

var _age := 0.0
var _taken := false
var _pivot: Node3D
var _mat: StandardMaterial3D
var _glow: OmniLight3D


func _ready() -> void:
	_pivot = Node3D.new()
	add_child(_pivot)
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.9, 0.12, 0.3)
	_mat.emission_enabled = true
	_mat.emission = Color(1.0, 0.2, 0.4)
	_mat.emission_energy_multiplier = 0.9
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var box := BoxMesh.new()
	box.size = Vector3.ONE * VOXEL
	var w: int = PATTERN[0].length()
	var h: int = PATTERN.size()
	for row in h:
		for col in w:
			if PATTERN[row][col] != "X":
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = box
			mi.material_override = _mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = Vector3((col - (w - 1) * 0.5) * VOXEL, ((h - 1) * 0.5 - row) * VOXEL, 0)
			_pivot.add_child(mi)
	# różowa poświata, żeby serduszko było widać w ciemnym zaułku
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.3, 0.45)
	_glow.light_energy = 1.0
	_glow.omni_range = 3.0
	_glow.light_specular = 0.1
	_pivot.add_child(_glow)
	_pivot.position.y = 0.3
	_pivot.scale = Vector3.ONE * 0.01


func _physics_process(delta: float) -> void:
	_age += delta
	if _taken:
		return
	# wyskakuje z dymu, potem łagodnie się unosi; zwrócone do kamery, lekko się kołysze
	var rise := 1.0 - pow(1.0 - clampf(_age / 0.5, 0.0, 1.0), 3.0)
	var bob := sin(_age * 2.6) * 0.06
	_pivot.position.y = lerpf(0.3, HOVER, rise) + bob
	# kamera żyje w SubViewporcie widoku pikselowego — gracz trzyma do niej referencję
	var cam: Camera3D = player.get("camera") if player else null
	if cam == null:
		cam = get_viewport().get_camera_3d()
	var yaw := 0.0
	var pitch := 0.0
	if cam:
		var to_cam := cam.global_position - _pivot.global_position
		yaw = atan2(to_cam.x, to_cam.z)
		pitch = atan2(to_cam.y, Vector2(to_cam.x, to_cam.z).length())
	_pivot.rotation = Vector3(-pitch, yaw + sin(_age * 2.0) * 0.5, 0)
	var pulse := 1.0 + 0.08 * maxf(sin(_age * 7.0), 0.0)
	var left := LIFETIME - _age
	var alpha := 1.0
	if left < FADE_TIME:
		alpha = clampf(left / FADE_TIME, 0.0, 1.0)
	_pivot.scale = Vector3.ONE * maxf(rise * pulse * lerpf(0.6, 1.0, alpha), 0.01)
	var visible_now := true
	if left < BLINK_TIME and left >= FADE_TIME:
		# miga coraz szybciej
		var rate := lerpf(4.0, 12.0, 1.0 - (left - FADE_TIME) / (BLINK_TIME - FADE_TIME))
		visible_now = fmod(_age * rate, 1.0) < 0.6
	_pivot.visible = visible_now
	_mat.albedo_color.a = alpha
	_glow.light_energy = 1.0 * alpha
	if left <= 0.0:
		queue_free()
		return

	if player and player.get("alive") and float(player.get("hp")) < float(player.get("MAX_HP")):
		var d := player.global_position - global_position
		d.y = 0.0
		if d.length() < PICKUP_DIST:
			_take()


func _take() -> void:
	_taken = true
	player.call("heal", HEAL * float(player.get("MAX_HP")))
	_pivot.visible = false
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.9
	p.amount = 16
	p.lifetime = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.15
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.5
	p.gravity = Vector3(0, 1.0, 0)
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	q.material = m
	p.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.35, 0.5, 1.0))
	g.set_color(1, Color(1.0, 0.1, 0.3, 0.0))
	p.color_ramp = g
	p.position = _pivot.position
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.emitting = true
	get_tree().create_timer(0.8).timeout.connect(queue_free)
