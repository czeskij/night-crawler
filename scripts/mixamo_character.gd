## Postać ze szkieletem i animacjami z Mixamo (albo innego źródła z humanoidalnym szkieletem).
##
## Wszystko składa się w kodzie z plików w jednym folderze, według nazw:
##   model.fbx                — postać ze skórą (Mixamo: „With Skin”)
##   idle.fbx, walk.fbx, run.fbx                        — pętle ruchu
##   slash1.fbx, slash2.fbx, slash3.fbx, spin.fbx        — ciosy mieczem i Wir
##   shoot.fbx                                          — strzał z pistoletu
##   hit.fbx, death.fbx                                 — trafienie i śmierć
##   umbrella_hold.fbx        — poza prawej ręki trzymającej parasol (nakładana tylko na rękę)
## Każdy plik może być też .glb/.gltf. Brakujące animacje są pomijane; bez model.* gracz
## zostaje przy proceduralnej sylwetce (figure.gd). Animacje pobieraj „Without Skin”.
##
## Węzeł zachowuje się dla reszty gry jak figure.gd: patrzy w -Z, ma uchwyt na broń
## w lewej dłoni (weapon_holder) i parasol nad głową. Ścieżki animacji są
## przepinane na kości modelu po nazwie (prefiks „mixamorig:” jest ignorowany), a ruch
## bioder w poziomie jest wycinany, więc animacje nie muszą być pobrane „In Place”.
extends Node3D

const Figure = preload("res://scripts/figure.gd")

const EXTENSIONS := ["fbx", "glb", "gltf"]
const LOOPS := ["idle", "walk", "run"]
const ACTIONS := ["slash1", "slash2", "slash3", "spin", "shoot", "hit"]
## docelowy wzrost postaci w metrach (model jest skalowany do tej wysokości)
const TARGET_HEIGHT := 1.8
## prędkość, z jaką „idzie” animacja chodu/biegu, gdy nie da się jej odczytać z ruchu bioder
## (animacje „In Place”); od niej zależy tempo odtwarzania, żeby stopy nie ślizgały się po ziemi
const DEFAULT_WALK_ANIM_SPEED := 1.4
const DEFAULT_RUN_ANIM_SPEED := 3.8
## jak trzymana jest broń względem kości dłoni (Mixamo: oś Y kości biegnie wzdłuż palców);
## broń w figure.gd jest skierowana w -Z, więc obracamy ją wzdłuż palców
var weapon_grip := Transform3D(Basis.from_euler(Vector3(PI / 2.0, 0.0, 0.0)), Vector3(0.0, 0.08, 0.03))
## czasza parasola: nad głową, względem kości górnej części kręgosłupa (w metrach)
const UMBRELLA_OFFSET := Vector3(0.0, 0.85, 0.0)
## kości prawej ręki, na które nakładana jest poza „umbrella_hold”
const UMBRELLA_ARM_BONES := ["RightShoulder", "RightArm", "RightForeArm", "RightHand"]

var model: Node3D
var skeleton: Skeleton3D
var tree: AnimationTree
var weapon_holder: Node3D
var umbrella: Node3D
var model_scale := 1.0

var _anims := {}  # nazwa -> Animation
var _bone_by_key := {}  # znormalizowana nazwa kości -> prawdziwa nazwa
var _walk_anim_speed := DEFAULT_WALK_ANIM_SPEED
var _run_anim_speed := DEFAULT_RUN_ANIM_SPEED
var _stick: MeshInstance3D
var _right_hand := -1
var _phase := 0.0
var _dead := false


## Ścieżka do pliku `name` w folderze (z którymkolwiek obsługiwanym rozszerzeniem) albo "".
static func find_asset(dir: String, name: String) -> String:
	for ext in EXTENSIONS:
		var p := "%s/%s.%s" % [dir, name, ext]
		if ResourceLoader.exists(p):
			return p
	return ""


