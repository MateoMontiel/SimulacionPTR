class_name RedUI
extends CanvasLayer
## Interfaz del modo red de calles: panel de edición (herramientas, propiedades, ejemplos, guardado) y
## barra de simulación (pausa, velocidad, caudal, clima, cámara). Habla con la escena `RedMain`.

signal herramienta(h: int)
signal ejemplo(nombre: String)
signal simular
signal editar
signal volver_al_menu
signal guardar
signal cargar
signal deshacer
signal snap(activo: bool)
signal pausa
signal velocidad(delta: int)
signal caudal(delta: float)
signal noche
signal lluvia
signal camara
signal reiniciar

const FUENTE := 14
const C_OFF := Color(0.235, 0.267, 0.314)
const C_ON := Color(0.157, 0.431, 0.784)
const C_VERDE := Color(0.15, 0.56, 0.25)
const C_ROJO := Color(0.66, 0.2, 0.2)

var editor: EditorRed

var _panel_edicion: PanelContainer
var _panel_sim: PanelContainer
var _panel_sel: PanelContainer
var _botones: Dictionary = {}
var _etiquetas: Dictionary = {}
var _estado: Label
var _stats: Label
var _sel_titulo: Label
var _sel_filas: Dictionary = {}
var _modo_sim: bool = false


func _ready() -> void:
	layer = 5
	_panel_edicion = _crear_panel(Vector2(14, 14))
	var caja := _panel_edicion.get_child(0) as VBoxContainer
	_armar_edicion(caja)
	_panel_sel = _crear_panel(Vector2(334, 14))
	_armar_seleccion(_panel_sel.get_child(0) as VBoxContainer)
	_panel_sim = _crear_panel(Vector2(14, 14))
	_armar_sim(_panel_sim.get_child(0) as VBoxContainer)
	_panel_sim.visible = false
	_estado = Label.new()
	_estado.add_theme_font_size_override("font_size", 14)
	_estado.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_estado.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_estado.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_estado.offset_top = -34
	_estado.offset_left = 14
	_estado.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_estado)
	_stats = Label.new()
	_stats.add_theme_font_size_override("font_size", 15)
	_stats.add_theme_color_override("font_color", Color.WHITE)
	_stats.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_stats.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_stats.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_stats.offset_top = 14
	_stats.offset_right = -14
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(_stats)
	_pintar_todo()


func _crear_panel(pos: Vector2) -> PanelContainer:
	var p := PanelContainer.new()
	p.position = pos
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.07, 0.09, 0.12, 0.92)
	estilo.set_corner_radius_all(12)
	estilo.set_border_width_all(1)
	estilo.border_color = Color(1, 1, 1, 0.14)
	estilo.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", estilo)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 6)
	p.add_child(caja)
	add_child(p)
	return p


func _titulo(texto: String) -> Label:
	var l := Label.new()
	l.text = texto.to_upper()
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.45, 0.68, 0.95))
	return l


func _texto(texto: String, color: Color = Color(0.82, 0.86, 0.90), tam: int = FUENTE) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	return l


