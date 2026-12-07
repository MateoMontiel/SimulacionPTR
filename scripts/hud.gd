class_name Hud
extends Control
## HUD de la simulación, armado con nodos de Godot y organizado en paneles por función:
##   - arriba a la izquierda : estadísticas en vivo
##   - arriba a la derecha   : estado del semáforo y cronómetro
##   - abajo a la izquierda  : controles (simulación, entorno, parámetros, eventos)
##   - abajo a la derecha    : gráficos de estadísticas
##   - arriba al centro      : avisos temporales
## La tecla H alterna entre HUD completo, sólo estadísticas y sin HUD.

signal pedido(accion: String)

const C_PANEL := Color(0.075, 0.095, 0.135, 0.88)
const C_BORDE := Color(0.31, 0.35, 0.43)
const C_TEXTO := Color(0.90, 0.94, 1.0)
const C_SUAVE := Color(0.66, 0.72, 0.80)
const C_BUENO := Color(0.45, 0.90, 0.55)
const C_MEDIO := Color(1.0, 0.82, 0.35)
const C_MALO := Color(1.0, 0.45, 0.42)

const GRIS := [Color(0.235, 0.267, 0.314), Color(0.314, 0.353, 0.431)]
const ROJO := [Color(0.588, 0.157, 0.157), Color(0.745, 0.235, 0.235)]
const AZUL := [Color(0.157, 0.431, 0.784), Color(0.196, 0.510, 0.902)]
const VERDE := [Color(0.149, 0.561, 0.255), Color(0.180, 0.702, 0.318)]
const AMARILLO := [Color(0.745, 0.588, 0.157), Color(0.863, 0.686, 0.235)]
const TURQUESA := [Color(0.118, 0.627, 0.549), Color(0.157, 0.725, 0.627)]
const NARANJA := [Color(0.706, 0.471, 0.157), Color(0.863, 0.588, 0.196)]

const TITULOS_GRAFICOS: Array[String] = [
	"Velocidad y detenidos (últimos 60 s)",
	"Vehículos que salieron, por sentido",
	"Composición del tráfico actual",
	"Eventos acumulados",
]

var sim: Simulacion
var modo: int = 0               # 0 completo, 1 sólo estadísticas, 2 oculto
var mostrar_graficos: bool = true
var _grafico_idx: int = 0

var _p_stats: PanelContainer
var _reloj: Label
var _badge: Label
var _p_sem: Panel
var _p_ctrl: Panel
var _p_graf: Panel
var _grafico: Grafico
var _titulo_graf: Label
var _avisos: VBoxContainer
var _etiqueta_pausa: Label
var _pista: Label
var _lbl: Dictionary = {}
var _botones: Dictionary = {}       # clave -> {boton, on, off, activo}
var _valores: Dictionary = {}
var _acumulado: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crear_stats()
	_crear_semaforo()
	_crear_controles()
	_crear_graficos()
	_crear_avisos()
	_aplicar_modo()


