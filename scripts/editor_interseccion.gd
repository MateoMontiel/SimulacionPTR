class_name EditorInterseccion
extends PanelContainer
## Panel para armar la intersección antes de empezar: carriles de cada calle, brazos que existen,
## caudal de cada brazo, giros y tiempos del semáforo. Los cambios de geometría se ven en vivo en la
## vista 3D (que queda visible a la derecha del panel).

signal cambio(geometria: bool)       # algo se modificó; `geometria` = hay que reconstruir el mundo
signal listo

const FUENTE := 15
const NOMBRES_BRAZO := {"N": "Norte", "S": "Sur", "O": "Oeste", "E": "Este"}
const C_ON := Color(0.15, 0.56, 0.25)
const C_OFF := Color(0.235, 0.267, 0.314)
const C_AZUL := Color(0.157, 0.431, 0.784)

var _valores: Dictionary = {}        # clave -> Label con el valor
var _botones: Dictionary = {}        # clave -> Button
var _estado: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var estilo := StyleBoxFlat.new()
	estilo.bg_color = Color(0.07, 0.09, 0.12, 0.93)
	estilo.set_corner_radius_all(14)
	estilo.set_border_width_all(1)
	estilo.border_color = Color(1, 1, 1, 0.14)
	estilo.set_content_margin_all(16)
	add_theme_stylebox_override("panel", estilo)

	var caja := VBoxContainer.new()
	caja.add_theme_constant_override("separation", 8)
	add_child(caja)

	var titulo := Label.new()
	titulo.text = "ARMAR LA INTERSECCIÓN"
	titulo.add_theme_font_size_override("font_size", 22)
	titulo.add_theme_color_override("font_color", Color.WHITE)
	caja.add_child(titulo)
	var ayuda := Label.new()
	ayuda.text = "Los cambios se ven en vivo. Rueda: zoom · botón derecho: girar."
	ayuda.add_theme_font_size_override("font_size", 12)
	ayuda.add_theme_color_override("font_color", Color(0.52, 0.58, 0.65))
	caja.add_child(ayuda)

	caja.add_child(_seccion("Carriles por sentido"))
	caja.add_child(_fila_paso("carriles_h", "Calle horizontal (E-O)", func(d: int) -> void: _carriles("h", d)))
	caja.add_child(_fila_paso("carriles_v", "Calle vertical (N-S)", func(d: int) -> void: _carriles("v", d)))

	caja.add_child(_seccion("Brazos (mínimo 3: cruz o T)"))
	var brazos := HBoxContainer.new()
	brazos.add_theme_constant_override("separation", 8)
	for b in ["N", "O", "E", "S"]:
		var boton := _boton("brazo_" + b, NOMBRES_BRAZO[b], Vector2(84, 34), func() -> void: _alternar_brazo(b))
		brazos.add_child(boton)
	caja.add_child(brazos)

	caja.add_child(_seccion("Caudal que entra por cada brazo"))
	for b in ["N", "O", "E", "S"]:
		caja.add_child(_fila_paso("flujo_" + b, NOMBRES_BRAZO[b], func(d: int) -> void: _flujo(b, d)))

	caja.add_child(_seccion("Giros"))
	caja.add_child(_boton("giros", "Giros activados", Vector2(0, 32), func() -> void: _alternar_giros()))
	caja.add_child(_fila_paso("p_der", "A la derecha", func(d: int) -> void: _prob("der", d)))
	caja.add_child(_fila_paso("p_izq", "A la izquierda", func(d: int) -> void: _prob("izq", d)))

	caja.add_child(_seccion("Semáforo (verde de cada calle)"))
	caja.add_child(_fila_paso("verde_h", "Calle horizontal", func(d: int) -> void: _verde("h", d)))
	caja.add_child(_fila_paso("verde_v", "Calle vertical", func(d: int) -> void: _verde("v", d)))

	var acciones := HBoxContainer.new()
	acciones.add_theme_constant_override("separation", 8)
	acciones.add_child(_boton("restablecer", "Restablecer", Vector2(112, 38), _restablecer))
	acciones.add_child(_boton("guardar", "Guardar", Vector2(96, 38), _guardar))
	acciones.add_child(_boton("listo", "LISTO", Vector2(112, 38), func() -> void: listo.emit()))
	caja.add_child(acciones)

	_estado = Label.new()
	_estado.add_theme_font_size_override("font_size", 12)
	_estado.add_theme_color_override("font_color", Color(0.59, 0.92, 0.67))
	_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_estado.custom_minimum_size = Vector2(340, 0)
	caja.add_child(_estado)
	refrescar()


# --------------------------------------------------
# Construcción de controles
# --------------------------------------------------
func _seccion(texto: String) -> Control:
	var l := Label.new()
	l.text = texto.to_upper()
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(0.45, 0.68, 0.95))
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
	_pintar(b, C_OFF)
	return b


