class_name Mundo
extends Node2D
## Fondo estático de la escena: calles, sendas, cuadras con edificios, parque, farolas y charcos.
## Se dibuja una sola vez (Godot conserva los comandos) y se reconstruye cuando cambia la avenida
## o el clima.

## El mundo se dibuja más grande que la pantalla para que el zoom hacia afuera no muestre vacío.
const EXT := Rect2(-420.0, -320.0, 2240.0, 1440.0)

const C_VEREDA := Color(0.66, 0.65, 0.62)
const C_CORDON := Color(0.43, 0.42, 0.40)
const C_ASFALTO := Color(0.215, 0.22, 0.235)
const C_ASFALTO_MOJADO := Color(0.115, 0.125, 0.15)
const C_LINEA := Color(0.93, 0.93, 0.91)
const C_AMARILLA := Color(0.92, 0.72, 0.12)

const PALETA_TECHOS: Array[Color] = [
	Color(0.62, 0.50, 0.43), Color(0.44, 0.50, 0.58), Color(0.70, 0.64, 0.55), Color(0.48, 0.58, 0.52),
	Color(0.58, 0.45, 0.50), Color(0.72, 0.70, 0.66), Color(0.40, 0.44, 0.50),
]

var _rng := RandomNumberGenerator.new()
var _edificios: Array = []          # Dictionary: rect, alt, techo, pared, detalles
var _arboles: Array = []            # [Vector2, radio]
var _charcos: Array = []            # [Vector2, rx, ry]
var _lotes_parque: Array[Rect2] = []
var _farolas: Array[Vector2] = []
var _luces_farolas: Array[PointLight2D] = []
var _tex_asfalto: Texture2D = null
static var _tex_radial: Texture2D = null


func _ready() -> void:
	z_index = -10
	_tex_asfalto = _crear_textura_asfalto()
	reconstruir()


func reconstruir(semilla: int = -1) -> void:
	## Regenera el contenido y vuelve a dibujar. Mantiene la misma ciudad si no cambia la avenida.
	_rng.seed = semilla if semilla >= 0 else 20260
	_generar_cuadras()
	_generar_farolas()
	_generar_charcos()
	actualizar_luces()
	queue_redraw()


func actualizar_luces() -> void:
	for l in _luces_farolas:
		l.enabled = Ajustes.noche


# --------------------------------------------------
# Generación
# --------------------------------------------------
func _cuadrantes() -> Array[Rect2]:
	var m := Entorno.mitad_calle()
	var cx := Entorno.centro_x()
	var cy := Entorno.centro_y()
	return [
		Rect2(EXT.position.x, EXT.position.y, (cx - m) - EXT.position.x, (cy - m) - EXT.position.y),           # NO
		Rect2(cx + m, EXT.position.y, EXT.end.x - (cx + m), (cy - m) - EXT.position.y),                         # NE
		Rect2(EXT.position.x, cy + m, (cx - m) - EXT.position.x, EXT.end.y - (cy + m)),                         # SO
		Rect2(cx + m, cy + m, EXT.end.x - (cx + m), EXT.end.y - (cy + m)),                                      # SE
	]


func _generar_cuadras() -> void:
	_edificios.clear()
	_arboles.clear()
	_lotes_parque.clear()
	var cuadrantes := _cuadrantes()
	for i in range(cuadrantes.size()):
		var lote := cuadrantes[i].grow(-34.0)
		if i == 1:       # el cuadrante noreste es un parque
			_lotes_parque.append(lote)
			_generar_parque(lote)
		else:
			_generar_edificios(lote, i)


