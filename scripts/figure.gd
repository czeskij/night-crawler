## Prosta proceduralna sylwetka: płaszcz, nogi i ręce na zawiasach, opcjonalnie parasol,
## kaptur zamiast twarzy i broń (miecz, pistolet albo strzelba) w wolnej, lewej ręce.
## Postać patrzy w -Z; prawa ręka (+X) trzyma parasol, lewa (-X) broń.
extends RefCounted

const HIP_Y := 0.86
const THIGH_LEN := 0.43
const SHIN_LEN := 0.42
const LEG_LEN := THIGH_LEN + SHIN_LEN
## talia: zawiasy pół płaszcza; płaszcz sięga do połowy łydki
const WAIST_Y := 1.0
const COAT_LEN := 0.72
const SHOULDER := Vector3(0.24, 1.42, 0.0)
const ARM_LEN := 0.56
## kąt uniesienia ręki trzymającej parasol (obrót wokół X, dodatni = do przodu)
const UMBRELLA_ARM := 0.7
## środek czaszy parasola: nad głową, żeby z kamery nigdy nie było widać twarzy
const CANOPY_POS := Vector3(0.03, 2.1, -0.04)

enum Weapon { NONE, SWORD, PISTOL, SHOTGUN }
const WEAPON_NAMES := ["brak", "miecz", "pistolet", "strzelba"]