## Czy w folderze jest model postaci.
static func available(dir: String) -> bool:
	return find_asset(dir, "model") != ""


## Buduje postać z plików w `dir`; zwraca null, jeśli modelu nie ma albo nie ma w nim szkieletu.
static func create(dir: String, umbrella_color = null) -> Node3D:
	var path := find_asset(dir, "model")
	if path == "":
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		push_warning("Nie udało się wczytać modelu: " + path)
		return null
	var c = new()
	if not c._setup(scene.instantiate(), dir, umbrella_color):
		c.free()
		return null
	return c


func _setup(instance: Node, dir: String, umbrella_color) -> bool:
	model = instance as Node3D
	skeleton = _find(model, "Skeleton3D") as Skeleton3D
	if skeleton == null:
		push_warning("Model postaci nie ma szkieletu (Skeleton3D)")
		model.free()
		return false
	# Mixamo patrzy w +Z, gra zakłada -Z
	model.rotation.y = PI
	add_child(model)
	# animacje wbudowane w plik modelu nie są potrzebne — gra steruje wszystkim przez AnimationTree
	for ap in model.find_children("*", "AnimationPlayer", true, false):
		ap.queue_free()
	for i in skeleton.get_bone_count():
		_bone_by_key[_bone_key(skeleton.get_bone_name(i))] = skeleton.get_bone_name(i)
	_fit_height()

	for anim_name in LOOPS + ACTIONS + ["death", "umbrella_hold"]:
		var p := find_asset(dir, anim_name)
		if p != "":
			var a := _load_animation(p, anim_name)
			if a:
				_anims[anim_name] = a
	if not _anims.has("idle"):
		# bez animacji spoczynku postać stałaby w pozie T; zastępujemy ją pozą spoczynkową szkieletu
		_anims["idle"] = Animation.new()
	print("Postać Mixamo: %s, animacje: %s" % [model.scene_file_path, ", ".join(_anims.keys())])
	_build_tree()
	_build_attachments(umbrella_color)
	return true


static func _find(node: Node, cls: String) -> Node:
	if node.is_class(cls):
		return node
	for c in node.get_children():
		var f := _find(c, cls)
		if f:
			return f
	return null


## Nazwa kości bez prefiksu Mixamo („mixamorig:”, „mixamorig1_” itp.), małymi literami.
static func _bone_key(bone: String) -> String:
	var b := bone.to_lower()
	if b.begins_with("mixamorig"):
		b = b.substr(9)
		while b.length() > 0 and (b[0].is_valid_int() or b[0] == ":" or b[0] == "_"):
			b = b.substr(1)
	return b


func _bone(name: String) -> int:
	var real: String = _bone_by_key.get(_bone_key(name), "")
	return skeleton.find_bone(real) if real != "" else -1


## Pierwsza z kości, która istnieje w szkielecie (różne szkielety różnie nazywają kręgosłup).
func _first_bone(names: Array) -> int:
	for n in names:
		var b := _bone(n)
		if b >= 0:
			return b
	return -1


## Skaluje model do TARGET_HEIGHT (po siatkach, a bez siatek po kościach).
func _fit_height() -> void:
	var height := 0.0
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var xf := _xform_to(mi, model)
		var aabb: AABB = xf * (mi as MeshInstance3D).get_aabb()
		height = maxf(height, aabb.end.y)
	if height <= 0.01:
		var sk_xf := _xform_to(skeleton, model)
		for i in skeleton.get_bone_count():
			height = maxf(height, (sk_xf * skeleton.get_bone_global_rest(i).origin).y)
		height *= 1.07  # najwyższa kość to zwykle czubek głowy albo jej środek
	if height > 0.01:
		model_scale = TARGET_HEIGHT / height
		model.scale = Vector3.ONE * model_scale