func _generar_edificios(lote: Rect2, indice: int) -> void:
	# Los edificios se acomodan en filas, pegados a la calle; atrás quedan patios.
	var y := lote.position.y
	var fila := 0
	while y < lote.end.y - 60.0:
		var alto_f := _rng.randf_range(95.0, 150.0)
		if y + alto_f > lote.end.y:
			alto_f = lote.end.y - y
		var x := lote.position.x
		while x < lote.end.x - 50.0:
			var w := _rng.randf_range(90.0, 175.0)
			if x + w > lote.end.x:
				w = lote.end.x - x
			if w < 60.0:
				break
			var r := Rect2(x, y, w, alto_f)
			var techo: Color = PALETA_TECHOS[_rng.randi() % PALETA_TECHOS.size()]
			var alt := _rng.randf_range(7.0, 20.0)
			var detalles: Array = []
			for k in range(_rng.randi_range(1, 3)):
				var tam := _rng.randf_range(10.0, 20.0)
				detalles.append(Rect2(r.position.x + _rng.randf_range(10.0, maxf(11.0, w - 30.0)),
						r.position.y + _rng.randf_range(10.0, maxf(11.0, alto_f - 30.0)), tam, tam * _rng.randf_range(0.6, 1.0)))
			_edificios.append({"rect": r, "alt": alt, "techo": techo, "pared": techo.darkened(0.32),
					"detalles": detalles, "cisterna": _rng.randf() < 0.3})
			x += w + _rng.randf_range(10.0, 22.0)
		y += alto_f + _rng.randf_range(16.0, 28.0)
		fila += 1


func _generar_parque(lote: Rect2) -> void:
	var intentos := 0
	while _arboles.size() < 26 and intentos < 400:
		var p := Vector2(_rng.randf_range(lote.position.x + 30.0, lote.end.x - 30.0),
				_rng.randf_range(lote.position.y + 30.0, lote.end.y - 30.0))
		var radio := _rng.randf_range(20.0, 34.0)
		var ok := true
		for a in _arboles:
			if p.distance_to(a[0]) < (radio + float(a[1])) * 0.85:
				ok = false
				break
		# deja libre el estanque central
		if ok and p.distance_to(lote.get_center()) < 90.0:
			ok = false
		if ok:
			_arboles.append([p, radio])
		intentos += 1


func _generar_farolas() -> void:
	_farolas.clear()
	for l in _luces_farolas:
		l.queue_free()
	_luces_farolas.clear()
	var m := Entorno.mitad_calle()
	var cx := Entorno.centro_x()
	var cy := Entorno.centro_y()
	var puntos: Array[Vector2] = []
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			puntos.append(Vector2(cx + sx * (m + 22.0), cy + sy * (m + 190.0)))    # a lo largo de la calle vertical
			puntos.append(Vector2(cx + sx * (m + 190.0), cy + sy * (m + 22.0)))    # a lo largo de la horizontal
			puntos.append(Vector2(cx + sx * (m + 22.0), cy + sy * (m + 520.0)))
			puntos.append(Vector2(cx + sx * (m + 520.0), cy + sy * (m + 22.0)))
	for p in puntos:
		_farolas.append(p)
		var luz := PointLight2D.new()
		luz.texture = _textura_radial()
		luz.texture_scale = 1.5
		luz.color = Color(1.0, 0.82, 0.52)
		luz.energy = 1.05
		luz.range_item_cull_mask = 3           # ilumina el suelo y también a los vehículos
		luz.position = p
		luz.enabled = Ajustes.noche
		add_child(luz)
		_luces_farolas.append(luz)


func _generar_charcos() -> void:
	_charcos.clear()
	if Ajustes.clima != "lluvia":
		return
	var m := Entorno.mitad_calle()
	var cx := Entorno.centro_x()
	var cy := Entorno.centro_y()
	for i in range(34):
		var horizontal := _rng.randf() < 0.5
		var p: Vector2
		if horizontal:
			p = Vector2(_rng.randf_range(0.0, Ajustes.ANCHO), cy + _rng.randf_range(-m + 14.0, m - 14.0))
		else:
			p = Vector2(cx + _rng.randf_range(-m + 14.0, m - 14.0), _rng.randf_range(0.0, Ajustes.ALTO))
		_charcos.append([p, _rng.randf_range(14.0, 34.0), _rng.randf_range(7.0, 14.0)])