func _estilo(color: Color, borde: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(8)
	s.set_border_width_all(2 if borde else 1)
	s.border_color = Color.WHITE if borde else Color(1, 1, 1, 0.12)
	return s


func _pintar(b: Button, color: Color, activo: bool = false) -> void:
	b.add_theme_stylebox_override("normal", _estilo(color, activo))
	b.add_theme_stylebox_override("hover", _estilo(color.lightened(0.15), true))
	b.add_theme_stylebox_override("pressed", _estilo(color.lightened(0.25), true))
	b.add_theme_stylebox_override("disabled", _estilo(Color(0.14, 0.16, 0.19), false))


func _fila_paso(clave: String, texto: String, accion: Callable) -> Control:
	## Fila "texto   [-]  valor  [+]"; `accion` recibe -1 o +1.
	var fila := HBoxContainer.new()
	fila.add_theme_constant_override("separation", 6)
	var l := Label.new()
	l.text = texto
	l.custom_minimum_size = Vector2(170, 0)
	l.add_theme_font_size_override("font_size", FUENTE)
	l.add_theme_color_override("font_color", Color(0.82, 0.86, 0.90))
	fila.add_child(l)
	fila.add_child(_boton(clave + "_menos", "–", Vector2(36, 30), func() -> void: accion.call(-1)))
	var v := Label.new()
	v.custom_minimum_size = Vector2(70, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_theme_font_size_override("font_size", FUENTE)
	v.add_theme_color_override("font_color", Color.WHITE)
	_valores[clave] = v
	fila.add_child(v)
	fila.add_child(_boton(clave + "_mas", "+", Vector2(36, 30), func() -> void: accion.call(1)))
	return fila


# --------------------------------------------------
# Acciones
# --------------------------------------------------
func _carriles(calle: String, d: int) -> void:
	if calle == "h":
		Ajustes.carriles_h = clampi(Ajustes.carriles_h + d, 1, 4)
	else:
		Ajustes.carriles_v = clampi(Ajustes.carriles_v + d, 1, 4)
	_cambio(true)


func _cantidad_brazos() -> int:
	var n := 0
	for b in Ajustes.NOMBRES_BRAZOS:
		if Ajustes.brazos[b]:
			n += 1
	return n


func _alternar_brazo(b: String) -> void:
	if Ajustes.brazos[b] and _cantidad_brazos() <= 3:
		_mensaje("Hace falta al menos tres brazos.", true)
		return
	Ajustes.brazos[b] = not Ajustes.brazos[b]
	_cambio(true)


func _flujo(b: String, d: int) -> void:
	if not Ajustes.brazos[b]:
		return
	Ajustes.flujo[b] = clampi(int(Ajustes.flujo[b]) + d * 25, 0, 200)
	_cambio(false)


func _alternar_giros() -> void:
	Ajustes.giros_activados = not Ajustes.giros_activados
	_cambio(false)


func _prob(cual: String, d: int) -> void:
	if cual == "der":
		Ajustes.g_prob_der = clampf(snappedf(Ajustes.g_prob_der + d * 0.05, 0.01), 0.0, 0.6)
	else:
		Ajustes.g_prob_izq = clampf(snappedf(Ajustes.g_prob_izq + d * 0.05, 0.01), 0.0, 0.6)
	_cambio(false)


func _verde(calle: String, d: int) -> void:
	if calle == "h":
		Ajustes.verde_h_s = clampf(Ajustes.verde_h_s + d, 2.0, 30.0)
		Ajustes.duracion_semaforo_segundos = Ajustes.verde_h_s
	else:
		Ajustes.verde_v_s = clampf(Ajustes.verde_v_s + d, 2.0, 30.0)
	_cambio(false)


func _restablecer() -> void:
	Ajustes.restablecer_interseccion()
	_mensaje("Intersección restablecida (cruz 2×2).", false)
	_cambio(true, false)


func _guardar() -> void:
	var ruta := Ajustes.guardar_interseccion()
	if ruta == "":
		_mensaje("No se pudo guardar el archivo.", true)
	else:
		_mensaje("Guardado en " + ruta, false)


func _cambio(geometria: bool, limpiar_mensaje: bool = true) -> void:
	Ajustes.normalizar_interseccion()
	if limpiar_mensaje:
		_estado.text = ""
	refrescar()
	cambio.emit(geometria)


func _mensaje(texto: String, error: bool) -> void:
	_estado.text = texto
	_estado.add_theme_color_override("font_color", Color(1.0, 0.51, 0.51) if error else Color(0.59, 0.92, 0.67))


# --------------------------------------------------
# Estado visual
# --------------------------------------------------
func refrescar() -> void:
	_valores["carriles_h"].text = str(Ajustes.carriles_h)
	_valores["carriles_v"].text = str(Ajustes.carriles_v)
	for b in Ajustes.NOMBRES_BRAZOS:
		var existe: bool = Ajustes.brazos[b]
		_pintar(_botones["brazo_" + b], C_ON if existe else C_OFF, existe)
		var v: Label = _valores["flujo_" + b]
		v.text = "%d %%" % int(Ajustes.flujo[b]) if existe else "—"
		_botones["flujo_%s_menos" % b].disabled = not existe
		_botones["flujo_%s_mas" % b].disabled = not existe
	_pintar(_botones["giros"], C_ON if Ajustes.giros_activados else C_OFF, Ajustes.giros_activados)
	_botones["giros"].text = "Giros activados" if Ajustes.giros_activados else "Giros desactivados"
	_valores["p_der"].text = "%d %%" % roundi(Ajustes.g_prob_der * 100.0)
	_valores["p_izq"].text = "%d %%" % roundi(Ajustes.g_prob_izq * 100.0)
	_valores["verde_h"].text = "%d s" % roundi(Ajustes.verde_h_s)
	_valores["verde_v"].text = "%d s" % roundi(Ajustes.verde_v_s)
	_pintar(_botones["listo"], C_ON, true)
	_pintar(_botones["guardar"], C_AZUL)