func _boton(clave: String, texto: String, tam: Vector2, accion: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = tam
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", FUENTE)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.pressed.connect(accion)
	_botones[clave] = b
	_pintar(b, C_OFF, false)
	return b


func _pintar(b: Button, color: Color, activo: bool) -> void:
	for nombre in ["normal", "hover", "pressed", "disabled"]:
		var s := StyleBoxFlat.new()
		var c := color
		if nombre == "hover":
			c = color.lightened(0.15)
		elif nombre == "pressed":
			c = color.lightened(0.25)
		elif nombre == "disabled":
			c = Color(0.14, 0.16, 0.19)
		s.bg_color = c
		s.set_corner_radius_all(8)
		s.set_border_width_all(2 if (activo or nombre != "normal") else 1)
		s.border_color = Color.WHITE if (activo or nombre == "hover") else Color(1, 1, 1, 0.12)
		b.add_theme_stylebox_override(nombre, s)


func _fila_paso(clave: String, texto: String, accion: Callable, ancho_texto: float = 130.0) -> HBoxContainer:
	var f := HBoxContainer.new()
	f.add_theme_constant_override("separation", 5)
	var l := _texto(texto)
	l.custom_minimum_size = Vector2(ancho_texto, 0)
	f.add_child(l)
	f.add_child(_boton(clave + "_m", "–", Vector2(32, 28), func() -> void: accion.call(-1)))
	var v := _texto("", Color.WHITE)
	v.custom_minimum_size = Vector2(64, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_etiquetas[clave] = v
	f.add_child(v)
	f.add_child(_boton(clave + "_p", "+", Vector2(32, 28), func() -> void: accion.call(1)))
	return f


# --------------------------------------------------
# Panel de edición
# --------------------------------------------------
func _armar_edicion(caja: VBoxContainer) -> void:
	caja.add_child(_texto("DIBUJAR LA RED", Color.WHITE, 20))
	caja.add_child(_titulo("Herramienta"))
	var h := GridContainer.new()
	h.columns = 2
	h.add_theme_constant_override("h_separation", 6)
	h.add_theme_constant_override("v_separation", 6)
	h.add_child(_boton("h0", "Calle  [C]", Vector2(112, 34), func() -> void: herramienta.emit(EditorRed.Herramienta.CALLE)))
	h.add_child(_boton("h1", "Mover  [M]", Vector2(112, 34), func() -> void: herramienta.emit(EditorRed.Herramienta.MOVER)))
	h.add_child(_boton("h2", "Elegir  [S]", Vector2(112, 34), func() -> void: herramienta.emit(EditorRed.Herramienta.SELECCIONAR)))
	h.add_child(_boton("h3", "Borrar  [B]", Vector2(112, 34), func() -> void: herramienta.emit(EditorRed.Herramienta.BORRAR)))
	caja.add_child(h)
	caja.add_child(_titulo("Calles nuevas"))
	caja.add_child(_fila_paso("nuevo_carriles", "Carriles/sentido", func(d: int) -> void: editor.cambiar_carriles_nuevos(d)))
	caja.add_child(_fila_paso("nuevo_limite", "Límite km/h", func(d: int) -> void: editor.cambiar_limite_nuevo(d * 10.0)))
	caja.add_child(_boton("snap", "Ajustar a la grilla", Vector2(0, 30), func() -> void: snap.emit(not editor.snap)))
	caja.add_child(_titulo("Ejemplos"))
	var e := GridContainer.new()
	e.columns = 3
	e.add_theme_constant_override("h_separation", 6)
	e.add_theme_constant_override("v_separation", 6)
	for par in [["vacio", "Vacío"], ["cruz", "Cruz"], ["t", "T"], ["cuadricula", "Cuadrícula"], ["curva", "Curva"]]:
		var nombre: String = par[0]
		e.add_child(_boton("ej_" + nombre, par[1], Vector2(74, 30), func() -> void: ejemplo.emit(nombre)))
	caja.add_child(e)
	var a := HBoxContainer.new()
	a.add_theme_constant_override("separation", 6)
	a.add_child(_boton("deshacer", "Deshacer", Vector2(78, 32), func() -> void: deshacer.emit()))
	a.add_child(_boton("guardar", "Guardar", Vector2(74, 32), func() -> void: guardar.emit()))
	a.add_child(_boton("cargar", "Cargar", Vector2(66, 32), func() -> void: cargar.emit()))
	caja.add_child(a)
	var s := HBoxContainer.new()
	s.add_theme_constant_override("separation", 6)
	s.add_child(_boton("menu", "Menú", Vector2(70, 40), func() -> void: volver_al_menu.emit()))
	s.add_child(_boton("simular", "SIMULAR", Vector2(150, 40), func() -> void: simular.emit()))
	caja.add_child(s)
	var ayuda := _texto("Calle: clic para cada punto; clic derecho o Esc termina. Rueda: zoom. Arrastrar con botón central o derecho: mover el mapa.", Color(0.52, 0.58, 0.65), 11)
	ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ayuda.custom_minimum_size = Vector2(250, 0)
	caja.add_child(ayuda)


func _armar_seleccion(caja: VBoxContainer) -> void:
	_sel_titulo = _texto("", Color.WHITE, 16)
	caja.add_child(_sel_titulo)
	var f1 := _fila_paso("sel_carriles", "Carriles/sentido", func(d: int) -> void: editor.cambiar_carriles(d))
	var f2 := _fila_paso("sel_limite", "Límite km/h", func(d: int) -> void: editor.cambiar_limite(d * 10.0))
	var f3 := _fila_paso("sel_verde", "Verde (s)", func(d: int) -> void: editor.cambiar_verde(d))
	_sel_filas = {"tramo": [f1, f2], "nodo": [f3]}
	caja.add_child(f1)
	caja.add_child(f2)
	caja.add_child(f3)
	caja.add_child(_boton("sel_borrar", "Eliminar", Vector2(0, 30), func() -> void: editor.borrar_seleccion()))
	_panel_sel.visible = false


# --------------------------------------------------
# Barra de simulación
# --------------------------------------------------
func _armar_sim(caja: VBoxContainer) -> void:
	caja.add_child(_texto("SIMULACIÓN DE LA RED", Color.WHITE, 20))
	var f := HBoxContainer.new()
	f.add_theme_constant_override("separation", 6)
	f.add_child(_boton("pausa", "Pausa [Espacio]", Vector2(130, 32), func() -> void: pausa.emit()))
	f.add_child(_boton("reiniciar", "Reiniciar", Vector2(90, 32), func() -> void: reiniciar.emit()))
	caja.add_child(f)
	caja.add_child(_fila_paso("vel", "Velocidad", func(d: int) -> void: velocidad.emit(d)))
	caja.add_child(_fila_paso("caudal", "Veh/min por entrada", func(d: int) -> void: caudal.emit(d * 2.0), 150.0))
	var g := HBoxContainer.new()
	g.add_theme_constant_override("separation", 6)
	g.add_child(_boton("noche", "Noche [N]", Vector2(86, 32), func() -> void: noche.emit()))
	g.add_child(_boton("lluvia", "Lluvia [L]", Vector2(86, 32), func() -> void: lluvia.emit()))
	g.add_child(_boton("camara", "Cámara [V]", Vector2(92, 32), func() -> void: camara.emit()))
	caja.add_child(g)
	caja.add_child(_boton("editar", "EDITAR LA RED", Vector2(0, 40), func() -> void: editar.emit()))
	var ayuda := _texto("Clic en un vehículo: seguirlo. Tab: siguiente. 1-4: cámara. F: centrar. H: ocultar panel.", Color(0.52, 0.58, 0.65), 11)
	ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ayuda.custom_minimum_size = Vector2(300, 0)
	caja.add_child(ayuda)


# --------------------------------------------------
# Estado
# --------------------------------------------------
func poner_modo_sim(sim: bool) -> void:
	_modo_sim = sim
	_panel_edicion.visible = not sim
	_panel_sim.visible = sim
	_panel_sel.visible = false
	_stats.visible = sim
	refrescar()


func ocultar_todo(oculto: bool) -> void:
	for p in [_panel_edicion, _panel_sim, _stats]:
		if p == _stats:
			p.visible = _modo_sim and not oculto
		elif p == _panel_sim:
			p.visible = _modo_sim and not oculto
		else:
			p.visible = (not _modo_sim) and not oculto
	if oculto:
		_panel_sel.visible = false


func mensaje(texto: String, error: bool = false) -> void:
	_estado.text = texto
	_estado.add_theme_color_override("font_color", Color(1.0, 0.5, 0.5) if error else Color(0.62, 0.95, 0.7))


func advertencia(texto: String) -> void:
	_estado.text = texto
	_estado.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))