# --------------------------------------------------
# Texturas
# --------------------------------------------------
func _crear_textura_asfalto() -> Texture2D:
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in range(n):
		for x in range(n):
			var v := rng.randf()
			var a := 0.0
			if v < 0.22:
				a = rng.randf_range(0.06, 0.20)       # granos claros
			elif v > 0.84:
				a = rng.randf_range(0.04, 0.16)       # granos oscuros
			var c := 1.0 if v < 0.5 else 0.0
			img.set_pixel(x, y, Color(c, c, c, a))
	return ImageTexture.create_from_image(img)


static func _textura_radial() -> Texture2D:
	if _tex_radial != null:
		return _tex_radial
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 256
	t.height = 256
	_tex_radial = t
	return _tex_radial


# --------------------------------------------------
# Dibujo
# --------------------------------------------------
static func _rect_redondeado(r: Rect2, radio: float, seg: int = 6) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var esquinas := [
		[Vector2(r.end.x - radio, r.position.y + radio), -PI / 2.0],
		[Vector2(r.end.x - radio, r.end.y - radio), 0.0],
		[Vector2(r.position.x + radio, r.end.y - radio), PI / 2.0],
		[Vector2(r.position.x + radio, r.position.y + radio), PI],
	]
	for e in esquinas:
		for i in range(seg + 1):
			var ang: float = e[1] + (PI / 2.0) * float(i) / seg
			pts.append(e[0] + Vector2(cos(ang), sin(ang)) * radio)
	return pts


func _draw() -> void:
	var m := Entorno.mitad_calle()
	var d := Entorno.dist_parada()
	var n := Entorno.num_carriles()
	var cx := Entorno.centro_x()
	var cy := Entorno.centro_y()
	var mojado := Ajustes.clima == "lluvia"
	var asfalto := C_ASFALTO_MOJADO if mojado else C_ASFALTO

	# Suelo y calles
	draw_rect(EXT, C_VEREDA)
	var banda_h := Rect2(EXT.position.x, cy - m, EXT.size.x, 2.0 * m)
	var banda_v := Rect2(cx - m, EXT.position.y, 2.0 * m, EXT.size.y)
	draw_rect(banda_h, asfalto)
	draw_rect(banda_v, asfalto)
	draw_texture_rect(_tex_asfalto, banda_h, true, Color(1, 1, 1, 0.55))
	draw_texture_rect(_tex_asfalto, banda_v, true, Color(1, 1, 1, 0.55))

	# Cuadras: vereda con cordón redondeado en las esquinas
	var cuadrantes := _cuadrantes()
	for q in cuadrantes:
		var poligono := _rect_redondeado(q, 30.0)
		draw_colored_polygon(poligono, C_VEREDA)
		var borde := poligono.duplicate()
		borde.append(poligono[0])
		draw_polyline(borde, C_CORDON, 3.0, true)
		# losetas de la vereda
		_dibujar_losetas(q)

	# Lotes: patio de los edificios y parque
	for i in range(cuadrantes.size()):
		var lote := cuadrantes[i].grow(-34.0)
		if i == 1:
			draw_colored_polygon(_rect_redondeado(lote, 16.0), Color(0.30, 0.52, 0.30))
			_dibujar_parque(lote)
		else:
			draw_colored_polygon(_rect_redondeado(lote, 10.0), Color(0.46, 0.45, 0.43))

	for b in _edificios:
		_dibujar_edificio(b)
	for a in _arboles:
		_dibujar_arbol(a[0], a[1])

	# Marcas viales
	_dibujar_marcas(m, d, n, cx, cy)

	# Farolas (el poste y el brazo; la luz es un PointLight2D que se enciende de noche)
	for p in _farolas:
		draw_circle(p + Vector2(4, 5), 5.0, Color(0, 0, 0, 0.30))
		draw_circle(p, 4.5, Color(0.22, 0.22, 0.25))
		draw_circle(p, 2.4, Color(1.0, 0.92, 0.7) if Ajustes.noche else Color(0.75, 0.75, 0.72))

	# Charcos con reflejo cuando llueve
	for c in _charcos:
		var pts := PackedVector2Array()
		for k in range(20):
			var a := TAU * k / 20.0
			pts.append(c[0] + Vector2(cos(a) * c[1], sin(a) * c[2]))
		draw_colored_polygon(pts, Color(0.09, 0.11, 0.16, 0.65))
		var brillo := pts.duplicate()
		brillo.append(pts[0])
		draw_polyline(brillo, Color(0.55, 0.65, 0.85, 0.28), 1.5, true)


