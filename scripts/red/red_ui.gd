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
signal alternar(que: String)             # "peatones", "ambulancias", "choques", "graficos"
signal exportar
signal peatones_ritmo(delta: float)

const FUENTE := 14
const C_OFF := Color(0.235, 0.267, 0.314)
const C_ON := Color(0.157, 0.431, 0.784)
const C_VERDE := Color(0.15, 0.56, 0.25)
const C_ROJO := Color(0.66, 0.2, 0.2)
const C_SEMAFORO: Array[Color] = [Color(0.45, 0.9, 0.55), Color(1.0, 0.82, 0.35), Color(1.0, 0.45, 0.42)]

var editor: EditorRed

var _panel_edicion: PanelContainer
var _panel_sim: PanelContainer
var _panel_sel: PanelContainer
var _panel_graf: PanelContainer
var _grafico: Grafico
var _titulo_graf: Label
var _modo_graf: int = 0
var mostrar_graficos: bool = true
const TITULOS_GRAFICOS: Array[String] = [
	"Velocidad y detenidos (últimos 60 s)",
	"Vehículos que salieron, por extremo",
	"Composición del tráfico actual",
	"Eventos acumulados",
]
var _botones: Dictionary = {}
var _etiquetas: Dictionary = {}
var _estado: Label
var _stats: PanelContainer
var _reloj: Label
var _badge: Label
var _vals: Dictionary = {}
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
	_armar_graficos()
	_estado = Label.new()
	_estado.add_theme_font_size_override("font_size", 14)
	_estado.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_estado.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_estado.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_estado.offset_top = -34
	_estado.offset_left = 14
	_estado.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_estado)
	_armar_stats()
	_pintar_todo()


func _armar_stats() -> void:
	## Tarjeta de estadísticas (arriba a la derecha): reloj, estado y una fila por dato con valor coloreado.
	_stats = _crear_panel(Vector2(0, 0))
	_stats.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_stats.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_stats.offset_top = 14
	_stats.offset_right = -14
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats.visible = false
	var caja := _stats.get_child(0) as VBoxContainer
	caja.add_theme_constant_override("separation", 3)
	var cab := HBoxContainer.new()
	cab.add_theme_constant_override("separation", 10)
	_reloj = _texto("0:00", Color.WHITE, 26)
	cab.add_child(_reloj)
	_badge = _texto("", Color.WHITE, 15)
	_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cab.add_child(_badge)
	caja.add_child(cab)
	caja.add_child(HSeparator.new())
	var filas := [["veh", "Vehículos"], ["vel", "Velocidad media"], ["det", "Detenidos"], ["sal", "Han salido"],
		["peat", "Peatones"], ["cho", "Choques"], ["amb", "Ambulancias"], ["cam", "Cámara"]]
	for f in filas:
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 18)
		var l := _texto(f[1], Color(0.62, 0.68, 0.76), 13)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(l)
		var v := _texto("", Color.WHITE, 15)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_vals[f[0]] = v
		fila.add_child(v)
		caja.add_child(fila)
	_stats.custom_minimum_size = Vector2(230, 0)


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
	h.add_child(_boton("h4", "Curva  [U]", Vector2(112, 34), func() -> void: herramienta.emit(EditorRed.Herramienta.CURVA)))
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
	var ayuda := _texto("Calle: clic para cada punto; clic derecho o Esc termina. Curva: inicio, control y fin. Rueda: zoom. Arrastrar con botón central o derecho: mover el mapa.", Color(0.52, 0.58, 0.65), 11)
	ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ayuda.custom_minimum_size = Vector2(250, 0)
	caja.add_child(ayuda)


