## HUD broni: biały kwadrat z ikoną wybranej broni w prawym górnym rogu oraz mały
## celownik: z mieczem stoi przed graczem w stronę kursora, z bronią palną zastępuje kursor.
## Odnowienie broni to lekka poświata w kwadracie, która znika jak wskazówka zegara
## cofająca się w przeciwną stronę (krawędź jedzie od kąta pełnego do godziny 12).
## Rysowane w jednostkach bazowych ekranu, czyli w pikselach renderu, więc wszystko
## trzyma siatkę pixel artu.
extends Control

const Figure = preload("res://scripts/figure.gd")

const BOX := 30          # bok kwadratu
const MARGIN := 8        # odstęp od krawędzi ekranu
const AIM_DIST := 2.2    # odległość celownika od gracza (m)
const AIM_HEIGHT := 0.9  # wysokość celownika nad ziemią (m)

const WHITE := Color(0.92, 0.95, 1.0)
const SHADOW := Color(0.0, 0.0, 0.02, 0.75)
const FILL := Color(0.02, 0.025, 0.045, 0.92)
const GLOW := Color(0.62, 0.78, 1.0, 0.32)

var player: Node      # player.gd
var rig: Node3D       # camera_rig.gd
var view: CanvasLayer # pixel_view.gd

var _aim := Vector2.ZERO
var _aim_visible := false
var _shown_weapon := -1
var _pop := 0.0      # krótki „podskok” kwadratu przy zmianie broni
var _ready_flash := 0.0  # rozbłysk ramki, gdy odnowienie dobiegnie końca
var _last_ratio := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if player == null:
		return
	if player.weapon != _shown_weapon:
		if _shown_weapon != -1:
			_pop = 1.0
		_shown_weapon = player.weapon
		_last_ratio = _ratio()
	_pop = maxf(_pop - delta * 6.0, 0.0)
	var r := _ratio()
	# tylko dłuższe odnowienia (Wir) kończą się rozbłyskiem, nie każdy strzał
	if _last_ratio > 0.0 and r <= 0.0 and player.weapon == Figure.Weapon.SWORD:
		_ready_flash = 1.0
	_last_ratio = r
	_ready_flash = maxf(_ready_flash - delta * 4.0, 0.0)
	_update_aim()
	queue_redraw()


func _ratio() -> float:
	match player.weapon:
		Figure.Weapon.SWORD:
			return player.combat.cooldown_ratio()
		Figure.Weapon.PISTOL:
			return player.gun.cooldown_ratio()
		Figure.Weapon.SHOTGUN:
			return player.shotgun.cooldown_ratio()
	return 0.0


func _update_aim() -> void:
	_aim_visible = false
	var pistol: bool = player.weapon in [Figure.Weapon.PISTOL, Figure.Weapon.SHOTGUN]
	# z pistoletem celownik zastępuje kursor systemowy, więc ten chowamy
	var mode := Input.MOUSE_MODE_HIDDEN if pistol and player.alive and visible else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != mode:
		Input.mouse_mode = mode
	if not player.alive or rig == null or view == null:
		return
	var mouse := get_viewport().get_mouse_position()
	if pistol:
		# pistolet: celownik podąża za kursorem
		_aim = mouse.floor()
		_aim_visible = true
		return
	# miecz: celownik stoi przed graczem, w stronę kursora
	var point = rig.mouse_to_ground(mouse)
	var dir: Vector3 = player._dir_to(point)
	if point == null or Vector2(point.x - player.global_position.x, point.z - player.global_position.z).length() < 0.3:
		# kursor na samym graczu: celownik zostaje tam, gdzie patrzy postać
		dir = player._dir_to(null)
	var world: Vector3 = player.global_position + dir * AIM_DIST + Vector3(0, AIM_HEIGHT, 0)
	var cam: Camera3D = view.camera
	if cam.is_position_behind(world):
		return
	_aim = (cam.unproject_position(world) + view.rect.position).round()
	_aim_visible = true


func _draw() -> void:
	if player == null:
		return
	if _aim_visible:
		_draw_crosshair(_aim)
	_draw_box()


## Prostokąt w całych pikselach (ostre krawędzie przy powiększeniu).
func _px(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(x, y, w, h), c)


func _draw_crosshair(p: Vector2) -> void:
	# cztery krótkie kreski z przerwą i kropka w środku; pod spodem cień o 1 px niżej
	for pass_i in 2:
		var o := Vector2(1, 1) if pass_i == 0 else Vector2.ZERO
		var c := SHADOW if pass_i == 0 else WHITE
		var q := p + o
		_px(q.x - 5, q.y, 3, 1, c)
		_px(q.x + 3, q.y, 3, 1, c)
		_px(q.x, q.y - 5, 1, 3, c)
		_px(q.x, q.y + 3, 1, 3, c)
		_px(q.x, q.y, 1, 1, c)