func _dibujar_losetas(q: Rect2) -> void:
	# Juntas de la vereda, sólo en la franja cercana a la calle (lo que se ve)
	var color := Color(0, 0, 0, 0.07)
	var paso := 38.0
	var x := q.position.x
	while x < q.end.x:
		draw_line(Vector2(x, q.position.y), Vector2(x, q.end.y), color, 1.0)
		x += paso
	var y := q.position.y
	while y < q.end.y:
		draw_line(Vector2(q.position.x, y), Vector2(q.end.x, y), color, 1.0)
		y += paso


func _dibujar_marcas(m: float, d: float, n: int, cx: float, cy: float) -> void:
	# Sendas peatonales (4 brazos)
	for nombre in ["O", "E"]:
		var r := Entorno.rect_cruce(nombre)
		var y := cy - m + 10.0
		while y < cy + m - 10.0:
			draw_rect(Rect2(r.position.x, y, r.size.x, 10.0), C_LINEA)
			y += 20.0
	for nombre in ["N", "S"]:
		var r2 := Entorno.rect_cruce(nombre)
		var x := cx - m + 10.0
		while x < cx + m - 10.0:
			draw_rect(Rect2(x, r2.position.y, 10.0, r2.size.y), C_LINEA)
			x += 20.0

	# Líneas de parada (una por sentido, sólo sobre los carriles de ese sentido)
	draw_rect(Rect2(cx - d, cy, 8.0, m), C_LINEA)               # derecha
	draw_rect(Rect2(cx + d - 8.0, cy - m, 8.0, m), C_LINEA)     # izquierda
	draw_rect(Rect2(cx - m, cy - d, m, 8.0), C_LINEA)           # abajo
	draw_rect(Rect2(cx, cy + d - 8.0, m, 8.0), C_LINEA)         # arriba

	# Línea divisoria central (doble amarilla), sin cruzar la intersección
	for dy in [-3.0, 1.0]:
		draw_rect(Rect2(EXT.position.x, cy + dy, (cx - m) - EXT.position.x, 2.0), C_AMARILLA)
		draw_rect(Rect2(cx + m, cy + dy, EXT.end.x - (cx + m), 2.0), C_AMARILLA)
	for dx in [-3.0, 1.0]:
		draw_rect(Rect2(cx + dx, EXT.position.y, 2.0, (cy - m) - EXT.position.y), C_AMARILLA)
		draw_rect(Rect2(cx + dx, cy + m, 2.0, EXT.end.y - (cy + m)), C_AMARILLA)

	# Divisiones de carril: discontinuas lejos del cruce y continuas cerca
	for k in range(1, n):
		var off := Entorno.ANCHO_CARRIL * k
		var x := EXT.position.x
		while x < EXT.end.x:
			if x + 20.0 <= cx - d - 200.0 or x >= cx + d + 200.0:
				draw_rect(Rect2(x, cy + off - 2.0, 20.0, 4.0), C_LINEA)
				draw_rect(Rect2(x, cy - off - 2.0, 20.0, 4.0), C_LINEA)
			x += 50.0
		var y := EXT.position.y
		while y < EXT.end.y:
			if y + 20.0 <= cy - d - 200.0 or y >= cy + d + 200.0:
				draw_rect(Rect2(cx + off - 2.0, y, 4.0, 20.0), C_LINEA)
				draw_rect(Rect2(cx - off - 2.0, y, 4.0, 20.0), C_LINEA)
			y += 50.0
		draw_rect(Rect2(cx - d - 200.0, cy + off - 2.0, 200.0, 4.0), C_LINEA)
		draw_rect(Rect2(cx + d, cy - off - 2.0, 200.0, 4.0), C_LINEA)
		draw_rect(Rect2(cx - off - 2.0, cy - d - 200.0, 4.0, 200.0), C_LINEA)
		draw_rect(Rect2(cx + off - 2.0, cy + d, 4.0, 200.0), C_LINEA)

	# Flechas de giro en los carriles de giro, antes de la línea de parada
	_flecha(Vector2(cx - d - 55.0, Entorno.centro_carril(Entorno.DERECHA, n - 1)), 0.0, false)
	_flecha(Vector2(cx - d - 55.0, Entorno.centro_carril(Entorno.DERECHA, 0)), 0.0, true)
	_flecha(Vector2(cx + d + 55.0, Entorno.centro_carril(Entorno.IZQUIERDA, n - 1)), PI, false)
	_flecha(Vector2(cx + d + 55.0, Entorno.centro_carril(Entorno.IZQUIERDA, 0)), PI, true)
	_flecha(Vector2(Entorno.centro_carril(Entorno.ABAJO, n - 1), cy - d - 55.0), PI / 2.0, false)
	_flecha(Vector2(Entorno.centro_carril(Entorno.ABAJO, 0), cy - d - 55.0), PI / 2.0, true)
	_flecha(Vector2(Entorno.centro_carril(Entorno.ARRIBA, n - 1), cy + d + 55.0), -PI / 2.0, false)
	_flecha(Vector2(Entorno.centro_carril(Entorno.ARRIBA, 0), cy + d + 55.0), -PI / 2.0, true)