func _armar_seleccion(caja: VBoxContainer) -> void:
	_sel_titulo = _texto("", Color.WHITE, 16)
	caja.add_child(_sel_titulo)
	var f1 := _fila_paso("sel_carriles", "Carriles/sentido", func(d: int) -> void: editor.cambiar_carriles(d))
	var f2 := _fila_paso("sel_limite", "Límite km/h", func(d: int) -> void: editor.cambiar_limite(d * 10.0))
	var f3 := _fila_paso("sel_verde", "Verde (s)", func(d: int) -> void: editor.cambiar_verde(d))
	var f4 := _fila_paso("sel_flujo", "Caudal (%)", func(d: int) -> void: editor.cambiar_flujo(d * 25))
	var f5 := _boton("sel_fases", "", Vector2(0, 28), func() -> void: editor.alternar_fases())
	_sel_filas = {"tramo": [f1, f2], "semaforo": [f3, f5], "extremo": [f4]}
	caja.add_child(f1)
	caja.add_child(f2)
	caja.add_child(f3)
	caja.add_child(f5)
	caja.add_child(f4)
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
	caja.add_child(_titulo("Sucesos"))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.add_child(_boton("t_peatones", "Peatones", Vector2(86, 30), func() -> void: alternar.emit("peatones")))
	h.add_child(_boton("t_ambulancias", "Ambulancias", Vector2(104, 30), func() -> void: alternar.emit("ambulancias")))
	h.add_child(_boton("t_choques", "Choques", Vector2(80, 30), func() -> void: alternar.emit("choques")))
	caja.add_child(h)
	caja.add_child(_fila_paso("peat_ritmo", "Peatones/min por senda", func(d: int) -> void: peatones_ritmo.emit(d * 1.0), 150.0))
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 6)
	r.add_child(_boton("t_graficos", "Gráficos [G]", Vector2(110, 30), func() -> void: alternar.emit("graficos")))
	r.add_child(_boton("exportar", "Exportar reporte [E]", Vector2(160, 30), func() -> void: exportar.emit()))
	caja.add_child(r)
	var n := HBoxContainer.new()
	n.add_theme_constant_override("separation", 6)
	n.add_child(_boton("menu_sim", "Menú", Vector2(70, 40), func() -> void: volver_al_menu.emit()))
	n.add_child(_boton("editar", "EDITAR LA RED", Vector2(190, 40), func() -> void: editar.emit()))
	caja.add_child(n)
	var ayuda := _texto("Clic en un vehículo: seguirlo. Tab: siguiente. 1-4: cámara. F: centrar. H: ocultar panel.", Color(0.52, 0.58, 0.65), 11)
	ayuda.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ayuda.custom_minimum_size = Vector2(300, 0)
	caja.add_child(ayuda)


func _armar_graficos() -> void:
	_panel_graf = _crear_panel(Vector2(0, 0))
	_panel_graf.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_panel_graf.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel_graf.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel_graf.offset_right = -14
	_panel_graf.offset_bottom = -44
	_panel_graf.visible = false
	var caja := _panel_graf.get_child(0) as VBoxContainer
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 6)
	_titulo_graf = _texto(TITULOS_GRAFICOS[0], Color(0.78, 0.82, 0.88), 13)
	_titulo_graf.custom_minimum_size = Vector2(290, 0)
	fila.add_child(_titulo_graf)
	fila.add_child(_boton("graf_prev", "<", Vector2(28, 24), func() -> void: cambiar_grafico(-1)))
	fila.add_child(_boton("graf_next", ">", Vector2(28, 24), func() -> void: cambiar_grafico(1)))
	caja.add_child(fila)
	_grafico = Grafico.new()
	_grafico.custom_minimum_size = Vector2(380, 172)
	_grafico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caja.add_child(_grafico)


func cambiar_grafico(d: int) -> void:
	_modo_graf = (_modo_graf + d + TITULOS_GRAFICOS.size()) % TITULOS_GRAFICOS.size()
	_grafico.modo = _modo_graf
	_titulo_graf.text = TITULOS_GRAFICOS[_modo_graf]


func poner_simulacion(sim: SimulacionRed) -> void:
	_grafico.sim = sim


# --------------------------------------------------
# Estado
# --------------------------------------------------
func poner_modo_sim(sim: bool) -> void:
	_modo_sim = sim
	_panel_edicion.visible = not sim
	_panel_sim.visible = sim
	_panel_graf.visible = sim and mostrar_graficos
	_panel_sel.visible = false
	_stats.visible = sim
	refrescar()