func _pintar_todo() -> void:
	refrescar()


func refrescar() -> void:
	if editor == null:
		return
	for i in range(4):
		_pintar(_botones["h%d" % i], C_ON, editor.herramienta == i)
	_pintar(_botones["snap"], C_VERDE if editor.snap else C_OFF, editor.snap)
	(_botones["snap"] as Button).text = "Ajustar a la grilla: " + ("sí" if editor.snap else "no")
	_pintar(_botones["simular"], C_VERDE, true)
	_pintar(_botones["editar"], C_ON, true)
	_etiquetas["nuevo_carriles"].text = str(editor.carriles_nuevo)
	_etiquetas["nuevo_limite"].text = str(int(editor.limite_nuevo))
	_refrescar_seleccion()


func _refrescar_seleccion() -> void:
	if _modo_sim or editor == null:
		return
	var red := editor.red
	var visible_sel := false
	if editor.sel_tipo == "tramo" and red.tramos.has(editor.sel_id):
		visible_sel = true
		var d: Dictionary = red.tramos[editor.sel_id]
		_sel_titulo.text = "Calle seleccionada (%d m)" % roundi(red.largo_tramo(editor.sel_id))
		_etiquetas["sel_carriles"].text = str(int(d["carriles"]))
		_etiquetas["sel_limite"].text = str(int(d["limite"]))
	elif editor.sel_tipo == "nodo" and red.nodos.has(editor.sel_id):
		visible_sel = true
		var g := red.grado(editor.sel_id)
		var tipo := "Extremo (entrada y salida de vehículos)" if g == 1 else ("Curva o empalme" if g == 2 else "Intersección con semáforo")
		_sel_titulo.text = tipo
		_etiquetas["sel_verde"].text = "%d" % roundi(float(red.nodos[editor.sel_id]["verde"]))
	_panel_sel.visible = visible_sel
	for f in _sel_filas["tramo"]:
		f.visible = editor.sel_tipo == "tramo"
	for f in _sel_filas["nodo"]:
		f.visible = editor.sel_tipo == "nodo" and red.nodos.has(editor.sel_id) and red.grado(editor.sel_id) >= 3


