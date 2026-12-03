class_name Mundo
extends Node3D
## Escenario 3D estático: calles con marcas viales, veredas, cuadras con edificios, un parque,
## farolas y charcos. Todo (salvo las luces) sale como UNA sola malla con pocas superficies.
## Se reconstruye cuando cambia la avenida y se ajusta (material mojado, luces, ventanas) cuando
## cambia el clima o el modo noche.
##
## Unidades: metros (ver Vista3D). El plano de la calle está en Y = 0.

## El mundo se arma más grande que lo que enfoca la cámara normal, para poder orbitar y alejarse.
const EXT := Rect2(-34.0, -28.0, 162.0, 110.0)
const ALTO_VEREDA := 0.15

const C_ASFALTO := Color(0.22, 0.23, 0.25)
const C_VEREDA := Color(0.58, 0.57, 0.54)
const C_CORDON := Color(0.47, 0.46, 0.44)
const C_LINEA := Color(0.93, 0.93, 0.90)
const C_AMARILLA := Color(0.93, 0.72, 0.12)
const PALETA_TECHOS: Array[Color] = [
	Color(0.62, 0.50, 0.43), Color(0.44, 0.50, 0.58), Color(0.70, 0.64, 0.55), Color(0.48, 0.58, 0.52),
	Color(0.58, 0.45, 0.50), Color(0.72, 0.70, 0.66), Color(0.40, 0.44, 0.50),
]
const PALETA_PAREDES: Array[Color] = [
	Color(0.80, 0.74, 0.66), Color(0.70, 0.74, 0.80), Color(0.84, 0.80, 0.74), Color(0.66, 0.72, 0.68),
	Color(0.78, 0.68, 0.66), Color(0.82, 0.82, 0.80), Color(0.62, 0.66, 0.72),
]

var _rng := RandomNumberGenerator.new()
var _malla: MeshInstance3D = null
var _charcos: MeshInstance3D = null
var _luces_farolas: Array[OmniLight3D] = []
var _farolas: Array[Vector3] = []
var _edificios: Array = []
var _arboles: Array = []

static var _mat: Dictionary = {}
static var _tex_asfalto: Texture2D = null
static var _tex_ventana: Texture2D = null
static var _tex_ventana_luz: Texture2D = null


func _ready() -> void:
	_preparar_materiales()
	reconstruir()