func ocultar_todo(oculto: bool) -> void:
	for p in [_panel_edicion, _panel_sim, _stats, _panel_graf]:
		if p == _stats:
			p.visible = _modo_sim and not oculto
		elif p == _panel_graf:
			p.visible = _modo_sim and mostrar_graficos and not oculto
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
	for i in range(5):
		_pintar(_botones["h%d" % i], C_ON if editor.herramienta == i else C_OFF, editor.herramienta == i)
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
	var es_nodo: bool = editor.sel_tipo == "nodo" and red.nodos.has(editor.sel_id)
	for f in _sel_filas["semaforo"]:
		f.visible = es_nodo and red.grado(editor.sel_id) >= 3
	for f in _sel_filas["extremo"]:
		f.visible = es_nodo and red.grado(editor.sel_id) == 1
	if es_nodo:
		_etiquetas["sel_flujo"].text = "%d" % int(red.nodos[editor.sel_id].get("flujo", 100))
		var uno: bool = str(red.nodos[editor.sel_id].get("fases", "pares")) == "uno"
		(_botones["sel_fases"] as Button).text = "Fases: un brazo por vez" if uno else "Fases: calles opuestas juntas"
		_pintar(_botones["sel_fases"], C_ON if uno else C_OFF, uno)


func actualizar_sim(sim: SimulacionRed, rig: CamaraRig) -> void:
	if not _modo_sim:
		return
	var seg := int(sim.tiempo)
	_reloj.text = "%d:%02d" % [seg / 60, seg % 60]
	if Ajustes.pausado:
		_badge.text = "PAUSA"
		_badge.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	else:
		_badge.text = "×%d" % sim.escala_tiempo
		_badge.add_theme_color_override("font_color", Color(0.45, 0.68, 0.95))
	var vm := sim.velocidad_promedio_kmh()
	var det := sim.detenidos()
	var n := sim.vehiculos.size()
	_vals["veh"].text = str(n)
	_vals["vel"].text = "%d km/h" % roundi(vm)
	_vals["vel"].add_theme_color_override("font_color", C_SEMAFORO[0] if (n == 0 or vm >= 25.0) else (C_SEMAFORO[1] if vm >= 12.0 else C_SEMAFORO[2]))
	_vals["det"].text = str(det)
	var frac := float(det) / maxf(1.0, float(n))
	_vals["det"].add_theme_color_override("font_color", C_SEMAFORO[0] if frac < 0.2 else (C_SEMAFORO[1] if frac < 0.45 else C_SEMAFORO[2]))
	_vals["sal"].text = str(sim.salidas)
	_vals["peat"].text = "%d cruzan · %d esperan" % [sim.peatones.cruzando(), sim.peatones.esperando()]
	_vals["cho"].text = str(sim.stats.choques)
	_vals["cho"].add_theme_color_override("font_color", C_SEMAFORO[2] if sim.stats.choques > 0 else Color.WHITE)
	_vals["amb"].text = str(sim.stats.ambulancias)
	_vals["cam"].text = CamaraRig.NOMBRES[rig.modo]
	_etiquetas["peat_ritmo"].text = "%d" % roundi(sim.peatones.por_minuto)
	_pintar(_botones["t_peatones"], C_VERDE if Ajustes.peatones_activados else C_OFF, Ajustes.peatones_activados)
	_pintar(_botones["t_ambulancias"], C_VERDE if Ajustes.ambulancias_activadas else C_OFF, Ajustes.ambulancias_activadas)
	_pintar(_botones["t_choques"], C_VERDE if Ajustes.choques_activados else C_OFF, Ajustes.choques_activados)
	_pintar(_botones["t_graficos"], C_ON if mostrar_graficos else C_OFF, mostrar_graficos)
	_etiquetas["vel"].text = "×%d" % sim.escala_tiempo
	_etiquetas["caudal"].text = "%d" % roundi(sim.caudal)
	(_botones["pausa"] as Button).text = "Continuar [Espacio]" if Ajustes.pausado else "Pausa [Espacio]"
	_pintar(_botones["pausa"], C_ROJO if Ajustes.pausado else C_OFF, Ajustes.pausado)
	_pintar(_botones["noche"], C_ON if Ajustes.noche else C_OFF, Ajustes.noche)
	_pintar(_botones["lluvia"], C_ON if Ajustes.clima == "lluvia" else C_OFF, Ajustes.clima == "lluvia")


func sobre_panel(pos: Vector2) -> bool:
	## true si el puntero está sobre algún panel (el clic no debe llegar al mapa).
	for p in [_panel_edicion, _panel_sim, _panel_sel, _panel_graf]:
		if p.visible and Rect2(p.position, p.size).has_point(pos):
			return true
	return false
