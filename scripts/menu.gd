class_name Menu
extends Control
## Menú inicial: elegir clima y avenida e iniciar. La simulación corre de fondo y cambia en vivo
## al elegir las opciones.

signal iniciar
signal clima_elegido(clima: String)
signal avenida_elegida(tipo: String)

const C_GRIS := [Color(0.235, 0.267, 0.314), Color(0.314, 0.353, 0.431)]
const C_AZUL := [Color(0.157, 0.431, 0.784), Color(0.196, 0.510, 0.902)]
const C_TURQUESA := [Color(0.118, 0.627, 0.549), Color(0.157, 0.725, 0.627)]
const C_NARANJA := [Color(0.706, 0.471, 0.157), Color(0.863, 0.588, 0.196)]
const C_VERDE := [Color(0.149, 0.561, 0.255), Color(0.180, 0.702, 0.318)]

var _botones: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP

	var fondo := ColorRect.new()
	fondo.color = Color(0.06, 0.08, 0.11, 0.84)
	fondo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fondo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fondo)

	var centro := CenterContainer.new()
	centro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centro.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(centro)

	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 14)
	centro.add_child(caja)

	var titulo := Label.new()
	titulo.text = "SIMULADOR DE TRÁFICO"
	var ls := LabelSettings.new()
	ls.font_size = 46
	ls.font_color = Color.WHITE
	ls.shadow_size = 4
	ls.shadow_color = Color(0, 0, 0, 0.6)
	ls.shadow_offset = Vector2(0, 3)
	titulo.label_settings = ls
	titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caja.add_child(titulo)

	var sub := Label.new()
	sub.text = "Mejoras de Superficie, Clima y Físicas de Tránsito Inteligente"
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", Color(0.59, 0.67, 0.75))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caja.add_child(sub)
	caja.add_child(_espacio(18))

	caja.add_child(_boton("seco", "Clima Seco", Vector2(420, 62), 22, func() -> void: clima_elegido.emit("seco")))
	caja.add_child(_boton("lluvia", "Clima Lluvioso", Vector2(420, 62), 22, func() -> void: clima_elegido.emit("lluvia")))
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 20)
	fila.alignment = BoxContainer.ALIGNMENT_CENTER
	fila.add_child(_boton("estrecha", "Av. Estrecha", Vector2(200, 54), 20, func() -> void: avenida_elegida.emit("estrecha")))
	fila.add_child(_boton("ancha", "Av. Ancha", Vector2(200, 54), 20, func() -> void: avenida_elegida.emit("ancha")))
	caja.add_child(fila)
	caja.add_child(_boton("iniciar", "INICIAR SIMULACIÓN", Vector2(420, 66), 22, func() -> void: iniciar.emit()))
	caja.add_child(_espacio(26))

	for linea in [
		"[Esc] Volver al menú   |   Modelo IDM   |   Giros, peatones, ambulancias y choques   |   Día, noche y lluvia",
		"Espacio: pausa   H: ocultar HUD   G: gráficos   E: exportar reporte   C: provocar choque   A: ambulancia   N: noche",
		"Rueda: zoom   |   Botón derecho: girar   |   Botón central: mover   |   Clic en un vehículo: seguirlo   |   V: cámara   |   Tab: siguiente vehículo   |   F: centrar",
	]:
		var l := Label.new()
		l.text = linea
		l.add_theme_font_size_override("font_size", 13)
		l.add_theme_color_override("font_color", Color(0.43, 0.47, 0.53))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caja.add_child(l)
	actualizar()


func _espacio(alto: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, alto)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func _boton(clave: String, texto: String, tam: Vector2, fuente: int, accion: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = tam
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", fuente)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.pressed.connect(accion)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_botones[clave] = b
	return b


func _estilo(color: Color, borde: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(12)
	s.set_border_width_all(3 if borde else 1)
	s.border_color = Color.WHITE if borde else Color(1, 1, 1, 0.12)
	return s


func _pintar(clave: String, colores: Array, activo: bool) -> void:
	var b: Button = _botones[clave]
	var par: Array = colores if activo else C_GRIS
	b.add_theme_stylebox_override("normal", _estilo(par[0], activo))
	b.add_theme_stylebox_override("hover", _estilo(par[1], true))
	b.add_theme_stylebox_override("pressed", _estilo(par[1].lightened(0.1), true))


func actualizar() -> void:
	## Resalta las opciones elegidas actualmente.
	_pintar("seco", C_AZUL, Ajustes.clima == "seco")
	_pintar("lluvia", C_TURQUESA, Ajustes.clima == "lluvia")
	_pintar("estrecha", C_NARANJA, Ajustes.tipo_avenida == "estrecha")
	_pintar("ancha", C_AZUL, Ajustes.tipo_avenida == "ancha")
	_pintar("iniciar", C_VERDE, true)
