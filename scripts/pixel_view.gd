## Render 3D w niskiej rozdzielczości: SubViewport dzielący świat z główną sceną,
## wyświetlany powiększony bez wygładzania (pixel art).
## Kamera jest przyciągana do siatki pikseli (camera_rig.gd), a pozostały ułamek piksela
## kompensujemy przesunięciem obrazu na ekranie. Dzięki temu piksele nie "pływają",
## a ruch kamery i tak jest płynny. Shader palety ogranicza kolory z ditheringiem.
extends CanvasLayer

const PALETTE_SHADER = preload("res://shaders/palette.gdshader")
## zapas pikseli wokół obrazu, żeby przesunięcie subpikselowe nie odsłaniało krawędzi
const MARGIN := 1

var sub: SubViewport
var camera: Camera3D
var rect: TextureRect
var palette_enabled := true:
	set(v):
		palette_enabled = v
		if _material:
			_material.set_shader_parameter("enabled", v)

var _material: ShaderMaterial
var _subpixel := Vector2.ZERO


func _ready() -> void:
	layer = -1

	sub = SubViewport.new()
	sub.world_3d = get_viewport().find_world_3d()
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub.msaa_3d = Viewport.MSAA_DISABLED
	sub.positional_shadow_atlas_size = 1024
	add_child(sub)

	camera = Camera3D.new()
	sub.add_child(camera)
	camera.make_current()

	_material = ShaderMaterial.new()
	_material.shader = PALETTE_SHADER
	_material.set_shader_parameter("enabled", palette_enabled)

	rect = TextureRect.new()
	rect.texture = sub.get_texture()
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = _material
	add_child(rect)

	get_viewport().size_changed.connect(_resize)
	_resize()


func _resize() -> void:
	# przy stretch "canvas_items" widoczny obszar jest w jednostkach bazowych = pikselach renderu
	var vis := get_viewport().get_visible_rect().size
	sub.size = Vector2i(ceili(vis.x), ceili(vis.y)) + Vector2i(MARGIN * 2, MARGIN * 2)
	rect.size = Vector2(sub.size)
	_place()


## Wysokość renderu w pikselach (do przeliczenia rozmiaru piksela w świecie).
func render_height() -> int:
	return sub.size.y


## Przesunięcie obrazu w pikselach renderu (zakres ok. -0.5..0.5).
func set_subpixel(offset: Vector2) -> void:
	_subpixel = offset
	_place()


func _place() -> void:
	rect.position = Vector2(-MARGIN, -MARGIN) + _subpixel


## Pozycja z ekranu (zdarzenia myszy) na współrzędne renderu, dla promieni z kamery.
func to_render(screen_pos: Vector2) -> Vector2:
	return screen_pos - rect.position