static func _xform_to(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n and n != ancestor:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## Wczytuje pierwszą animację z pliku i przepina jej ścieżki na kości naszego modelu.
func _load_animation(path: String, anim_name: String) -> Animation:
	var scene := load(path) as PackedScene
	if scene == null:
		push_warning("Nie udało się wczytać animacji: " + path)
		return null
	var inst := scene.instantiate()
	var src: Animation = null
	for ap in inst.find_children("*", "AnimationPlayer", true, false):
		for n in (ap as AnimationPlayer).get_animation_list():
			if n != "RESET":
				src = (ap as AnimationPlayer).get_animation(n)
				break
		if src:
			break
	if src == null:
		push_warning("W pliku nie ma animacji: " + path)
		inst.free()
		return null
	var a := src.duplicate(true) as Animation
	inst.free()

	var sk_path := str(model.get_path_to(skeleton))
	var hips := ""
	for i in range(a.get_track_count() - 1, -1, -1):
		var p := a.track_get_path(i)
		# kość szkieletu („Skeleton3D:mixamorig_Hips”) albo, gdy plik bez skóry zaimportował
		# kości jako zwykłe węzły, ostatni węzeł ścieżki („mixamorig_Hips/mixamorig_Spine”)
		var bone_src := p.get_concatenated_subnames()
		if bone_src == "" and p.get_name_count() > 0:
			bone_src = p.get_name(p.get_name_count() - 1)
		var real: String = _bone_by_key.get(_bone_key(bone_src), "") if bone_src != "" else ""
		var t := a.track_get_type(i)
		if real == "" or t not in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D]:
			a.remove_track(i)
			continue
		a.track_set_path(i, NodePath("%s:%s" % [sk_path, real]))
		if t == Animation.TYPE_POSITION_3D and _bone_key(real) == "hips":
			hips = real
	if hips != "":
		var speed := _strip_root_motion(a, a.find_track(NodePath("%s:%s" % [sk_path, hips]), Animation.TYPE_POSITION_3D))
		if speed > 0.2:
			if anim_name == "walk":
				_walk_anim_speed = speed
			elif anim_name == "run":
				_run_anim_speed = speed
	a.loop_mode = Animation.LOOP_LINEAR if anim_name in LOOPS else Animation.LOOP_NONE
	return a


## Zeruje ruch bioder w poziomie (postać ma iść w miejscu, ruch robi gra).
## Zwraca prędkość, z jaką animacja przesuwała postać (w metrach na sekundę w skali gry).
func _strip_root_motion(a: Animation, track: int) -> float:
	var n := a.track_get_key_count(track)
	if n < 2:
		return 0.0
	var first: Vector3 = a.track_get_key_value(track, 0)
	var last: Vector3 = a.track_get_key_value(track, n - 1)
	for k in n:
		var v: Vector3 = a.track_get_key_value(track, k)
		a.track_set_key_value(track, k, Vector3(first.x, v.y, first.z))
	var dt := a.track_get_key_time(track, n - 1) - a.track_get_key_time(track, 0)
	if dt <= 0.0:
		return 0.0
	# pozycja kości jest w przestrzeni rodzica (szkieletu); przeliczamy na metry gry
	var sk_scale := _xform_to(skeleton, self).basis.get_scale().x
	return Vector2(last.x - first.x, last.z - first.z).length() * sk_scale / dt


func _anim_node(anim_name: String) -> AnimationNodeAnimation:
	var n := AnimationNodeAnimation.new()
	n.animation = anim_name if _anims.has(anim_name) else "idle"
	return n