# --------------------------------------------------
# Construcción
# --------------------------------------------------
func _estilo(color: Color, borde: Color = C_BORDE, radio: int = 8, ancho_borde: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = borde
	s.set_border_width_all(ancho_borde)
	s.set_corner_radius_all(radio)
	return s


func _nuevo_panel(izq: float, sup: float, der: float, inf: float, ancla_h: float, ancla_v: float) -> Panel:
	## Panel anclado a una esquina: los offsets son respecto de la esquina elegida.
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", _estilo(C_PANEL, C_BORDE, 12))
	p.anchor_left = ancla_h
	p.anchor_right = ancla_h
	p.anchor_top = ancla_v
	p.anchor_bottom = ancla_v
	p.offset_left = izq
	p.offset_top = sup
	p.offset_right = der
	p.offset_bottom = inf
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(p)
	return p


func _etiqueta(padre: Control, texto: String, pos: Vector2, tam: int = 15, color: Color = C_TEXTO) -> Label:
	var l := Label.new()
	l.text = texto
	l.position = pos
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if padre != null:
		padre.add_child(l)
	return l


func _boton(padre: Control, clave: String, texto: String, pos: Vector2, tam: Vector2, accion: String, colores: Array) -> Button:
	var b := Button.new()
	b.text = texto
	b.position = pos
	b.size = tam
	b.focus_mode = Control.FOCUS_NONE       # así la barra espaciadora no "aprieta" botones
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.pressed.connect(func() -> void: pedido.emit(accion))
	padre.add_child(b)
	_botones[clave] = {"boton": b, "on": colores, "off": GRIS, "activo": null}
	_fijar_estilo(clave, true)
	return b


func _fijar_estilo(clave: String, activo: bool) -> void:
	var d: Dictionary = _botones[clave]
	if d["activo"] == activo:
		return
	d["activo"] = activo
	var par: Array = d["on"] if activo else d["off"]
	var b: Button = d["boton"]
	b.add_theme_stylebox_override("normal", _estilo(par[0]))
	b.add_theme_stylebox_override("hover", _estilo(par[1]))
	b.add_theme_stylebox_override("pressed", _estilo(par[1].lightened(0.1)))


func _crear_stats() -> void:
	## Tarjeta de estadísticas: reloj de la simulación, estado (velocidad o pausa) y una fila por dato.
	_p_stats = PanelContainer.new()
	var est := _estilo(C_PANEL, C_BORDE, 12)
	est.set_content_margin_all(12)
	_p_stats.add_theme_stylebox_override("panel", est)
	_p_stats.position = Vector2(10, 10)
	_p_stats.custom_minimum_size = Vector2(290, 0)
	_p_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_p_stats)
	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 3)
	_p_stats.add_child(caja)
	var cab := HBoxContainer.new()
	_reloj = _etiqueta(null, "0:00", Vector2.ZERO, 26)
	cab.add_child(_reloj)
	_badge = _etiqueta(null, "", Vector2.ZERO, 15)
	_badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cab.add_child(_badge)
	caja.add_child(cab)
	caja.add_child(HSeparator.new())
	for f in [["clima", "Clima"], ["vel", "Velocidad media"], ["veh", "Vehículos"], ["det", "Detenidos"],
			["cong", "Congestión"], ["peat", "Peatones"], ["cho", "Choques"], ["amb", "Ambulancias"]]:
		var fila := HBoxContainer.new()
		fila.add_theme_constant_override("separation", 14)
		var l := _etiqueta(null, f[1], Vector2.ZERO, 13, C_SUAVE)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fila.add_child(l)
		var v := _etiqueta(null, "", Vector2.ZERO, 15)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_lbl[f[0]] = v
		fila.add_child(v)
		caja.add_child(fila)


func _crear_semaforo() -> void:
	_p_sem = _nuevo_panel(-250, 10, -10, 114, 1.0, 0.0)
	_p_sem.draw.connect(_dibujar_semaforo)