# --------------------------------------------------
# Materiales
# --------------------------------------------------
static func _crear_texturas() -> void:
	if _tex_asfalto != null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var n := 128
	var img := Image.create(n, n, true, Image.FORMAT_RGBA8)
	for y in range(n):
		for x in range(n):
			var v := rng.randf()
			var g := 0.90 + rng.randf_range(-0.05, 0.05)
			if v < 0.07:
				g = rng.randf_range(1.0, 1.25)       # granos claros
			elif v > 0.93:
				g = rng.randf_range(0.55, 0.75)      # granos oscuros
			g = clampf(g, 0.0, 1.0)
			img.set_pixel(x, y, Color(g, g, g, 1.0))
	img.generate_mipmaps()
	_tex_asfalto = ImageTexture.create_from_image(img)

	# Ventana de una baldosa de 4 x 3,2 m: pared clara con un vidrio oscuro; la otra textura sólo
	# tiene el vidrio, para que se ilumine de noche.
	var w := 128
	var h := 128
	var base := Image.create(w, h, true, Image.FORMAT_RGBA8)
	var luz := Image.create(w, h, true, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var u := float(x) / w
			var v2 := float(y) / h
			var en_vidrio := u > 0.22 and u < 0.78 and v2 > 0.24 and v2 < 0.74
			var en_marco := u > 0.18 and u < 0.82 and v2 > 0.20 and v2 < 0.78
			var c := Color(1, 1, 1, 1)
			var e := Color(0, 0, 0, 1)
			if en_vidrio:
				c = Color(0.30, 0.38, 0.48)
				e = Color(1.0, 0.82, 0.50)
			elif en_marco:
				c = Color(0.55, 0.55, 0.55)
			base.set_pixel(x, y, c)
			luz.set_pixel(x, y, e)
	base.generate_mipmaps()
	luz.generate_mipmaps()
	_tex_ventana = ImageTexture.create_from_image(base)
	_tex_ventana_luz = ImageTexture.create_from_image(luz)


static func _standard(rugosidad: float, metalico: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rugosidad
	m.metallic = metalico
	return m


static func _preparar_materiales() -> void:
	if not _mat.is_empty():
		return
	_crear_texturas()
	var asf := _standard(0.93)
	asf.albedo_texture = _tex_asfalto
	asf.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat["asfalto"] = asf
	_mat["marcas"] = _standard(0.75)
	_mat["vereda"] = _standard(0.92)
	_mat["lote"] = _standard(0.95)
	_mat["techo"] = _standard(0.85)
	_mat["color"] = _standard(0.8)
	_mat["hoja"] = _standard(0.9)
	var agua := _standard(0.05)
	agua.metallic_specular = 0.9
	_mat["agua"] = agua
	var lampara := _standard(0.4)
	lampara.emission_enabled = true
	lampara.emission = Color(1.0, 0.85, 0.55)
	lampara.emission_energy_multiplier = 0.0
	_mat["lampara"] = lampara
	var charco := _standard(0.03)
	charco.metallic_specular = 1.0
	charco.metallic = 0.4
	_mat["charco"] = charco
	for i in range(3):
		var p := _standard(0.55)
		p.albedo_texture = _tex_ventana
		p.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		p.emission_enabled = true
		p.emission_texture = _tex_ventana_luz
		p.emission = Color.WHITE
		p.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY   # ADD suma el color a la textura y lo pinta todo de blanco
		p.emission_energy_multiplier = 0.0
		_mat["pared%d" % i] = p


func _constructor() -> Constructor3D:
	var c := Constructor3D.new()
	for nombre in _mat:
		c.registrar(nombre, _mat[nombre])
	return c


# --------------------------------------------------
# Geometría auxiliar
# --------------------------------------------------
func _centro() -> Vector2:
	return Vector2(Vista3D.m(Entorno.centro_x()), Vista3D.m(Entorno.centro_y()))


func _mitad() -> float:
	return Vista3D.m(Entorno.mitad_calle())


func _cuadrantes() -> Array[Rect2]:
	var c := _centro()
	var m := _mitad()
	return [
		Rect2(EXT.position.x, EXT.position.y, c.x - m - EXT.position.x, c.y - m - EXT.position.y),           # NO
		Rect2(c.x + m, EXT.position.y, EXT.end.x - (c.x + m), c.y - m - EXT.position.y),                      # NE
		Rect2(EXT.position.x, c.y + m, c.x - m - EXT.position.x, EXT.end.y - (c.y + m)),                      # SO
		Rect2(c.x + m, c.y + m, EXT.end.x - (c.x + m), EXT.end.y - (c.y + m)),                                # SE
	]


func _poligono_cuadrante(q: Rect2, esquina: int, radio: float = 2.2, seg: int = 6) -> Array:
	## Polígono de la vereda de un cuadrante con la esquina que da a la intersección redondeada.
	## Esquinas en sentido horario: 0 arriba-izq, 1 arriba-der, 2 abajo-der, 3 abajo-izq.
	var esq := [q.position, Vector2(q.end.x, q.position.y), q.end, Vector2(q.position.x, q.end.y)]
	var centros := [Vector2(radio, radio), Vector2(-radio, radio), Vector2(-radio, -radio), Vector2(radio, -radio)]
	var angulos := [PI, -PI / 2.0, 0.0, PI / 2.0]
	var pts: Array = []
	for i in range(4):
		if i == esquina:
			var cen: Vector2 = esq[i] + centros[i]
			for k in range(seg + 1):
				var a: float = angulos[i] + (PI / 2.0) * float(k) / seg
				pts.append(cen + Vector2(cos(a), sin(a)) * radio)
		else:
			pts.append(esq[i])
	return pts


# --------------------------------------------------
# Construcción
# --------------------------------------------------
func reconstruir(semilla: int = 20260) -> void:
	_rng.seed = semilla
	_edificios.clear()
	_arboles.clear()
	for l in _luces_farolas:
		l.queue_free()
	_luces_farolas.clear()
	_farolas.clear()

	var c := _constructor()
	_construir_calles(c)
	_construir_cuadras(c)
	_construir_marcas(c)
	_construir_farolas(c)

	if _malla == null:
		_malla = MeshInstance3D.new()
		add_child(_malla)
	_malla.mesh = c.malla()

	_construir_charcos()
	aplicar_ambiente()


func _construir_calles(c: Constructor3D) -> void:
	var ct := _centro()
	var m := _mitad()
	var color := C_ASFALTO
	# Un suelo enorme debajo de todo para que no se vea vacío al alejar la cámara
	c.suelo("lote", Rect2(-400.0, -400.0, 1000.0, 900.0), -0.06, Color(0.36, 0.38, 0.35))
	# Asfalto en cinco piezas que no se solapan (centro y cuatro brazos)
	c.suelo("asfalto", Rect2(ct.x - m, ct.y - m, 2 * m, 2 * m), 0.0, color, 6.0)
	c.suelo("asfalto", Rect2(EXT.position.x, ct.y - m, ct.x - m - EXT.position.x, 2 * m), 0.0, color, 6.0)
	c.suelo("asfalto", Rect2(ct.x + m, ct.y - m, EXT.end.x - (ct.x + m), 2 * m), 0.0, color, 6.0)
	c.suelo("asfalto", Rect2(ct.x - m, EXT.position.y, 2 * m, ct.y - m - EXT.position.y), 0.0, color, 6.0)
	c.suelo("asfalto", Rect2(ct.x - m, ct.y + m, 2 * m, EXT.end.y - (ct.y + m)), 0.0, color, 6.0)


func _construir_cuadras(c: Constructor3D) -> void:
	var cuadrantes := _cuadrantes()
	var esquinas := [2, 3, 1, 0]       # NO, NE, SO, SE: la esquina que da a la intersección
	for i in range(4):
		var q := cuadrantes[i]
		# vereda con cordón (el lateral queda más oscuro que la superficie)
		c.prisma("vereda", _poligono_cuadrante(q, esquinas[i]), 0.0, ALTO_VEREDA, C_CORDON, C_VEREDA)
		var lote := q.grow(-3.2)
		if i == 1:
			c.suelo("lote", lote, ALTO_VEREDA + 0.01, Color(0.30, 0.52, 0.28))
			_construir_parque(c, lote)
		else:
			c.suelo("lote", lote, ALTO_VEREDA + 0.01, Color(0.46, 0.45, 0.43))
			var desde_x := lote.end.x if (i == 0 or i == 2) else lote.position.x
			var dir_x := -1.0 if (i == 0 or i == 2) else 1.0
			var desde_z := lote.end.y if (i == 0 or i == 1) else lote.position.y
			var dir_z := -1.0 if (i == 0 or i == 1) else 1.0
			_construir_edificios(c, lote, desde_x, dir_x, desde_z, dir_z)


func _construir_edificios(c: Constructor3D, lote: Rect2, desde_x: float, dir_x: float, desde_z: float, dir_z: float) -> void:
	# Filas de edificios pegadas a las calles (empezando por la esquina de la intersección)
	var v := 0.0
	while v < lote.size.y - 6.0:
		var prof := _rng.randf_range(6.5, 10.5)
		if v + prof > lote.size.y:
			prof = lote.size.y - v
		var u := 0.0
		while u < lote.size.x - 5.0:
			var ancho := _rng.randf_range(6.0, 12.0)
			if u + ancho > lote.size.x:
				ancho = lote.size.x - u
			if ancho < 4.5:
				break
			var x0 := desde_x + u * dir_x if dir_x > 0 else desde_x - u - ancho
			var z0 := desde_z + v * dir_z if dir_z > 0 else desde_z - v - prof
			var r := Rect2(x0, z0, ancho, prof)
			var lejos := maxf(u, v)
			var alt := _rng.randf_range(6.0, 10.5) + clampf((lejos - 22.0) / 55.0, 0.0, 1.0) * _rng.randf_range(4.0, 24.0)
			_agregar_edificio(c, r, alt)
			u += ancho + _rng.randf_range(0.8, 1.8)
		v += prof + _rng.randf_range(1.2, 2.2)


func _agregar_edificio(c: Constructor3D, r: Rect2, alt: float) -> void:
	var y0 := ALTO_VEREDA + 0.01
	var pared: Color = PALETA_PAREDES[_rng.randi() % PALETA_PAREDES.size()]
	var techo: Color = PALETA_TECHOS[_rng.randi() % PALETA_TECHOS.size()]
	var sorteo := _rng.randf()
	var mat := "pared0" if sorteo < 0.40 else ("pared1" if sorteo < 0.75 else "pared2")
	var centro := Vector3(r.get_center().x, y0 + alt / 2.0, r.get_center().y)
	c.caja(mat, centro, Vector3(r.size.x, alt, r.size.y), pared, 0.0, Vector2(4.0, 3.2))
	var yt := y0 + alt + 0.02
	c.suelo("techo", r, yt, techo)
	if r.get_center().distance_to(_centro()) > 52.0:
		_edificios.append(r)      # lejos de la intersección no se modelan parapetos ni equipos
		return
	# parapeto
	var pc := techo.darkened(0.25)
	c.caja("techo", Vector3(r.get_center().x, yt + 0.2, r.position.y + 0.15), Vector3(r.size.x, 0.4, 0.3), pc)
	c.caja("techo", Vector3(r.get_center().x, yt + 0.2, r.end.y - 0.15), Vector3(r.size.x, 0.4, 0.3), pc)
	c.caja("techo", Vector3(r.position.x + 0.15, yt + 0.2, r.get_center().y), Vector3(0.3, 0.4, r.size.y), pc)
	c.caja("techo", Vector3(r.end.x - 0.15, yt + 0.2, r.get_center().y), Vector3(0.3, 0.4, r.size.y), pc)
	# equipos en la azotea
	for k in range(_rng.randi_range(1, 3)):
		var tam := _rng.randf_range(0.9, 1.7)
		var px := _rng.randf_range(r.position.x + 1.2, maxf(r.position.x + 1.3, r.end.x - 2.0))
		var pz := _rng.randf_range(r.position.y + 1.2, maxf(r.position.y + 1.3, r.end.y - 2.0))
		c.caja("techo", Vector3(px, yt + tam * 0.4, pz), Vector3(tam, tam * 0.8, tam * 0.8), Color(0.78, 0.79, 0.80))
		c.cilindro("techo", Vector3(px, yt + tam * 0.8, pz), tam * 0.28, 0.1, Color(0.35, 0.37, 0.40), 8)
	if _rng.randf() < 0.3:
		var cx := r.end.x - 2.0
		var cz := r.end.y - 2.0
		c.cilindro("techo", Vector3(cx, yt, cz), 0.8, 1.6, Color(0.55, 0.60, 0.66), 10)
	_edificios.append(r)


func _construir_parque(c: Constructor3D, lote: Rect2) -> void:
	var cen := lote.get_center()
	var y := ALTO_VEREDA + 0.02
	var sendero := Color(0.76, 0.70, 0.55)
	c.suelo("lote", Rect2(lote.position.x, cen.y - 0.8, lote.size.x, 1.6), y, sendero)
	c.suelo("lote", Rect2(cen.x - 0.8, lote.position.y, 1.6, lote.size.y), y, sendero)
	# estanque con borde
	var borde: Array = []
	var agua: Array = []
	for k in range(28):
		var a := TAU * k / 28.0
		borde.append(cen + Vector2(cos(a) * 5.2, sin(a) * 4.0))
		agua.append(cen + Vector2(cos(a) * 4.5, sin(a) * 3.4))
	c.prisma("lote", borde, ALTO_VEREDA, ALTO_VEREDA + 0.12, Color(0.62, 0.55, 0.40))
	c.prisma("agua", agua, ALTO_VEREDA, ALTO_VEREDA + 0.10, Color(0.20, 0.42, 0.62))
	# árboles
	var intentos := 0
	var puestos: Array = []
	while puestos.size() < 30 and intentos < 500:
		var p := Vector2(_rng.randf_range(lote.position.x + 2.0, lote.end.x - 2.0), _rng.randf_range(lote.position.y + 2.0, lote.end.y - 2.0))
		var radio := _rng.randf_range(1.6, 2.5)
		var ok := true
		for a in puestos:
			if p.distance_to(a[0]) < (radio + float(a[1])) * 0.9:
				ok = false
				break
		if ok and (p.distance_to(cen) < 7.5 or absf(p.x - cen.x) < 1.6 or absf(p.y - cen.y) < 1.6):
			ok = false
		if ok:
			puestos.append([p, radio])
		intentos += 1
	for a in puestos:
		_agregar_arbol(c, a[0], a[1])


func _agregar_arbol(c: Constructor3D, p: Vector2, radio: float) -> void:
	var y := ALTO_VEREDA + 0.02
	var alto := radio * 1.5
	c.cilindro("color", Vector3(p.x, y, p.y), 0.22, alto, Color(0.38, 0.25, 0.12), 6)
	var tono := _rng.randf_range(-0.05, 0.05)
	c.esfera("hoja", Vector3(p.x, y + alto + radio * 0.2, p.y), radio, Color(0.15 + tono, 0.46 + tono, 0.17), 8, 5)
	c.esfera("hoja", Vector3(p.x - radio * 0.3, y + alto + radio * 0.9, p.y + radio * 0.2), radio * 0.7, Color(0.22 + tono, 0.58 + tono, 0.22), 7, 4)
	_arboles.append(p)


func _construir_farolas(c: Constructor3D) -> void:
	var ct := _centro()
	var m := _mitad()
	var pos: Array = []
	for d in [14.0, 38.0, 62.0, 86.0]:
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				pos.append([Vector2(ct.x + sx * (m + d), ct.y + sz * (m + 1.6)), Vector2(0.0, -sz), d < 40.0])   # calle horizontal
				pos.append([Vector2(ct.x + sx * (m + 1.6), ct.y + sz * (m + d)), Vector2(-sx, 0.0), d < 40.0])   # calle vertical
	for f in pos:
		var p: Vector2 = f[0]
		var hacia: Vector2 = f[1]
		var y := ALTO_VEREDA
		c.cilindro("color", Vector3(p.x, y, p.y), 0.09, 6.6, Color(0.22, 0.23, 0.26), 6)
		var cabeza := Vector3(p.x + hacia.x * 1.5, y + 6.65, p.y + hacia.y * 1.5)
		c.caja("color", Vector3(p.x + hacia.x * 0.75, y + 6.6, p.y + hacia.y * 0.75), Vector3(absf(hacia.x) * 1.5 + 0.12, 0.12, absf(hacia.y) * 1.5 + 0.12), Color(0.22, 0.23, 0.26))
		c.caja("lampara", cabeza, Vector3(0.7, 0.14, 0.7), Color(1.0, 0.95, 0.8))
		_farolas.append(cabeza)
		if f[2]:
			var luz := OmniLight3D.new()
			luz.position = cabeza - Vector3(0, 0.3, 0)
			luz.omni_range = 17.0
			luz.light_energy = 2.4
			luz.light_color = Color(1.0, 0.82, 0.52)
			luz.omni_attenuation = 1.3
			luz.shadow_enabled = false
			luz.visible = false
			add_child(luz)
			_luces_farolas.append(luz)


func _construir_marcas(c: Constructor3D) -> void:
	var ct := _centro()
	var m := _mitad()
	var d := Vista3D.m(Entorno.dist_parada())
	var n := Entorno.num_carriles()
	var y := 0.012
	var ancho_l := Vista3D.m(Entorno.ANCHO_CARRIL)

	# Sendas peatonales
	for nombre in ["O", "E"]:
		var r := _rect_m(Entorno.rect_cruce(nombre))
		var z := ct.y - m + 0.7
		while z < ct.y + m - 0.7:
			c.suelo("marcas", Rect2(r.position.x, z, r.size.x, 0.67), y, C_LINEA)
			z += 1.33
	for nombre in ["N", "S"]:
		var r2 := _rect_m(Entorno.rect_cruce(nombre))
		var x := ct.x - m + 0.7
		while x < ct.x + m - 0.7:
			c.suelo("marcas", Rect2(x, r2.position.y, 0.67, r2.size.y), y, C_LINEA)
			x += 1.33

	# Líneas de parada (una por sentido, sólo sobre los carriles de ese sentido)
	var lp := 0.55
	c.suelo("marcas", Rect2(ct.x - d, ct.y, lp, m), y, C_LINEA)                 # derecha (este)
	c.suelo("marcas", Rect2(ct.x + d - lp, ct.y - m, lp, m), y, C_LINEA)        # izquierda (oeste)
	c.suelo("marcas", Rect2(ct.x - m, ct.y - d, m, lp), y, C_LINEA)             # abajo (sur)
	c.suelo("marcas", Rect2(ct.x, ct.y + d - lp, m, lp), y, C_LINEA)            # arriba (norte)

	# Línea central doble amarilla, sin cruzar la intersección
	for dz in [-0.22, 0.09]:
		c.suelo("marcas", Rect2(EXT.position.x, ct.y + dz, ct.x - m - EXT.position.x, 0.13), y, C_AMARILLA)
		c.suelo("marcas", Rect2(ct.x + m, ct.y + dz, EXT.end.x - (ct.x + m), 0.13), y, C_AMARILLA)
	for dx in [-0.22, 0.09]:
		c.suelo("marcas", Rect2(ct.x + dx, EXT.position.y, 0.13, ct.y - m - EXT.position.y), y, C_AMARILLA)
		c.suelo("marcas", Rect2(ct.x + dx, ct.y + m, 0.13, EXT.end.y - (ct.y + m)), y, C_AMARILLA)

	# Bordes de calzada (línea blanca fina junto al cordón, fuera de la intersección)
	for lado in [-1.0, 1.0]:
		var zb: float = ct.y + lado * (m - 0.35)
		c.suelo("marcas", Rect2(EXT.position.x, zb - 0.07, ct.x - m - EXT.position.x, 0.14), y, C_LINEA)
		c.suelo("marcas", Rect2(ct.x + m, zb - 0.07, EXT.end.x - (ct.x + m), 0.14), y, C_LINEA)
		var xb: float = ct.x + lado * (m - 0.35)
		c.suelo("marcas", Rect2(xb - 0.07, EXT.position.y, 0.14, ct.y - m - EXT.position.y), y, C_LINEA)
		c.suelo("marcas", Rect2(xb - 0.07, ct.y + m, 0.14, EXT.end.y - (ct.y + m)), y, C_LINEA)

	# Divisiones de carril: discontinuas lejos del cruce y continuas cerca
	for k in range(1, n):
		var off := ancho_l * k
		var x2 := EXT.position.x
		while x2 < EXT.end.x:
			if x2 + 1.33 <= ct.x - d - 13.3 or x2 >= ct.x + d + 13.3:
				c.suelo("marcas", Rect2(x2, ct.y + off - 0.135, 1.33, 0.27), y, C_LINEA)
				c.suelo("marcas", Rect2(x2, ct.y - off - 0.135, 1.33, 0.27), y, C_LINEA)
			x2 += 3.33
		var z2 := EXT.position.y
		while z2 < EXT.end.y:
			if z2 + 1.33 <= ct.y - d - 13.3 or z2 >= ct.y + d + 13.3:
				c.suelo("marcas", Rect2(ct.x + off - 0.135, z2, 0.27, 1.33), y, C_LINEA)
				c.suelo("marcas", Rect2(ct.x - off - 0.135, z2, 0.27, 1.33), y, C_LINEA)
			z2 += 3.33
		c.suelo("marcas", Rect2(ct.x - d - 13.3, ct.y + off - 0.135, 13.3, 0.27), y, C_LINEA)
		c.suelo("marcas", Rect2(ct.x + d, ct.y - off - 0.135, 13.3, 0.27), y, C_LINEA)
		c.suelo("marcas", Rect2(ct.x - off - 0.135, ct.y - d - 13.3, 0.27, 13.3), y, C_LINEA)
		c.suelo("marcas", Rect2(ct.x + off - 0.135, ct.y + d, 0.27, 13.3), y, C_LINEA)

	# Flechas en los carriles de giro (antes de la línea de parada)
	var dd := d + 3.7
	_flecha(c, Vector2(ct.x - dd, Vista3D.m(Entorno.centro_carril(Entorno.DERECHA, n - 1))), 0.0, false)
	_flecha(c, Vector2(ct.x - dd, Vista3D.m(Entorno.centro_carril(Entorno.DERECHA, 0))), 0.0, true)
	_flecha(c, Vector2(ct.x + dd, Vista3D.m(Entorno.centro_carril(Entorno.IZQUIERDA, n - 1))), PI, false)
	_flecha(c, Vector2(ct.x + dd, Vista3D.m(Entorno.centro_carril(Entorno.IZQUIERDA, 0))), PI, true)
	_flecha(c, Vector2(Vista3D.m(Entorno.centro_carril(Entorno.ABAJO, n - 1)), ct.y - dd), PI / 2.0, false)
	_flecha(c, Vector2(Vista3D.m(Entorno.centro_carril(Entorno.ABAJO, 0)), ct.y - dd), PI / 2.0, true)
	_flecha(c, Vector2(Vista3D.m(Entorno.centro_carril(Entorno.ARRIBA, n - 1)), ct.y + dd), -PI / 2.0, false)
	_flecha(c, Vector2(Vista3D.m(Entorno.centro_carril(Entorno.ARRIBA, 0)), ct.y + dd), -PI / 2.0, true)


func _rect_m(r: Rect2) -> Rect2:
	return Rect2(Vista3D.m(r.position.x), Vista3D.m(r.position.y), Vista3D.m(r.size.x), Vista3D.m(r.size.y))


func _flecha(c: Constructor3D, pos: Vector2, rumbo: float, izquierda: bool) -> void:
	## Flecha pintada: recto + giro a la derecha (carril del cordón) o a la izquierda (carril central).
	## `rumbo` es el ángulo del sentido de marcha en el plano (+x = 0).
	var lado := -1.0 if izquierda else 1.0
	var col := Color(0.93, 0.93, 0.90)
	var y := 0.013
	var rot := Basis(Vector3.UP, -rumbo)
	var p := func(x: float, z: float) -> Vector3:
		return Vector3(pos.x, y, pos.y) + rot * Vector3(x, 0.0, z)
	c.cara("marcas", p.call(-1.1, -0.11), p.call(0.4, -0.11), p.call(0.4, 0.11), p.call(-1.1, 0.11), col, Vector3.UP)
	c.triangulo("marcas", p.call(0.4, -0.40), p.call(1.15, 0.0), p.call(0.4, 0.40), col, Vector3.UP)
	c.cara("marcas", p.call(-0.35, 0.0), p.call(-0.05, lado * 0.0), p.call(-0.05, lado * 0.9), p.call(-0.35, lado * 0.9), col, Vector3.UP)
	c.triangulo("marcas", p.call(-0.5, lado * 0.9), p.call(0.1, lado * 0.9), p.call(-0.2, lado * 1.4), col, Vector3.UP)


func _construir_charcos() -> void:
	if _charcos == null:
		_charcos = MeshInstance3D.new()
		add_child(_charcos)
	var c := Constructor3D.new()
	c.registrar("charco", _mat["charco"])
	var ct := _centro()
	var m := _mitad()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in range(34):
		var horizontal := rng.randf() < 0.5
		var p: Vector2
		if horizontal:
			p = Vector2(rng.randf_range(ct.x - 60.0, ct.x + 60.0), ct.y + rng.randf_range(-m + 1.0, m - 1.0))
		else:
			p = Vector2(ct.x + rng.randf_range(-m + 1.0, m - 1.0), rng.randf_range(ct.y - 40.0, ct.y + 40.0))
		var rx := rng.randf_range(0.8, 2.2)
		var rz := rng.randf_range(0.5, 1.2)
		var centro := Vector3(p.x, 0.016, p.y)
		for k in range(14):
			var a0 := TAU * k / 14.0
			var a1 := TAU * (k + 1) / 14.0
			c.triangulo("charco", centro, centro + Vector3(cos(a0) * rx, 0.0, sin(a0) * rz), centro + Vector3(cos(a1) * rx, 0.0, sin(a1) * rz), Color(0.06, 0.07, 0.10), Vector3.UP)
	_charcos.mesh = c.malla()


# --------------------------------------------------
# Ambiente: día / noche / lluvia
# --------------------------------------------------
func aplicar_ambiente() -> void:
	var noche := Ajustes.noche
	var lluvia := Ajustes.clima == "lluvia"
	var asf: StandardMaterial3D = _mat["asfalto"]
	asf.roughness = 0.22 if lluvia else 0.93
	asf.metallic_specular = 0.95 if lluvia else 0.4
	asf.albedo_color = Color(0.55, 0.57, 0.62) if lluvia else Color.WHITE
	var marcas: StandardMaterial3D = _mat["marcas"]
	marcas.roughness = 0.32 if lluvia else 0.75
	var vereda: StandardMaterial3D = _mat["vereda"]
	vereda.roughness = 0.55 if lluvia else 0.92
	(_mat["pared1"] as StandardMaterial3D).emission_energy_multiplier = 2.2 if noche else 0.0
	(_mat["pared2"] as StandardMaterial3D).emission_energy_multiplier = 1.2 if noche else 0.0
	(_mat["lampara"] as StandardMaterial3D).emission_energy_multiplier = 6.0 if noche else 0.0
	for l in _luces_farolas:
		l.visible = noche
	if _charcos != null:
		_charcos.visible = lluvia