## Drzewo: chód/bieg (BlendSpace1D wg prędkości) → poza ręki z parasolem → ciosy (OneShot) → śmierć.
func _build_tree() -> void:
	var lib := AnimationLibrary.new()
	for n in _anims:
		lib.add_animation(n, _anims[n])

	var bt := AnimationNodeBlendTree.new()
	var loco := AnimationNodeBlendSpace1D.new()
	loco.add_blend_point(_anim_node("idle"), 0.0)
	if _anims.has("walk"):
		loco.add_blend_point(_anim_node("walk"), 1.0)
	if _anims.has("run"):
		loco.add_blend_point(_anim_node("run"), 2.0)
	loco.min_space = 0.0
	loco.max_space = 2.0
	bt.add_node("loco", loco, Vector2(0, 0))
	bt.add_node("loco_speed", AnimationNodeTimeScale.new(), Vector2(200, 0))
	bt.connect_node("loco_speed", 0, "loco")
	var last := "loco_speed"

	if _anims.has("umbrella_hold"):
		var hold := AnimationNodeBlend2.new()
		hold.filter_enabled = true
		var sk_path := str(model.get_path_to(skeleton))
		for b in UMBRELLA_ARM_BONES:
			var real: String = _bone_by_key.get(_bone_key(b), "")
			if real != "":
				hold.set_filter_path(NodePath("%s:%s" % [sk_path, real]), true)
		bt.add_node("umbrella_pose", _anim_node("umbrella_hold"), Vector2(200, 200))
		bt.add_node("umbrella", hold, Vector2(400, 0))
		bt.connect_node("umbrella", 0, last)
		bt.connect_node("umbrella", 1, "umbrella_pose")
		last = "umbrella"

	var action := AnimationNodeOneShot.new()
	action.fadein_time = 0.04
	action.fadeout_time = 0.15
	bt.add_node("action_anim", _anim_node("idle"), Vector2(400, 200))
	bt.add_node("action_speed", AnimationNodeTimeScale.new(), Vector2(600, 200))
	bt.connect_node("action_speed", 0, "action_anim")
	bt.add_node("action", action, Vector2(600, 0))
	bt.connect_node("action", 0, last)
	bt.connect_node("action", 1, "action_speed")
	last = "action"

	if _anims.has("death"):
		bt.add_node("death_anim", _anim_node("death"), Vector2(600, 400))
		bt.add_node("death_seek", AnimationNodeTimeSeek.new(), Vector2(800, 400))
		bt.connect_node("death_seek", 0, "death_anim")
		bt.add_node("death", AnimationNodeBlend2.new(), Vector2(800, 0))
		bt.connect_node("death", 0, last)
		bt.connect_node("death", 1, "death_seek")
		last = "death"
	bt.connect_node("output", 0, last)

	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	add_child(tree)
	tree.root_node = tree.get_path_to(model)
	tree.add_animation_library("", lib)
	tree.tree_root = bt
	tree.active = true


func _build_attachments(umbrella_color) -> void:
	var hand := _bone("LeftHand")
	var att := BoneAttachment3D.new()
	att.bone_idx = maxi(hand, 0)
	skeleton.add_child(att)
	weapon_holder = Node3D.new()
	weapon_holder.name = "Weapon"
	weapon_holder.set_meta("skeletal", true)
	weapon_holder.transform = weapon_grip
	# broń ma mieć prawdziwe wymiary niezależnie od skali modelu
	weapon_holder.scale = Vector3.ONE / maxf(_xform_to(skeleton, self).basis.get_scale().x, 0.0001)
	att.add_child(weapon_holder)

	if umbrella_color == null:
		return
	# czasza trzyma się górnej części tułowia, a kij biegnie do prawej dłoni,
	# więc parasol zawsze zasłania twarz, niezależnie od tego, co robią ręce
	var spine := _first_bone(["Spine2", "UpperChest", "Chest", "Spine1", "Spine"])
	umbrella = Node3D.new()
	umbrella.name = "Umbrella"
	umbrella.top_level = true
	add_child(umbrella)
	Figure._build_umbrella(umbrella, umbrella_color)
	umbrella.set_meta("spine", spine)
	_right_hand = _bone("RightHand")
	if _right_hand >= 0:
		_stick = MeshInstance3D.new()
		_stick.name = "Stick"
		_stick.top_level = true
		var cm := CylinderMesh.new()
		cm.top_radius = 0.014
		cm.bottom_radius = 0.014
		cm.height = 1.0
		cm.radial_segments = 4
		cm.rings = 1
		_stick.mesh = cm
		_stick.material_override = Figure.mat(Color(0.1, 0.1, 0.1), 0.4, 0.6)
		add_child(_stick)