func _crear_controles() -> void:
	_p_ctrl = _nuevo_panel(10, -290, 410, -10, 0.0, 0.9995)
	_etiqueta(_p_ctrl, "CONTROLES", Vector2(140, 1), 20)
	var t := _etiqueta(_p_ctrl, "Espacio: pausa · H: HUD · G: gráficos · N: noche · V: cámara", Vector2(30, 26), 12, C_SUAVE)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var x0 := 10.0
	var h := Vector2(0, 30)
	# Fila 1: simulación
	_boton(_p_ctrl, "pausa", "PAUSAR", Vector2(x0, 50), Vector2(100, 30), "pausa", ROJO)
	_boton(_p_ctrl, "reiniciar", "REINICIAR", Vector2(x0 + 105, 50), Vector2(110, 30), "reiniciar", VERDE)
	_boton(_p_ctrl, "semaforo", "FORZAR CAMBIO", Vector2(x0 + 220, 50), Vector2(160, 30), "cambiar_semaforo", AZUL)
	# Fila 2: entorno
	_boton(_p_ctrl, "seco", "SECO", Vector2(x0, 88), Vector2(89, 30), "clima:seco", AZUL)
	_boton(_p_ctrl, "lluvia", "LLUVIA", Vector2(x0 + 97, 88), Vector2(89, 30), "clima:lluvia", TURQUESA)
	_boton(_p_ctrl, "estrecha", "ESTRECHA", Vector2(x0 + 194, 88), Vector2(89, 30), "avenida:estrecha", NARANJA)
	_boton(_p_ctrl, "ancha", "ANCHA", Vector2(x0 + 291, 88), Vector2(89, 30), "avenida:ancha", AZUL)
	# Fila 3: parámetros (-/+)
	var nombres := ["caudal", "vel", "dur"]
	for i in range(3):
		var bx := x0 + i * 128.0
		_boton(_p_ctrl, nombres[i] + "_dec", "-", Vector2(bx, 126), Vector2(26, 30), nombres[i] + ":-", GRIS)
		_boton(_p_ctrl, nombres[i] + "_inc", "+", Vector2(bx + 98, 126), Vector2(26, 30), nombres[i] + ":+", GRIS)
		var l := _etiqueta(_p_ctrl, "", Vector2(bx + 26, 126), 14)
		l.size = Vector2(72, 30)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_valores[nombres[i]] = l
	# Fila 4: eventos
	_boton(_p_ctrl, "giros", "GIROS", Vector2(x0, 164), Vector2(64, 30), "toggle:giros", VERDE)
	_boton(_p_ctrl, "peatones", "PEATONES", Vector2(x0 + 74, 164), Vector2(92, 30), "toggle:peatones", VERDE)
	_boton(_p_ctrl, "ambulancias", "AMBULANCIA", Vector2(x0 + 176, 164), Vector2(112, 30), "toggle:ambulancias", VERDE)
	_boton(_p_ctrl, "choques", "CHOQUES", Vector2(x0 + 298, 164), Vector2(82, 30), "toggle:choques", VERDE)
	# Fila 5: vistas y archivos
	_boton(_p_ctrl, "graficos", "GRÁFICOS", Vector2(x0, 202), Vector2(90, 30), "graficos", AZUL)
	_boton(_p_ctrl, "exportar", "EXPORTAR", Vector2(x0 + 95, 202), Vector2(90, 30), "exportar", GRIS)
	_boton(_p_ctrl, "noche", "NOCHE", Vector2(x0 + 190, 202), Vector2(75, 30), "toggle:noche", AZUL)
	_boton(_p_ctrl, "menu", "MENÚ", Vector2(x0 + 270, 202), Vector2(110, 30), "menu", GRIS)
	# Fila 6: cámara 3D
	_boton(_p_ctrl, "camara", "CÁMARA: ORBITAL", Vector2(x0, 240), Vector2(260, 30), "camara", AZUL)
	_boton(_p_ctrl, "camara_sig", "VEHÍCULO ▶", Vector2(x0 + 270, 240), Vector2(110, 30), "camara_sig", GRIS)
	var ayudas := {
		"pausa": "Pausar o reanudar [Espacio]", "reiniciar": "Reinicia la simulación desde cero",
		"semaforo": "Fuerza el cambio de fase del semáforo", "seco": "Clima seco", "lluvia": "Lluvia: menos velocidad y más distancia",
		"estrecha": "Avenida estrecha (1 carril por sentido)", "ancha": "Avenida ancha (2 carriles por sentido)",
		"caudal_dec": "Menos autos", "caudal_inc": "Más autos", "vel_dec": "Más lenta", "vel_inc": "Más rápida",
		"dur_dec": "Verde más corto", "dur_inc": "Verde más largo", "giros": "Activa o desactiva los giros",
		"peatones": "Activa o desactiva los peatones", "ambulancias": "Activa o desactiva las ambulancias",
		"choques": "Activa o desactiva los choques", "graficos": "Mostrar u ocultar gráficos [G]",
		"exportar": "Exporta el reporte a CSV y JSON [E]", "noche": "Modo noche [N]", "menu": "Volver al menú principal",
		"camara": "Cambiar el modo de cámara [V]", "camara_sig": "Seguir el siguiente vehículo [Tab]",
	}
	for clave in ayudas:
		(_botones[clave]["boton"] as Button).tooltip_text = ayudas[clave]


func _crear_graficos() -> void:
	_p_graf = _nuevo_panel(-410, -232, -10, -10, 1.0, 1.0)
	_titulo_graf = _etiqueta(_p_graf, TITULOS_GRAFICOS[0], Vector2(12, 6), 13)
	_boton(_p_graf, "graf_prev", "<", Vector2(334, 5), Vector2(26, 24), "graf:-", GRIS)
	_boton(_p_graf, "graf_next", ">", Vector2(366, 5), Vector2(26, 24), "graf:+", GRIS)
	_grafico = Grafico.new()
	_grafico.sim = sim
	_grafico.position = Vector2(10, 40)
	_grafico.size = Vector2(380, 172)
	_grafico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_p_graf.add_child(_grafico)


