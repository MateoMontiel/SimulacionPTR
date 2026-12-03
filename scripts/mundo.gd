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


func _mh() -> float:
	## Semiancho de la calle horizontal, en metros.
	return Vista3D.m(Entorno.mitad_h())


func _mv() -> float:
	## Semiancho de la calle vertical, en metros.
	return Vista3D.m(Entorno.mitad_v())


func _celdas() -> Array:
	## Bloques de la ciudad: las cuatro esquinas y, donde falta un brazo, la celda de ese brazo (que
	## pasa a ser parte del bloque). Cada celda: {"rect", "esquina" (la que se redondea o -1), "parque"}.
	var c := _centro()
	var mh := _mh()
	var mv := _mv()
	var n := Entorno.existe("N")
	var sur := Entorno.existe("S")
	var o := Entorno.existe("O")
	var e := Entorno.existe("E")
	var celdas: Array = [
		{"rect": Rect2(EXT.position.x, EXT.position.y, c.x - mv - EXT.position.x, c.y - mh - EXT.position.y),
				"esquina": 2 if (n and o) else -1, "parque": false},                                    # noroeste
		{"rect": Rect2(c.x + mv, EXT.position.y, EXT.end.x - (c.x + mv), c.y - mh - EXT.position.y),
				"esquina": 3 if (n and e) else -1, "parque": true},                                     # noreste
		{"rect": Rect2(EXT.position.x, c.y + mh, c.x - mv - EXT.position.x, EXT.end.y - (c.y + mh)),
				"esquina": 1 if (sur and o) else -1, "parque": false},                                  # suroeste
		{"rect": Rect2(c.x + mv, c.y + mh, EXT.end.x - (c.x + mv), EXT.end.y - (c.y + mh)),
				"esquina": 0 if (sur and e) else -1, "parque": false},                                  # sureste
	]
	if not n:
		celdas.append({"rect": Rect2(c.x - mv, EXT.position.y, 2.0 * mv, c.y - mh - EXT.position.y), "esquina": -1, "parque": false})
	if not sur:
		celdas.append({"rect": Rect2(c.x - mv, c.y + mh, 2.0 * mv, EXT.end.y - (c.y + mh)), "esquina": -1, "parque": false})
	if not o:
		celdas.append({"rect": Rect2(EXT.position.x, c.y - mh, c.x - mv - EXT.position.x, 2.0 * mh), "esquina": -1, "parque": false})
	if not e:
		celdas.append({"rect": Rect2(c.x + mv, c.y - mh, EXT.end.x - (c.x + mv), 2.0 * mh), "esquina": -1, "parque": false})
	return celdas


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
	var mh := _mh()
	var mv := _mv()
	var color := C_ASFALTO
	# Un suelo enorme debajo de todo para que no se vea vacío al alejar la cámara
	c.suelo("lote", Rect2(-400.0, -400.0, 1000.0, 900.0), -0.06, Color(0.36, 0.38, 0.35))
	# Asfalto en piezas que no se solapan: el cruce y un brazo por cada brazo que exista
	c.suelo("asfalto", Rect2(ct.x - mv, ct.y - mh, 2 * mv, 2 * mh), 0.0, color, 6.0)
	if Entorno.existe("O"):
		c.suelo("asfalto", Rect2(EXT.position.x, ct.y - mh, ct.x - mv - EXT.position.x, 2 * mh), 0.0, color, 6.0)
	if Entorno.existe("E"):
		c.suelo("asfalto", Rect2(ct.x + mv, ct.y - mh, EXT.end.x - (ct.x + mv), 2 * mh), 0.0, color, 6.0)
	if Entorno.existe("N"):
		c.suelo("asfalto", Rect2(ct.x - mv, EXT.position.y, 2 * mv, ct.y - mh - EXT.position.y), 0.0, color, 6.0)
	if Entorno.existe("S"):
		c.suelo("asfalto", Rect2(ct.x - mv, ct.y + mh, 2 * mv, EXT.end.y - (ct.y + mh)), 0.0, color, 6.0)