func _flecha(pos: Vector2, rot: float, izquierda: bool) -> void:
	## Flecha pintada en el asfalto: recto + giro (a la derecha en el carril del cordón, a la izquierda
	## en el carril de la línea central). El eje +x apunta en el sentido de la marcha.
	var color := Color(0.93, 0.93, 0.91, 0.55)
	var lado := -1.0 if izquierda else 1.0          # -y es la izquierda del conductor
	var t := Transform2D(rot, pos)
	# vástago y punta recta
	_poligono_local(t, [Vector2(-16, -1.6), Vector2(6, -1.6), Vector2(6, -6), Vector2(17, 0), Vector2(6, 6), Vector2(6, 1.6), Vector2(-16, 1.6)], color)
	# ramal curvo que sale del vástago hacia el costado, con su punta
	_poligono_local(t, [Vector2(-5, 0), Vector2(0, lado * 5), Vector2(0, lado * 12), Vector2(-3, lado * 12), Vector2(-3, lado * 6)], color)
	_poligono_local(t, [Vector2(-6.5, lado * 12), Vector2(1.5, lado * 12), Vector2(-2.5, lado * 19)], color)


func _poligono_local(t: Transform2D, puntos: Array, color: Color) -> void:
	var tr := PackedVector2Array()
	for p in puntos:
		tr.append(t * p)
	draw_colored_polygon(tr, color)