func _crear_avisos() -> void:
	_avisos = VBoxContainer.new()
	_avisos.anchor_left = 0.5
	_avisos.anchor_right = 0.5
	_avisos.offset_left = -330
	_avisos.offset_right = 330
	_avisos.offset_top = 12
	_avisos.alignment = BoxContainer.ALIGNMENT_BEGIN
	_avisos.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_avisos)

	_etiqueta_pausa = Label.new()
	_etiqueta_pausa.text = "PAUSA"
	var ls := LabelSettings.new()
	ls.font_size = 38
	ls.font_color = Color(1.0, 0.86, 0.08)
	ls.outline_size = 6
	ls.outline_color = Color(0, 0, 0, 0.7)
	_etiqueta_pausa.label_settings = ls
	_etiqueta_pausa.anchor_left = 0.5
	_etiqueta_pausa.anchor_right = 0.5
	_etiqueta_pausa.offset_left = -100
	_etiqueta_pausa.offset_right = 100
	_etiqueta_pausa.offset_top = 150
	_etiqueta_pausa.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_etiqueta_pausa.visible = false
	_etiqueta_pausa.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_etiqueta_pausa)

	_pista = Label.new()
	_pista.add_theme_font_size_override("font_size", 12)
	_pista.add_theme_color_override("font_color", Color(0.78, 0.82, 0.88, 0.8))
	_pista.anchor_top = 1.0
	_pista.anchor_bottom = 1.0
	_pista.offset_left = 12
	_pista.offset_top = -26
	_pista.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_pista)


# --------------------------------------------------
# Interacción
# --------------------------------------------------
func avisar(texto: String, color: Color = Color.WHITE) -> void:
	## Aviso temporal arriba al centro: aparece, se queda unos segundos y se desvanece.
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _estilo(Color(0.075, 0.095, 0.135, 0.92), C_BORDE, 8))
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margen := MarginContainer.new()
	margen.add_theme_constant_override("margin_left", 14)
	margen.add_theme_constant_override("margin_right", 14)
	margen.add_theme_constant_override("margin_top", 5)
	margen.add_theme_constant_override("margin_bottom", 5)
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", color)
	margen.add_child(l)
	p.add_child(margen)
	p.modulate.a = 0.0
	_avisos.add_child(p)
	while _avisos.get_child_count() > 3:
		_avisos.get_child(0).queue_free()
		_avisos.remove_child(_avisos.get_child(0))
	var tw := create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.2)
	tw.tween_interval(3.4)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)


func set_camara(texto: String) -> void:
	## Muestra el modo de cámara actual en el botón de cámara.
	if _botones.has("camara"):
		(_botones["camara"]["boton"] as Button).text = "CÁMARA: %s" % texto.to_upper()


func alternar_modo() -> void:
	modo = (modo + 1) % 3
	_aplicar_modo()


func alternar_graficos() -> void:
	mostrar_graficos = not mostrar_graficos
	_aplicar_modo()


func cambiar_grafico(delta: int) -> void:
	_grafico_idx = (_grafico_idx + delta + TITULOS_GRAFICOS.size()) % TITULOS_GRAFICOS.size()
	_grafico.modo = _grafico_idx
	_titulo_graf.text = TITULOS_GRAFICOS[_grafico_idx]


func _aplicar_modo() -> void:
	_p_stats.visible = modo <= 1
	_p_sem.visible = modo <= 1
	_p_ctrl.visible = modo == 0
	_p_graf.visible = modo == 0 and mostrar_graficos
	_pista.text = "[H] más opciones" if modo == 1 else ("[H] mostrar HUD" if modo == 2 else "")