func _draw_box() -> void:
	var grow := roundf(_pop * 2.0)
	var s := BOX + grow * 2.0
	var x := size.x - MARGIN - BOX - grow
	var y := MARGIN - grow
	# cień, tło
	_px(x + 1, y + 1, s, s, SHADOW)
	_px(x, y, s, s, FILL)
	# poświata odnowienia
	var ratio := _ratio()
	if ratio > 0.0:
		_draw_sweep(Rect2(x + 2, y + 2, s - 4, s - 4), ratio)
	# podwójna ramka: biała zewnętrzna, przygaszona wewnętrzna, ścięte rogi jak w pixel arcie
	var frame := WHITE.lerp(Color(1, 1, 1), _ready_flash)
	_px(x + 1, y, s - 2, 1, frame)
	_px(x + 1, y + s - 1, s - 2, 1, frame)
	_px(x, y + 1, 1, s - 2, frame)
	_px(x + s - 1, y + 1, 1, s - 2, frame)
	var inner := Color(WHITE, 0.22 + 0.5 * _ready_flash)
	_px(x + 2, y + 2, s - 4, 1, inner)
	_px(x + 2, y + s - 3, s - 4, 1, inner)
	_px(x + 2, y + 3, 1, s - 6, inner)
	_px(x + s - 3, y + 3, 1, s - 6, inner)
	if _ready_flash > 0.0:
		var g := grow + 1.0 + roundf((1.0 - _ready_flash) * 3.0)
		var halo := Color(GLOW, 0.5 * _ready_flash)
		_px(x - g + grow, y - g + grow, s + 2 * (g - grow), 1, halo)
		_px(x - g + grow, y + s - 1 + g - grow, s + 2 * (g - grow), 1, halo)
		_px(x - g + grow, y - g + grow, 1, s + 2 * (g - grow), halo)
		_px(x + s - 1 + g - grow, y - g + grow, 1, s + 2 * (g - grow), halo)
	_draw_icon(Vector2(x + s * 0.5, y + s * 0.5).floor(), player.weapon)


## Wycinek kwadratu od godziny 12 zgodnie z ruchem wskazówek o kąt ratio·360°.
## Gdy ratio maleje, wolna krawędź cofa się przeciwnie do wskazówek zegara.
func _draw_sweep(r: Rect2, ratio: float) -> void:
	if ratio >= 0.999:
		draw_rect(r, GLOW)
		return
	var c := r.get_center()
	var h := r.size.x * 0.5
	var a0 := -PI * 0.5
	var a1 := a0 + ratio * TAU
	var angles: Array[float] = [a0, a1]
	# rogi kwadratu, żeby wycinek miał proste boki
	for k in range(-1, 8):
		var ca := -PI * 0.75 + k * PI * 0.5
		if ca > a0 and ca < a1:
			angles.append(ca)
	angles.sort()
	var pts := PackedVector2Array([c])
	for a in angles:
		var d := Vector2(cos(a), sin(a))
		pts.append(c + d * (h / maxf(absf(d.x), absf(d.y))))
	draw_colored_polygon(pts, GLOW)


func _draw_icon(c: Vector2, kind: int) -> void:
	for pass_i in 2:
		var o := Vector2(1, 1) if pass_i == 0 else Vector2.ZERO
		var col := SHADOW if pass_i == 0 else WHITE
		var q := c + o
		match kind:
			Figure.Weapon.SWORD:
				# ostrze po skosie z lewego dołu do prawej góry, jelec w poprzek
				for i in 12:
					_px(q.x - 3 + i, q.y + 3 - i, 2, 2, col)
				for j in range(-3, 4):
					_px(q.x - 3 + j, q.y + 3 + j, 2, 2, col)
				for k in range(1, 4):
					_px(q.x - 3 - k, q.y + 3 + k, 2, 2, col)
				_px(q.x - 9, q.y + 7, 3, 3, col)
			Figure.Weapon.PISTOL:
				# zamek z lufą, rękojeść pochylona w dół, spust
				_px(q.x - 8, q.y - 5, 16, 4, col)
				_px(q.x + 8, q.y - 4, 1, 2, col)
				_px(q.x - 7, q.y - 1, 6, 2, col)
				_px(q.x - 7, q.y + 1, 5, 3, col)
				_px(q.x - 6, q.y + 4, 4, 3, col)
				_px(q.x - 1, q.y - 1, 3, 1, col)
				_px(q.x + 1, q.y, 1, 2, col)
				_px(q.x - 1, q.y + 2, 3, 1, col)
			Figure.Weapon.SHOTGUN:
				# strzelba z dźwignią: lufa i pod nią magazynek, łoże, wysoka komora,
				# kolba opadająca w lewo i pętla dźwigni pod komorą
				_px(q.x - 3, q.y - 4, 15, 1, col)
				_px(q.x - 3, q.y - 2, 12, 1, col)
				_px(q.x + 8, q.y - 4, 1, 3, col)
				_px(q.x - 3, q.y - 3, 4, 2, col)
				_px(q.x - 7, q.y - 5, 4, 5, col)
				_px(q.x - 13, q.y - 4, 6, 3, col)
				_px(q.x - 13, q.y - 1, 3, 2, col)
				_px(q.x - 7, q.y, 5, 1, col)
				_px(q.x - 7, q.y + 2, 5, 1, col)
				_px(q.x - 7, q.y, 1, 3, col)
				_px(q.x - 3, q.y, 1, 3, col)
	# cień rysujemy pod spodem, a na ikonie pistoletu wycinamy ciemną szczelinę zamka
	if kind == Figure.Weapon.PISTOL:
		_px(c.x - 6, c.y - 3, 11, 1, FILL)