func _dibujar_edificio(b: Dictionary) -> void:
	var r: Rect2 = b["rect"]
	var h: float = b["alt"]
	var techo_color: Color = b["techo"]
	var pared: Color = b["pared"]
	var desp := Vector2(-h * 0.45, -h)
	var techo := Rect2(r.position + desp, r.size)
	# sombra proyectada sobre el suelo (cae hacia abajo-derecha)
	var s := Vector2(h * 1.2, h * 1.7)
	draw_colored_polygon(PackedVector2Array([
		r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.position.y) + s,
		r.end + s, Vector2(r.position.x, r.end.y) + s, Vector2(r.position.x, r.end.y)]), Color(0, 0, 0, 0.30))
	# paredes visibles (derecha e inferior)
	draw_colored_polygon(PackedVector2Array([
		Vector2(techo.end.x, techo.position.y), techo.end, r.end, Vector2(r.end.x, r.position.y)]), pared)
	draw_colored_polygon(PackedVector2Array([
		Vector2(techo.position.x, techo.end.y), techo.end, r.end, Vector2(r.position.x, r.end.y)]), pared.darkened(0.18))
	# ventanas en la pared inferior
	var vx := techo.position.x + 10.0
	while vx < techo.end.x - 12.0:
		var f0 := Vector2(vx, techo.end.y)
		draw_rect(Rect2(f0.x + (-h * -0.0), f0.y + h * 0.28, 8.0, h * 0.42), Color(0.55, 0.72, 0.85, 0.55))
		vx += 18.0
	# azotea
	draw_rect(techo, techo_color)
	draw_rect(techo, techo_color.darkened(0.35), false, 2.0)
	draw_rect(techo.grow(-7.0), techo_color.lightened(0.07))
	for dr in b["detalles"]:
		var q := Rect2(dr.position + desp, dr.size)
		draw_rect(Rect2(q.position + Vector2(2.5, 3.0), q.size), Color(0, 0, 0, 0.25))
		draw_rect(q, Color(0.78, 0.79, 0.80))
		draw_rect(q, Color(0.40, 0.42, 0.45), false, 1.2)
		draw_circle(q.get_center(), minf(q.size.x, q.size.y) * 0.28, Color(0.35, 0.37, 0.40))
	if b["cisterna"]:
		var c := techo.end - Vector2(24, 24)
		draw_circle(c + Vector2(3, 4), 11.0, Color(0, 0, 0, 0.25))
		draw_circle(c, 11.0, Color(0.55, 0.60, 0.66))
		draw_circle(c, 7.0, Color(0.70, 0.75, 0.80))


func _dibujar_parque(lote: Rect2) -> void:
	# senderos en cruz y estanque central
	var c := lote.get_center()
	var sendero := Color(0.76, 0.70, 0.55)
	draw_rect(Rect2(lote.position.x, c.y - 9.0, lote.size.x, 18.0), sendero)
	draw_rect(Rect2(c.x - 9.0, lote.position.y, 18.0, lote.size.y), sendero)
	var pts := PackedVector2Array()
	for k in range(36):
		var a := TAU * k / 36.0
		pts.append(c + Vector2(cos(a) * 62.0, sin(a) * 46.0))
	draw_colored_polygon(pts, Color(0.62, 0.55, 0.40))
	var agua := PackedVector2Array()
	for k in range(36):
		var a2 := TAU * k / 36.0
		agua.append(c + Vector2(cos(a2) * 54.0, sin(a2) * 38.0))
	draw_colored_polygon(agua, Color(0.28, 0.52, 0.72))
	draw_colored_polygon(_desplazar_poly(agua, Vector2(-4, -4), 0.62), Color(0.45, 0.70, 0.88, 0.55))


static func _desplazar_poly(pts: PackedVector2Array, d: Vector2, escala: float) -> PackedVector2Array:
	var c := Vector2.ZERO
	for p in pts:
		c += p
	c /= pts.size()
	var out := PackedVector2Array()
	for p in pts:
		out.append(c + (p - c) * escala + d)
	return out


func _dibujar_arbol(p: Vector2, radio: float) -> void:
	draw_circle(p + Vector2(9, 11), radio, Color(0, 0, 0, 0.28))
	draw_circle(p, 4.0, Color(0.38, 0.24, 0.10))
	draw_circle(p, radio, Color(0.12, 0.42, 0.14))
	draw_circle(p + Vector2(-2, -2), radio * 0.82, Color(0.18, 0.55, 0.19))
	draw_circle(p + Vector2(-4, -5), radio * 0.55, Color(0.26, 0.68, 0.26))
	draw_circle(p + Vector2(-6, -7), radio * 0.25, Color(0.40, 0.80, 0.36))