# --------------------------------------------------
# Actualización y dibujo
# --------------------------------------------------
func _process(delta: float) -> void:
	if sim == null:
		return
	_grafico.sim = sim
	_etiqueta_pausa.visible = Ajustes.pausado and modo != 2
	_p_sem.queue_redraw()
	_acumulado += delta
	if _acumulado < 0.1:
		return
	_acumulado = 0.0

	var m := Estadisticas.metricas_actuales(sim.vehiculos)
	var lluvia := Ajustes.clima == "lluvia"
	var reduccion := roundi(100.0 * (1.0 - Ajustes.idm_f_vel_lluvia))
	var seg := int(sim.stats.tiempo_s())
	_reloj.text = "%d:%02d" % [seg / 60, seg % 60]
	if Ajustes.pausado:
		_badge.text = "PAUSA"
		_badge.add_theme_color_override("font_color", C_MALO)
	else:
		_badge.text = "%.1f×" % Ajustes.velocidad_multiplicador
		_badge.add_theme_color_override("font_color", Color(0.45, 0.68, 0.95))
	_lbl["clima"].text = "Lluvioso (vel. -%d%%)" % reduccion if lluvia else "Seco"
	var vm: float = m["vel_prom_kmh"]
	_lbl["vel"].text = "%.1f km/h" % vm
	_lbl["vel"].add_theme_color_override("font_color", C_BUENO if (m["visibles"] == 0 or vm >= 25.0) else (C_MEDIO if vm >= 12.0 else C_MALO))
	_lbl["veh"].text = str(m["visibles"])
	_lbl["det"].text = str(m["detenidos"])
	var cong: String = m["congestion"]
	_lbl["cong"].text = cong
	var col := C_BUENO
	if cong == "Alta":
		col = C_MALO
	elif cong == "Moderada":
		col = C_MEDIO
	_lbl["cong"].add_theme_color_override("font_color", col)
	_lbl["det"].add_theme_color_override("font_color", col)
	_lbl["peat"].text = "%d cruzan · %d esperan" % [sim.peatones.cruzando(), sim.peatones.esperando()]
	_lbl["cho"].text = str(sim.stats.choques)
	_lbl["cho"].add_theme_color_override("font_color", C_MALO if sim.stats.choques > 0 else C_TEXTO)
	_lbl["amb"].text = str(sim.stats.ambulancias)

	if modo == 0:
		_valores["caudal"].text = "Autos %d" % Ajustes.target_vehiculos
		_valores["vel"].text = "Vel %.1fx" % Ajustes.velocidad_multiplicador
		_valores["dur"].text = ("Sem %ds" % roundi(Ajustes.verde_h_s)) if is_equal_approx(Ajustes.verde_h_s, Ajustes.verde_v_s) else ("Sem %d/%ds" % [roundi(Ajustes.verde_h_s), roundi(Ajustes.verde_v_s)])
		_botones["pausa"]["boton"].text = "REANUDAR" if Ajustes.pausado else "PAUSAR"
		_botones["pausa"]["on"] = AMARILLO if Ajustes.pausado else ROJO
		_botones["pausa"]["activo"] = null
		_fijar_estilo("pausa", true)
		_fijar_estilo("seco", Ajustes.clima == "seco")
		_fijar_estilo("lluvia", Ajustes.clima == "lluvia")
		_fijar_estilo("estrecha", Ajustes.tipo_avenida == "estrecha")
		_fijar_estilo("ancha", Ajustes.tipo_avenida == "ancha")
		_fijar_estilo("giros", Ajustes.giros_activados)
		_fijar_estilo("peatones", Ajustes.peatones_activados)
		_fijar_estilo("ambulancias", Ajustes.ambulancias_activadas)
		_fijar_estilo("choques", Ajustes.choques_activados)
		_fijar_estilo("graficos", mostrar_graficos)
		_fijar_estilo("noche", Ajustes.noche)


func _dibujar_semaforo() -> void:
	var s := sim.semaforo
	var fuente := get_theme_default_font()
	var luces := [
		["rojo", Color(1.0, 0.16, 0.14), Color(0.31, 0.08, 0.08)],
		["amarillo", Color(1.0, 0.82, 0.10), Color(0.31, 0.27, 0.04)],
		["verde", Color(0.18, 1.0, 0.45), Color(0.04, 0.31, 0.12)],
	]
	var filas := [["Este / Oeste", s.horizontal, 22.0], ["Norte / Sur", s.vertical, 48.0]]
	for fila in filas:
		_p_sem.draw_string(fuente, Vector2(12, fila[2] + 5.0), fila[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, C_TEXTO)
		for i in range(3):
			var c: Array = luces[i]
			var encendida: bool = fila[1] == c[0]
			_p_sem.draw_circle(Vector2(178 + i * 22, fila[2]), 7.0, c[1] if encendida else c[2])
			if encendida:
				_p_sem.draw_circle(Vector2(178 + i * 22, fila[2]), 12.0, Color(c[1].r, c[1].g, c[1].b, 0.25))
	_p_sem.draw_string(fuente, Vector2(12, 82), "Cambia en %d s" % s.segundos_restantes(), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.78, 0.82, 0.88))
	var barra := Rect2(12, 92, 216, 6)
	_p_sem.draw_rect(barra, Color(0.18, 0.21, 0.26))
	_p_sem.draw_rect(Rect2(barra.position, Vector2(barra.size.x * s.fraccion_restante(), barra.size.y)), Color(0.34, 0.71, 0.91))