func actualizar_sim(sim: SimulacionRed, rig: CamaraRig) -> void:
	if not _modo_sim:
		return
	_stats.text = "Vehículos: %d\nVelocidad media: %d km/h\nDetenidos: %d\nHan salido: %d\nTiempo: %d:%02d   ×%d\nCámara: %s" % [
		sim.vehiculos.size(), roundi(sim.velocidad_promedio_kmh()), sim.detenidos(), sim.salidas,
		int(sim.tiempo) / 60, int(sim.tiempo) % 60, sim.escala_tiempo, CamaraRig.NOMBRES[rig.modo]]
	_etiquetas["vel"].text = "×%d" % sim.escala_tiempo
	_etiquetas["caudal"].text = "%d" % roundi(sim.caudal)
	(_botones["pausa"] as Button).text = "Continuar [Espacio]" if Ajustes.pausado else "Pausa [Espacio]"
	_pintar(_botones["pausa"], C_ROJO if Ajustes.pausado else C_OFF, Ajustes.pausado)
	_pintar(_botones["noche"], C_ON if Ajustes.noche else C_OFF, Ajustes.noche)
	_pintar(_botones["lluvia"], C_ON if Ajustes.clima == "lluvia" else C_OFF, Ajustes.clima == "lluvia")


func sobre_panel(pos: Vector2) -> bool:
	## true si el puntero está sobre algún panel (el clic no debe llegar al mapa).
	for p in [_panel_edicion, _panel_sim, _panel_sel]:
		if p.visible and Rect2(p.position, p.size).has_point(pos):
			return true
	return false