static func mat(color: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m


static func _mesh(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _cyl(top: float, bottom: float, height: float, segments := 8) -> CylinderMesh:
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = height
	cm.radial_segments = segments
	cm.rings = 1
	return cm


static func _box(size: Vector3) -> BoxMesh:
	var bm := BoxMesh.new()
	bm.size = size
	return bm


## Wycinek stożka (poła płaszcza) od kąta a0 do a1; kąt 0 = przód (-Z), 90° = prawo (+X).
## Górna krawędź na y = 0 (zawias w talii), dolna na y = -height.
static func _panel(a0: float, a1: float, r_top: float, r_bottom: float, height: float, segments := 4) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var slope := (r_bottom - r_top) / height
	for i in segments:
		var t0 := deg_to_rad(lerpf(a0, a1, float(i) / segments))
		var t1 := deg_to_rad(lerpf(a0, a1, float(i + 1) / segments))
		var d0 := Vector3(sin(t0), 0, -cos(t0))
		var d1 := Vector3(sin(t1), 0, -cos(t1))
		var n0 := (d0 + Vector3(0, slope, 0)).normalized()
		var n1 := (d1 + Vector3(0, slope, 0)).normalized()
		var quad := [[d0 * r_top, n0], [d1 * r_top, n1], [d1 * r_bottom + Vector3(0, -height, 0), n1],
			[d0 * r_top, n0], [d1 * r_bottom + Vector3(0, -height, 0), n1], [d0 * r_bottom + Vector3(0, -height, 0), n0]]
		for v in quad:
			st.set_normal(v[1])
			st.add_vertex(v[0])
	return st.commit()


## Kończyna: węzeł-zawias w punkcie `pivot`, mesh zwisa w dół na długość `length`.
## Zwraca zawias; na końcu kończyny jest węzeł "End" (dłoń / stopa).
static func _limb(parent: Node3D, limb_name: String, pivot: Vector3, length: float, radius: float, material: Material) -> Node3D:
	var joint := Node3D.new()
	joint.name = limb_name
	joint.position = pivot
	parent.add_child(joint)
	_mesh(joint, _cyl(radius, radius * 0.85, length, 6), material, Vector3(0, -length * 0.5, 0))
	var end := Node3D.new()
	end.name = "End"
	end.position = Vector3(0, -length, 0)
	joint.add_child(end)
	return joint


static func build(coat: Color, umbrella_color = null, hat := false, hooded := false) -> Node3D:
	var root := Node3D.new()

	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)

	var coat_mat := mat(coat, 0.35)
	var trousers := mat(Color(0.05, 0.05, 0.06), 0.6)
	var shoe := mat(Color(0.02, 0.02, 0.025), 0.25, 0.2)

	# miednica (nogi i poły płaszcza) i klatka (tułów, ręce, głowa) skręcają się przeciwnie
	var pelvis := Node3D.new()
	pelvis.name = "Pelvis"
	pelvis.position.y = WAIST_Y
	body.add_child(pelvis)
	var chest := Node3D.new()
	chest.name = "Chest"
	body.add_child(chest)

	# nogi: udo + goleń + but
	for side in [-1.0, 1.0]:
		var thigh := _limb(pelvis, "LegL" if side < 0.0 else "LegR", Vector3(0.09 * side, HIP_Y - WAIST_Y, 0), THIGH_LEN, 0.075, trousers)
		var shin := _limb(thigh.get_node("End"), "Shin", Vector3.ZERO, SHIN_LEN, 0.062, trousers)
		var foot := Node3D.new()
		foot.name = "Foot"
		shin.get_node("End").add_child(foot)
		_mesh(foot, _box(Vector3(0.11, 0.07, 0.26)), shoe, Vector3(0, 0.0, -0.06))

	# płaszcz: górna część sztywna, dół z czterech pół na zawiasach w talii
	_mesh(chest, _cyl(0.2, 0.25, 0.52), coat_mat, Vector3(0, WAIST_Y + 0.24, 0))
	var sm := SphereMesh.new()
	sm.radius = 0.24
	sm.height = 0.3
	_mesh(chest, sm, coat_mat, Vector3(0, 1.48, 0))
	_mesh(chest, _cyl(0.258, 0.258, 0.06, 8), mat(coat.darkened(0.55), 0.5), Vector3(0, WAIST_Y + 0.02, 0))
	var flap_mat := coat_mat.duplicate() as StandardMaterial3D
	flap_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# [nazwa, od, do, promień dołu]; z przodu rozcięcie, z tyłu rozporek
	for f in [["FlapFR", 7.0, 94.0, 0.37], ["FlapBR", 86.0, 181.0, 0.39],
			["FlapBL", 179.0, 274.0, 0.39], ["FlapFL", 266.0, 353.0, 0.37]]:
		var flap := MeshInstance3D.new()
		flap.name = f[0]
		flap.mesh = _panel(f[1], f[2], 0.255, f[3], COAT_LEN)
		flap.material_override = flap_mat
		pelvis.add_child(flap)

	# głowa albo kaptur
	var hm := SphereMesh.new()
	if hooded:
		hm.radius = 0.17
		hm.height = 0.36
		_mesh(chest, hm, coat_mat, Vector3(0, 1.72, 0.02))
	else:
		hm.radius = 0.14
		hm.height = 0.3
		_mesh(chest, hm, mat(Color(0.75, 0.58, 0.47), 0.6), Vector3(0, 1.72, 0))

	if hat:
		var hat_mat := mat(Color(0.08, 0.07, 0.06), 0.3)
		_mesh(chest, _cyl(0.28, 0.28, 0.03), hat_mat, Vector3(0, 1.82, 0))
		_mesh(chest, _cyl(0.13, 0.16, 0.16), hat_mat, Vector3(0, 1.9, 0))

	# ręce w rękawach płaszcza; lewa ma uchwyt na broń
	var arm_l := _limb(chest, "ArmL", Vector3(-SHOULDER.x, SHOULDER.y, 0), ARM_LEN, 0.065, coat_mat)
	var arm_r := _limb(chest, "ArmR", SHOULDER, ARM_LEN, 0.065, coat_mat)
	var glove := mat(Color(0.04, 0.035, 0.03), 0.5)
	for arm in [arm_l, arm_r]:
		var hand := SphereMesh.new()
		hand.radius = 0.055
		hand.height = 0.11
		_mesh(arm.get_node("End"), hand, glove)
	var holder := Node3D.new()
	holder.name = "Weapon"
	arm_l.get_node("End").add_child(holder)

	if umbrella_color != null:
		arm_r.rotation.x = UMBRELLA_ARM
		var umb := Node3D.new()
		umb.name = "Umbrella"
		umb.position = CANOPY_POS
		body.add_child(umb)
		_build_umbrella(umb, umbrella_color)
		# kij od czaszy do dłoni (dłoń liczona dla spoczynkowej pozycji ręki)
		var grip := SHOULDER + Vector3(0, -cos(UMBRELLA_ARM), -sin(UMBRELLA_ARM)) * ARM_LEN
		var top := CANOPY_POS
		var stick := _mesh(body, _cyl(0.014, 0.014, top.distance_to(grip) + 0.08, 4),
			mat(Color(0.1, 0.1, 0.1), 0.4, 0.6), (top + grip) * 0.5)
		stick.name = "Stick"
		stick.basis = Basis(Quaternion(Vector3.UP, (top - grip).normalized()))

	return root


static func set_umbrella_color(figure: Node3D, color: Color) -> void:
	var canopy := figure.get_node_or_null("Body/Umbrella/Canopy") as MeshInstance3D
	if canopy:
		(canopy.material_override as StandardMaterial3D).albedo_color = color
	var ribs := figure.get_node_or_null("Body/Umbrella/Ribs") as MeshInstance3D
	if ribs:
		(ribs.get_surface_override_material(0) as StandardMaterial3D).albedo_color = _rib_color(color)


# ---------------------------------------------------------------- parasol

const UMB_RIBS := 8
const UMB_RADIUS := 0.8
const UMB_TOP := 0.15      # wysokość szczytu względem węzła Umbrella
const UMB_DEPTH := 0.3     # o ile brzeg jest niżej niż szczyt

static var _canopy_mesh: ArrayMesh
static var _ribs_mesh: ArrayMesh
static var _tip_mat: StandardMaterial3D


## Punkt na żebrze: kopuła, która przy brzegu opada coraz szybciej.
static func _rib_point(angle: float, r: float) -> Vector3:
	var y := UMB_TOP - UMB_DEPTH * pow(r / UMB_RADIUS, 1.7)
	return Vector3(sin(angle) * r, y, -cos(angle) * r)


## Żebra mają być widoczne na każdym kolorze: na jasnym ciemniejsze, na ciemnym jaśniejsze.
static func _rib_color(c: Color) -> Color:
	return c.darkened(0.55) if c.get_luminance() > 0.12 else Color(0.32, 0.33, 0.36)


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	# płaskie cieniowanie: każdy płat ma własną normalną, więc czasza wygląda na szytą z klinów
	var n := (b - a).cross(c - a).normalized()
	if n.y < 0.0:
		n = -n
	for v in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(v)


static func _make_canopy_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nr := 5
	var na := 4
	for i in UMB_RIBS:
		var a0 := TAU * i / UMB_RIBS
		var a1 := TAU * (i + 1) / UMB_RIBS
		var grid := []
		for k in nr + 1:
			var r := UMB_RADIUS * k / nr
			var t := float(k) / nr
			var row := []
			for j in na + 1:
				var f := float(j) / na
				# materiał napięty prosto między żebrami (cięciwa), przy brzegu podciągnięty: falbanka
				var p := _rib_point(a0, r).lerp(_rib_point(a1, r), f)
				var sag := sin(PI * f) * pow(t, 3.0)
				p.x *= 1.0 - 0.055 * sag
				p.z *= 1.0 - 0.055 * sag
				p.y += 0.045 * sag
				row.append(p)
			grid.append(row)
		for k in nr:
			for j in na:
				_add_tri(st, grid[k][j], grid[k + 1][j], grid[k + 1][j + 1])
				_add_tri(st, grid[k][j], grid[k + 1][j + 1], grid[k][j + 1])
	return st.commit()


static func _make_ribs_mesh() -> ArrayMesh:
	# powierzchnia 0: szwy żeber na wierzchu czaszy; powierzchnia 1: metalowe końcówki i szczyt
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.022
	var lift := Vector3(0, 0.01, 0)
	for i in UMB_RIBS:
		var a := TAU * i / UMB_RIBS
		var side := Vector3(cos(a), 0, sin(a)) * w
		var steps := 6
		for k in steps:
			var r0 := 0.03 + (UMB_RADIUS - 0.03) * k / steps
			var r1 := 0.03 + (UMB_RADIUS - 0.03) * (k + 1) / steps
			var p0 := _rib_point(a, r0) + lift
			var p1 := _rib_point(a, r1) + lift
			_add_tri(st, p0 - side, p1 - side, p1 + side)
			_add_tri(st, p0 - side, p1 + side, p0 + side)
	var ribs := st.commit()

	var tips := SurfaceTool.new()
	tips.begin(Mesh.PRIMITIVE_TRIANGLES)
	var boxes := []
	for i in UMB_RIBS:
		var a := TAU * i / UMB_RIBS
		# końcówka wystaje kawałek za brzeg materiału
		boxes.append([_rib_point(a, UMB_RADIUS + 0.035), 0.022])
	boxes.append([Vector3(0, UMB_TOP + 0.05, 0), 0.025])
	for b in boxes:
		var c: Vector3 = b[0]
		var h: float = b[1]
		var bm := BoxMesh.new()
		bm.size = Vector3(h * 2.0, h * (4.0 if c.y > UMB_TOP else 2.0), h * 2.0)
		tips.append_from(bm, 0, Transform3D(Basis.IDENTITY, c))
	return tips.commit(ribs)


static func _build_umbrella(umb: Node3D, color: Color) -> void:
	if _canopy_mesh == null:
		_canopy_mesh = _make_canopy_mesh()
		_ribs_mesh = _make_ribs_mesh()
		_tip_mat = mat(Color(0.75, 0.76, 0.8), 0.3, 0.7)

	var canopy := MeshInstance3D.new()
	canopy.name = "Canopy"
	canopy.mesh = _canopy_mesh
	var cmat := mat(color, 0.15)
	cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	canopy.material_override = cmat
	umb.add_child(canopy)

	var ribs := MeshInstance3D.new()
	ribs.name = "Ribs"
	ribs.mesh = _ribs_mesh
	ribs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rmat := mat(_rib_color(color), 0.3, 0.3)
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	ribs.set_surface_override_material(0, rmat)
	ribs.set_surface_override_material(1, _tip_mat)
	umb.add_child(ribs)


## Wkłada broń do lewej dłoni (poprzednią usuwa).
static func set_weapon(figure: Node3D, kind: int) -> void:
	var holder := figure.get_node("Body/Chest/ArmL/End/Weapon") as Node3D
	for c in holder.get_children():
		c.queue_free()
	var w := Node3D.new()
	holder.add_child(w)
	# oś broni to -Z (do przodu); ręka zwisa w dół, więc pochylamy ją w stronę ziemi
	# niezbyt metaliczne: w nocy metal odbija głównie czerń, a broń ma być czytelna
	var steel := mat(Color(0.8, 0.83, 0.88), 0.3, 0.45)
	var dark := mat(Color(0.05, 0.05, 0.06), 0.35, 0.7)
	var along := Vector3(PI / 2.0, 0, 0)  # cylinder (oś Y) położony wzdłuż Z
	match kind:
		Weapon.SWORD:
			w.rotation.x = -1.05
			_mesh(w, _cyl(0.022, 0.022, 0.2, 6), mat(Color(0.12, 0.07, 0.04), 0.6), Vector3(0, 0, 0.0), along)
			var pommel := SphereMesh.new()
			pommel.radius = 0.035
			pommel.height = 0.07
			_mesh(w, pommel, steel, Vector3(0, 0, 0.11))
			_mesh(w, _box(Vector3(0.22, 0.035, 0.04)), steel, Vector3(0, 0, -0.11))
			_mesh(w, _box(Vector3(0.06, 0.018, 0.86)), steel, Vector3(0, 0, -0.56))
		Weapon.PISTOL:
			w.rotation.x = -0.95
			var gun := mat(Color(0.42, 0.44, 0.48), 0.35, 0.4)
			_mesh(w, _box(Vector3(0.05, 0.14, 0.07)), dark, Vector3(0, -0.04, 0.02), Vector3(0.25, 0, 0))
			_mesh(w, _box(Vector3(0.065, 0.08, 0.3)), gun, Vector3(0, 0.04, -0.09))
		Weapon.SHOTGUN:
			w.rotation.x = -0.95
			# w stylu Winchestera 1887: oksydowana stal, orzechowe drewno, dźwignia z pętlą
			var blued := mat(Color(0.3, 0.33, 0.4), 0.3, 0.45)
			var wood := mat(Color(0.36, 0.19, 0.08), 0.55)
			# wysoka komora z garbem zamka na górze
			_mesh(w, _box(Vector3(0.062, 0.11, 0.2)), blued, Vector3(0, 0.05, -0.09))
			_mesh(w, _box(Vector3(0.05, 0.03, 0.09)), blued, Vector3(0, 0.115, -0.04))
			# długa lufa i pod nią magazynek rurowy prawie do wylotu, spięte obejmą
			_mesh(w, _cyl(0.02, 0.02, 0.52, 6), blued, Vector3(0, 0.08, -0.45), along)
			_mesh(w, _cyl(0.016, 0.016, 0.44, 6), dark, Vector3(0, 0.038, -0.41), along)
			_mesh(w, _box(Vector3(0.05, 0.075, 0.02)), blued, Vector3(0, 0.06, -0.62))
			# krótkie łoże tuż przed komorą
			_mesh(w, _box(Vector3(0.062, 0.06, 0.15)), wood, Vector3(0, 0.05, -0.265))
			# prosta szyjka kolby nad dłonią i opadająca kolba
			_mesh(w, _box(Vector3(0.045, 0.07, 0.13)), wood, Vector3(0, 0.035, 0.06), Vector3(-0.2, 0, 0))
			_mesh(w, _box(Vector3(0.052, 0.13, 0.22)), wood, Vector3(0, 0.0, 0.22), Vector3(-0.1, 0, 0))
			# dźwignia na osi z przodu spodu komory: kabłąk spustu i pętla wokół dłoni
			var lever := Node3D.new()
			lever.name = "Lever"
			lever.position = Vector3(0, -0.005, -0.15)
			w.add_child(lever)
			_mesh(lever, _box(Vector3(0.018, 0.018, 0.17)), blued, Vector3(0, 0, 0.085))
			_mesh(lever, _box(Vector3(0.018, 0.05, 0.018)), blued, Vector3(0, -0.03, 0.06))
			_mesh(lever, _box(Vector3(0.018, 0.018, 0.13)), blued, Vector3(0, -0.075, 0.15))
			_mesh(lever, _box(Vector3(0.018, 0.075, 0.018)), blued, Vector3(0, -0.04, 0.215))


## Animacja chodu i biegu. Zwraca nową fazę (pełny cykl 2*PI = dwa kroki).
## Długość kroku rośnie z prędkością, a kadencja wynika z prędkości i długości kroku,
## więc przy biegu kroki są i dłuższe, i częstsze. Stopa dotyka ziemi przy fazie PI/2 + k*PI.
static func animate(figure: Node3D, phase: float, speed: float, delta: float,
		walk_speed := 3.0, run_speed := 6.6) -> float:
	var body := figure.get_node("Body") as Node3D
	var pelvis := body.get_node("Pelvis") as Node3D
	var chest := body.get_node("Chest") as Node3D
	var moving := speed > 0.2
	var walk_t := clampf(speed / walk_speed, 0.0, 1.0)
	var run_t := clampf((speed - walk_speed) / (run_speed - walk_speed), 0.0, 1.0)
	var step_len := lerpf(lerpf(0.55, 1.0, walk_t), 1.75, run_t)
	if moving:
		phase += delta * PI * speed / step_len
	var k := 1.0 - exp(-16.0 * delta)
	var on := 1.0 if moving else 0.0

	# wymach uda, zgięcie kolana w fazie przenoszenia i lekkie w fazie podporu
	var thigh_amp := lerpf(lerpf(0.25, 0.5, walk_t), 0.85, run_t) * on
	var knee_swing := lerpf(0.75, 1.7, run_t) * on
	var knee_stance := lerpf(0.06, 0.3, run_t) * on
	var thighs := [0.0, 0.0]
	for i in 2:
		var ph := phase + PI * i
		var leg := pelvis.get_node("LegL" if i == 0 else "LegR") as Node3D
		var shin := leg.get_node("End/Shin") as Node3D
		var foot := shin.get_node("End/Foot") as Node3D
		var thigh := sin(ph) * thigh_amp
		var swing_phase := maxf(cos(ph), 0.0)
		var knee := -(knee_stance + knee_swing * swing_phase * swing_phase)
		leg.rotation.x = lerpf(leg.rotation.x, thigh, k)
		shin.rotation.x = lerpf(shin.rotation.x, knee, k)
		# stopa równolegle do ziemi, przy odbiciu lekko na palcach
		foot.rotation.x = lerpf(foot.rotation.x, -(thigh + knee) + 0.25 * swing_phase * on, k)
		thighs[i] = leg.rotation.x

	# poły płaszcza: nogi je rozchylają, a z prędkością odlatują do tyłu
	var drag := (0.08 * walk_t + 0.22 * run_t) * on
	var flutter := sin(phase * 2.0 + 0.7) * 0.05 * (walk_t + run_t) * on
	var flaps := {"FlapFL": [0, true], "FlapBL": [0, false], "FlapFR": [1, true], "FlapBR": [1, false]}
	for flap_name in flaps:
		var flap := pelvis.get_node(flap_name) as Node3D
		var side: int = flaps[flap_name][0]
		var front: bool = flaps[flap_name][1]
		var t: float = thighs[side]
		var target := maxf(t * 0.85, 0.0) - drag * 0.3 if front else minf(t * 0.5, 0.0) - drag - flutter
		flap.rotation.x = lerpf(flap.rotation.x, target, k)

	# biodra skręcają się za wysuniętą nogą, barki w przeciwną stronę (bez kołysania na boki)
	var s := sin(phase) if moving else 0.0
	var twist := lerpf(0.12, 0.2, run_t) * walk_t * on
	pelvis.rotation.y = lerpf(pelvis.rotation.y, -s * twist, k)
	chest.rotation.y = lerpf(chest.rotation.y, s * twist * 0.8, k)

	# pewna postawa: lekkie pochylenie do przodu, mocniejsze w biegu
	body.rotation.x = lerpf(body.rotation.x, -(0.05 * walk_t + 0.24 * run_t) * on, 8.0 * delta)
	body.rotation.z = lerpf(body.rotation.z, 0.0, k)
	# wysokość: najniżej tuż po postawieniu stopy, najwyżej przy mijaniu nóg / w locie
	var a := absf(s)
	var bob_walk := -(1.0 - cos(thigh_amp * a)) * LEG_LEN * 0.8
	var bob_run := 0.05 * (1.0 - a) - 0.07
	body.position.y = lerpf(body.position.y, lerpf(bob_walk, bob_run, run_t) * on, k)

	# ręce: wymach przeciwny do nóg; w biegu większy i z ręką wysuniętą do przodu
	# (postać z meta "custom_arms" — np. Cień — ustawia ręce sama)
	if figure.has_meta("custom_arms"):
		return phase
	var arm_amp := lerpf(lerpf(0.2, 0.45, walk_t), 0.85, run_t) * on
	var arm_bias := 0.25 * run_t * on
	var arm_l := chest.get_node("ArmL") as Node3D
	arm_l.rotation.x = lerpf(arm_l.rotation.x, -s * arm_amp * 0.8 + arm_bias, k)
	arm_l.rotation.z = lerpf(arm_l.rotation.z, -0.22, k)
	var arm_r := chest.get_node("ArmR") as Node3D
	var umb := body.get_node_or_null("Umbrella") as Node3D
	if umb:
		umb.rotation.z = lerpf(umb.rotation.z, sin(phase * 0.5) * 0.04 * walk_t, 6.0 * delta)
		umb.rotation.x = lerpf(umb.rotation.x, 0.12 * run_t * on, 6.0 * delta)
		arm_r.rotation.x = lerpf(arm_r.rotation.x, UMBRELLA_ARM + s * 0.04 * walk_t, k)
		# barki się skręcają, a parasol ma zostać nad głową: ręka kompensuje skręt
		arm_r.rotation.y = lerpf(arm_r.rotation.y, -chest.rotation.y, k)
	else:
		arm_r.rotation.x = lerpf(arm_r.rotation.x, s * arm_amp + arm_bias, k)
		arm_r.rotation.z = lerpf(arm_r.rotation.z, 0.08, k)
	return phase


## Numer kolejnego kroku; zmiana wartości oznacza, że stopa właśnie dotknęła ziemi.
static func step_index(phase: float) -> int:
	return floori((phase - PI / 2.0) / PI)