func _construir_cuadras(c: Constructor3D) -> void:
	var ct := _centro()
	for celda in _celdas():
		var q: Rect2 = celda["rect"]
		# vereda con cordón (el lateral queda más oscuro que la superficie)
		c.prisma("vereda", _poligono_cuadrante(q, celda["esquina"]), 0.0, ALTO_VEREDA, C_CORDON, C_VEREDA)
		var lote := q.grow(-3.2)
		if celda["parque"]:
			c.suelo("lote", lote, ALTO_VEREDA + 0.01, Color(0.30, 0.52, 0.28))
			_construir_parque(c, lote)
		else:
			c.suelo("lote", lote, ALTO_VEREDA + 0.01, Color(0.46, 0.45, 0.43))
			# los edificios se acomodan a partir del borde más cercano a las calles
			var izq_de_v := q.end.x <= ct.x - _mv() + 0.01
			var arriba_de_h := q.end.y <= ct.y - _mh() + 0.01
			var desde_x := lote.end.x if izq_de_v else lote.position.x
			var dir_x := -1.0 if izq_de_v else 1.0
			var desde_z := lote.end.y if arriba_de_h else lote.position.y
			var dir_z := -1.0 if arriba_de_h else 1.0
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
	var mh := _mh()
	var mv := _mv()
	var pos: Array = []
	for d in [14.0, 38.0, 62.0, 86.0]:
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				if Entorno.existe("O" if sx < 0.0 else "E"):       # a lo largo de la calle horizontal
					pos.append([Vector2(ct.x + sx * (mv + d), ct.y + sz * (mh + 1.6)), Vector2(0.0, -sz), d < 40.0])
				if Entorno.existe("N" if sz < 0.0 else "S"):       # a lo largo de la calle vertical
					pos.append([Vector2(ct.x + sx * (mv + 1.6), ct.y + sz * (mh + d)), Vector2(-sx, 0.0), d < 40.0])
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
	var mh := _mh()
	var mv := _mv()
	var dh := Vista3D.m(Entorno.dist_parada(Entorno.DERECHA))      # distancia a la línea de parada, calle horizontal
	var dv := Vista3D.m(Entorno.dist_parada(Entorno.ABAJO))        # ... calle vertical
	var nh := Entorno.carriles(Entorno.DERECHA)
	var nv := Entorno.carriles(Entorno.ABAJO)
	var ancho_l := Vista3D.m(Entorno.ANCHO_CARRIL)
	var y := 0.012
	var lp := 0.55
	var o := Entorno.existe("O")
	var e := Entorno.existe("E")
	var n := Entorno.existe("N")
	var sur := Entorno.existe("S")

	# Sendas peatonales (sólo en los brazos que existen)
	for nombre in Entorno.BRAZO_ENTRADA:
		if not Entorno.existe(nombre):
			continue
		var r := _rect_m(Entorno.rect_cruce(nombre))
		if nombre == "O" or nombre == "E":
			var z := ct.y - mh + 0.7
			while z < ct.y + mh - 0.7:
				c.suelo("marcas", Rect2(r.position.x, z, r.size.x, 0.67), y, C_LINEA)
				z += 1.33
		else:
			var x := ct.x - mv + 0.7
			while x < ct.x + mv - 0.7:
				c.suelo("marcas", Rect2(x, r.position.y, 0.67, r.size.y), y, C_LINEA)
				x += 1.33

	# Líneas de parada (una por sentido, sólo sobre los carriles de ese sentido)
	if o:
		c.suelo("marcas", Rect2(ct.x - dh, ct.y, lp, mh), y, C_LINEA)                 # derecha (entra por O)
	if e:
		c.suelo("marcas", Rect2(ct.x + dh - lp, ct.y - mh, lp, mh), y, C_LINEA)       # izquierda (entra por E)
	if n:
		c.suelo("marcas", Rect2(ct.x - mv, ct.y - dv, mv, lp), y, C_LINEA)            # abajo (entra por N)
	if sur:
		c.suelo("marcas", Rect2(ct.x, ct.y + dv - lp, mv, lp), y, C_LINEA)            # arriba (entra por S)

	# Línea central doble amarilla y bordes de calzada, brazo por brazo (sin cruzar la intersección)
	for dz in [-0.22, 0.09]:
		if o:
			c.suelo("marcas", Rect2(EXT.position.x, ct.y + dz, ct.x - mv - EXT.position.x, 0.13), y, C_AMARILLA)
		if e:
			c.suelo("marcas", Rect2(ct.x + mv, ct.y + dz, EXT.end.x - (ct.x + mv), 0.13), y, C_AMARILLA)
	for dx in [-0.22, 0.09]:
		if n:
			c.suelo("marcas", Rect2(ct.x + dx, EXT.position.y, 0.13, ct.y - mh - EXT.position.y), y, C_AMARILLA)
		if sur:
			c.suelo("marcas", Rect2(ct.x + dx, ct.y + mh, 0.13, EXT.end.y - (ct.y + mh)), y, C_AMARILLA)
	for lado in [-1.0, 1.0]:
		var zb: float = ct.y + lado * (mh - 0.35)
		var xb: float = ct.x + lado * (mv - 0.35)
		if o:
			c.suelo("marcas", Rect2(EXT.position.x, zb - 0.07, ct.x - mv - EXT.position.x, 0.14), y, C_LINEA)
		if e:
			c.suelo("marcas", Rect2(ct.x + mv, zb - 0.07, EXT.end.x - (ct.x + mv), 0.14), y, C_LINEA)
		if n:
			c.suelo("marcas", Rect2(xb - 0.07, EXT.position.y, 0.14, ct.y - mh - EXT.position.y), y, C_LINEA)
		if sur:
			c.suelo("marcas", Rect2(xb - 0.07, ct.y + mh, 0.14, EXT.end.y - (ct.y + mh)), y, C_LINEA)

	# Divisiones de carril de la calle horizontal: discontinuas lejos del cruce y continuas cerca
	for k in range(1, nh):
		var off := ancho_l * k
		if o:
			var x2 := EXT.position.x
			while x2 + 1.33 <= ct.x - dh - 13.3:
				c.suelo("marcas", Rect2(x2, ct.y + off - 0.135, 1.33, 0.27), y, C_LINEA)
				c.suelo("marcas", Rect2(x2, ct.y - off - 0.135, 1.33, 0.27), y, C_LINEA)
				x2 += 3.33
			c.suelo("marcas", Rect2(ct.x - dh - 13.3, ct.y + off - 0.135, 13.3, 0.27), y, C_LINEA)
		if e:
			var x3 := ct.x + dh + 13.3
			while x3 < EXT.end.x:
				c.suelo("marcas", Rect2(x3, ct.y + off - 0.135, 1.33, 0.27), y, C_LINEA)
				c.suelo("marcas", Rect2(x3, ct.y - off - 0.135, 1.33, 0.27), y, C_LINEA)
				x3 += 3.33
			c.suelo("marcas", Rect2(ct.x + dh, ct.y - off - 0.135, 13.3, 0.27), y, C_LINEA)
	# ... y de la calle vertical
	for k in range(1, nv):
		var off2 := ancho_l * k
		if n:
			var z2 := EXT.position.y
			while z2 + 1.33 <= ct.y - dv - 13.3:
				c.suelo("marcas", Rect2(ct.x + off2 - 0.135, z2, 0.27, 1.33), y, C_LINEA)
				c.suelo("marcas", Rect2(ct.x - off2 - 0.135, z2, 0.27, 1.33), y, C_LINEA)
				z2 += 3.33
			c.suelo("marcas", Rect2(ct.x - off2 - 0.135, ct.y - dv - 13.3, 0.27, 13.3), y, C_LINEA)
		if sur:
			var z3 := ct.y + dv + 13.3
			while z3 < EXT.end.y:
				c.suelo("marcas", Rect2(ct.x + off2 - 0.135, z3, 0.27, 1.33), y, C_LINEA)
				c.suelo("marcas", Rect2(ct.x - off2 - 0.135, z3, 0.27, 1.33), y, C_LINEA)
				z3 += 3.33
			c.suelo("marcas", Rect2(ct.x + off2 - 0.135, ct.y + dv, 0.27, 13.3), y, C_LINEA)

	# Flechas de las maniobras permitidas, antes de la línea de parada de cada entrada
	for d in range(4):
		if not Entorno.entrada_activa(d):
			continue
		for carril in range(Entorno.carriles(d)):
			var opciones := Entorno.maniobras_en_carril(d, carril)
			if opciones.size() == 1 and opciones[0] == "recto":
				continue
			var cc := Vista3D.m(Entorno.centro_carril(d, carril))
			var pos: Vector2
			if d == Entorno.DERECHA:
				pos = Vector2(ct.x - dh - 3.7, cc)
			elif d == Entorno.IZQUIERDA:
				pos = Vector2(ct.x + dh + 3.7, cc)
			elif d == Entorno.ABAJO:
				pos = Vector2(cc, ct.y - dv - 3.7)
			else:
				pos = Vector2(cc, ct.y + dv + 3.7)
			_flecha(c, pos, Entorno.ANGULO_DIR[d], "recto" in opciones, "izquierda" in opciones, "derecha" in opciones)