func _process(_delta: float) -> void:
	if umbrella == null or _dead:
		return
	var spine: int = umbrella.get_meta("spine")
	var anchor := global_position + Vector3(0, TARGET_HEIGHT * 0.75, 0)
	if spine >= 0:
		anchor = skeleton.global_transform * skeleton.get_bone_global_pose(spine).origin
	# czasza wisi nad głową, obrócona tak jak postać (bez przechyłów z animacji)
	umbrella.global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y), anchor + UMBRELLA_OFFSET)
	if _stick:
		var grip := skeleton.global_transform * skeleton.get_bone_global_pose(_right_hand).origin
		var top := umbrella.global_position + Vector3(0, Figure.UMB_TOP, 0)
		var len := top.distance_to(grip) + 0.08
		var up := (top - grip).normalized()
		_stick.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)).scaled(Vector3(1, len, 1)), (top + grip) * 0.5)


## Odpowiednik Figure.animate: ustawia chód/bieg wg prędkości i zwraca fazę kroków
## (do dźwięku kroków, tak samo jak w figure.gd).
func animate(speed: float, delta: float, walk_speed := 3.0, run_speed := 6.6) -> float:
	_phase = Figure.advance_phase(_phase, speed, delta, walk_speed, run_speed)
	if tree == null or _dead:
		return _phase
	# pozycja w BlendSpace: 0 = stoi, 1 = chód, 2 = bieg
	var blend := clampf(speed / walk_speed, 0.0, 1.0)
	if _anims.has("run"):
		blend += clampf((speed - walk_speed) / (run_speed - walk_speed), 0.0, 1.0)
	var current: float = tree.get("parameters/loco/blend_position")
	tree.set("parameters/loco/blend_position", lerpf(current, blend, 1.0 - exp(-12.0 * delta)))
	# tempo odtwarzania tak, żeby stopy nadążały za prawdziwą prędkością postaci
	var scale := 1.0
	if speed > 0.2:
		var anim_speed := _walk_anim_speed
		if blend > 1.0:
			anim_speed = lerpf(_walk_anim_speed, _run_anim_speed, blend - 1.0)
		scale = clampf(speed / anim_speed, 0.5, 2.5)
	tree.set("parameters/loco_speed/scale", scale)
	return _phase


func has_action(action_name: String) -> bool:
	return _anims.has(action_name)


## Odtwarza jednorazową animację (cios, strzał, trafienie), dopasowaną do `duration` sekund.
## Czas ciosu wyznacza gra (sword_combat.gd), animacja jest do niego rozciągana albo ściskana.
func play_action(action_name: String, duration := 0.0) -> void:
	if tree == null or _dead or not _anims.has(action_name):
		return
	var a: Animation = _anims[action_name]
	var bt := tree.tree_root as AnimationNodeBlendTree
	(bt.get_node("action_anim") as AnimationNodeAnimation).animation = action_name
	tree.set("parameters/action_speed/scale", a.length / duration if duration > 0.0 else 1.0)
	tree.set("parameters/action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


func play_death() -> void:
	if tree == null:
		return
	if _anims.has("death"):
		tree.set("parameters/action/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)
		tree.set("parameters/death_seek/seek_request", 0.0)
		tree.set("parameters/death/blend_amount", 1.0)
	_dead = true
	if umbrella:
		umbrella.visible = false
	if _stick:
		_stick.visible = false


func reset_pose() -> void:
	_dead = false
	if tree and _anims.has("death"):
		tree.set("parameters/death/blend_amount", 0.0)
	if umbrella:
		umbrella.visible = true
	if _stick:
		_stick.visible = true