func _rect_m(r: Rect2) -> Rect2:
	return Rect2(Vista3D.m(r.position.x), Vista3D.m(r.position.y), Vista3D.m(r.size.x), Vista3D.m(r.size.y))


func _flecha(c: Constructor3D, pos: Vector2, rumbo: float, recto: bool, izq: bool, der: bool) -> void:
	## Flecha pintada con las maniobras del carril: recto y/o giro a la izquierda y/o a la derecha.
	## `rumbo` es el ángulo del sentido de marcha en el plano (+x = 0).
	var col := Color(0.93, 0.93, 0.90)
	var y := 0.013
	var rot := Basis(Vector3.UP, -rumbo)
	var p := func(x: float, z: float) -> Vector3:
		return Vector3(pos.x, y, pos.y) + rot * Vector3(x, 0.0, z)
	c.cara("marcas", p.call(-1.1, -0.11), p.call(0.4, -0.11), p.call(0.4, 0.11), p.call(-1.1, 0.11), col, Vector3.UP)
	if recto:
		c.triangulo("marcas", p.call(0.4, -0.40), p.call(1.15, 0.0), p.call(0.4, 0.40), col, Vector3.UP)
	for lado in [-1.0, 1.0]:
		if (lado < 0.0 and not izq) or (lado > 0.0 and not der):
			continue
		c.cara("marcas", p.call(-0.35, 0.0), p.call(-0.05, 0.0), p.call(-0.05, lado * 0.9), p.call(-0.35, lado * 0.9), col, Vector3.UP)
		c.triangulo("marcas", p.call(-0.5, lado * 0.9), p.call(0.1, lado * 0.9), p.call(-0.2, lado * 1.4), col, Vector3.UP)


func _construir_charcos() -> void:
	if _charcos == null:
		_charcos = MeshInstance3D.new()
		add_child(_charcos)
	var c := Constructor3D.new()
	c.registrar("charco", _mat["charco"])
	var ct := _centro()
	var mh := _mh()
	var mv := _mv()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in range(34):
		var horizontal := rng.randf() < 0.5
		var p: Vector2
		if horizontal:
			var x_min: float = ct.x - mv - (55.0 if Entorno.existe("O") else 0.0)
			var x_max: float = ct.x + mv + (55.0 if Entorno.existe("E") else 0.0)
			p = Vector2(rng.randf_range(x_min, x_max), ct.y + rng.randf_range(-mh + 1.0, mh - 1.0))
		else:
			var z_min: float = ct.y - mh - (38.0 if Entorno.existe("N") else 0.0)
			var z_max: float = ct.y + mh + (38.0 if Entorno.existe("S") else 0.0)
			p = Vector2(ct.x + rng.randf_range(-mv + 1.0, mv - 1.0), rng.randf_range(z_min, z_max))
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
