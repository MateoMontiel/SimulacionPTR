class_name ModelosVehiculo
extends RefCounted
## Modelos 3D de los vehículos, armados por código con Constructor3D (sin archivos externos).
## Cada tipo se construye una sola vez y se comparte entre todos los vehículos de ese tipo.
##
## Marco local del modelo: el frente apunta a +X, arriba es +Y, el origen está en el centro del
## vehículo a nivel del suelo. El conductor va del lado -Z (circulación por la derecha).

static var _cache: Dictionary = {}
static var _mat_carroceria: StandardMaterial3D = null
static var _mat_goma: StandardMaterial3D = null
static var _mat_llanta: StandardMaterial3D = null

const VIDRIO := Color(0.10, 0.17, 0.24)


static func material_carroceria() -> StandardMaterial3D:
	if _mat_carroceria == null:
		_mat_carroceria = StandardMaterial3D.new()
		_mat_carroceria.vertex_color_use_as_albedo = true
		_mat_carroceria.roughness = 0.38
		_mat_carroceria.metallic = 0.45
	return _mat_carroceria


static func _material_goma() -> StandardMaterial3D:
	if _mat_goma == null:
		_mat_goma = StandardMaterial3D.new()
		_mat_goma.vertex_color_use_as_albedo = true
		_mat_goma.roughness = 0.9
	return _mat_goma


static func _material_llanta() -> StandardMaterial3D:
	if _mat_llanta == null:
		_mat_llanta = StandardMaterial3D.new()
		_mat_llanta.vertex_color_use_as_albedo = true
		_mat_llanta.roughness = 0.35
		_mat_llanta.metallic = 0.8
	return _mat_llanta


static func obtener(tipo: String) -> Dictionary:
	## Devuelve {"cuerpo", "faros", "frenos", "int_izq", "int_der", "ojos", "faro_pos", "largo", "ancho"}.
	if not _cache.has(tipo):
		_cache[tipo] = _construir(tipo)
	return _cache[tipo]


static func limpiar_cache() -> void:
	_cache.clear()


static func _nuevo() -> Constructor3D:
	var c := Constructor3D.new()
	c.registrar("carroceria", material_carroceria())
	c.registrar("goma", _material_goma())
	c.registrar("llanta", _material_llanta())
	return c


static func _ruedas(c: Constructor3D, xs: Array, ancho_veh: float, radio: float, ancho_rueda: float) -> void:
	for x in xs:
		for lado in [-1.0, 1.0]:
			var zc: float = lado * (ancho_veh / 2.0 - ancho_rueda / 2.0 + 0.02)
			c.cilindro("goma", Vector3(x, radio, zc - ancho_rueda / 2.0), radio, ancho_rueda, Color(0.07, 0.07, 0.08), 12, Vector3(0, 0, 1))
			c.cilindro("llanta", Vector3(x, radio, zc - ancho_rueda / 2.0 - 0.005), radio * 0.58, ancho_rueda + 0.01, Color(0.62, 0.64, 0.68), 10, Vector3(0, 0, 1))


static func _pieza(cajas: Array) -> ArrayMesh:
	## Malla de cajas sueltas [centro, tamaño] (luces, intermitentes) sin material propio.
	var c := Constructor3D.new()
	for b in cajas:
		c.caja("pieza", b[0], b[1], Color.WHITE)
	return c.malla()


static func _construir(tipo: String) -> Dictionary:
	var datos: Dictionary = Ajustes.TIPOS[tipo]
	var L := Vista3D.m(datos["ancho"])
	var W := Vista3D.m(datos["alto"])
	var color: Color = datos["color"]
	var hl := L / 2.0
	var c := _nuevo()
	var res := {"largo": L, "ancho": W}
	var luces_faro: Array = []
	var luces_freno: Array = []
	var int_izq: Array = []
	var int_der: Array = []

	match tipo:
		"camion":
			var largo_cab := 2.0
			c.caja("goma", Vector3(0, 0.55, 0), Vector3(L * 0.96, 0.30, W * 0.78), Color(0.10, 0.10, 0.11))
			# cabina
			var xc := hl - largo_cab / 2.0
			c.tronco("carroceria", Vector3(xc, 0.70, 0), Vector2(largo_cab, W), Vector2(largo_cab * 0.82, W * 0.92), 1.70,
					Vector2(-0.12, 0), [VIDRIO, color, color.darkened(0.2), color], color.lightened(0.12))
			for lado in [-1.0, 1.0]:
				c.caja("carroceria", Vector3(xc + 0.05, 1.95, lado * (W / 2.0 * 0.95)), Vector3(1.0, 0.55, 0.05), VIDRIO)
			# caja de carga
			var largo_caja := L - largo_cab - 0.1
			var xcaja := -hl + largo_caja / 2.0
			c.caja("carroceria", Vector3(xcaja, 1.80, 0), Vector3(largo_caja, 2.1, W * 0.96), Color(0.88, 0.89, 0.92))
			for i in range(1, 7):
				var xr := -hl + largo_caja * i / 7.0
				c.caja("carroceria", Vector3(xr, 1.80, 0), Vector3(0.06, 2.0, W * 0.96 + 0.05), Color(0.66, 0.68, 0.73))
			c.caja("goma", Vector3(-hl + 0.05, 0.55, 0), Vector3(0.14, 0.3, W * 0.96), Color(0.08, 0.08, 0.09))
			_ruedas(c, [hl - 1.0, -hl + 1.0, -hl + 2.3], W, 0.5, 0.32)
			luces_faro = [[Vector3(hl - 0.02, 0.85, 0.7), Vector3(0.08, 0.2, 0.34)], [Vector3(hl - 0.02, 0.85, -0.7), Vector3(0.08, 0.2, 0.34)]]
			luces_freno = [[Vector3(-hl - 0.02, 0.95, 0.8), Vector3(0.08, 0.2, 0.34)], [Vector3(-hl - 0.02, 0.95, -0.8), Vector3(0.08, 0.2, 0.34)]]
			res["ojos"] = Vector3(hl - 1.15, 1.95, -W * 0.22)
			res["faro_pos"] = Vector3(hl, 0.85, 0)
			var yb := 0.95
			for lado in [-1.0, 1.0]:
				var arr: Array = int_izq if lado < 0.0 else int_der
				arr.append([Vector3(hl - 0.03, yb + 0.25, lado * (W / 2.0 - 0.1)), Vector3(0.08, 0.14, 0.22)])
				arr.append([Vector3(-hl + 0.03, yb + 0.25, lado * (W / 2.0 - 0.1)), Vector3(0.08, 0.14, 0.22)])
		"colectivo":
			c.caja("carroceria", Vector3(0, 1.72, 0), Vector3(L, 2.6, W), color)
			c.caja("carroceria", Vector3(0, 0.95, 0), Vector3(L + 0.02, 0.32, W + 0.02), color.darkened(0.25))
			c.caja("goma", Vector3(0, 0.50, 0), Vector3(L * 0.98, 0.34, W * 0.98), Color(0.10, 0.10, 0.11))
			# ventanas laterales
			var n_vent := 7
			var largo_util := L - 2.4
			for i in range(n_vent):
				var xv := -hl + 1.0 + largo_util * (i + 0.5) / n_vent
				for lado in [-1.0, 1.0]:
					c.caja("carroceria", Vector3(xv, 2.35, lado * (W / 2.0 + 0.01)), Vector3(largo_util / n_vent - 0.18, 0.95, 0.03), VIDRIO)
			c.caja("carroceria", Vector3(hl + 0.01, 2.25, 0), Vector3(0.03, 1.4, W * 0.88), VIDRIO)
			c.caja("carroceria", Vector3(-hl - 0.01, 2.45, 0), Vector3(0.03, 0.85, W * 0.72), VIDRIO)
			c.caja("carroceria", Vector3(-0.9, 3.17, 0), Vector3(1.5, 0.28, 1.2), Color(0.78, 0.78, 0.80))
			_ruedas(c, [hl - 1.35, -hl + 1.35], W, 0.5, 0.32)
			luces_faro = [[Vector3(hl - 0.02, 0.95, 0.85), Vector3(0.08, 0.22, 0.36)], [Vector3(hl - 0.02, 0.95, -0.85), Vector3(0.08, 0.22, 0.36)]]
			luces_freno = [[Vector3(-hl - 0.02, 1.0, 0.9), Vector3(0.08, 0.22, 0.34)], [Vector3(-hl - 0.02, 1.0, -0.9), Vector3(0.08, 0.22, 0.34)]]
			res["ojos"] = Vector3(hl - 0.9, 2.45, -W * 0.24)
			res["faro_pos"] = Vector3(hl, 0.95, 0)
			for lado in [-1.0, 1.0]:
				var arr2: Array = int_izq if lado < 0.0 else int_der
				arr2.append([Vector3(hl - 0.03, 1.45, lado * (W / 2.0 - 0.1)), Vector3(0.08, 0.14, 0.22)])
				arr2.append([Vector3(-hl + 0.03, 1.45, lado * (W / 2.0 - 0.1)), Vector3(0.08, 0.14, 0.22)])
		"ambulancia":
			var blanco := Color(0.93, 0.94, 0.95)
			var rojo := Color(0.82, 0.10, 0.10)
			c.caja("carroceria", Vector3(0, 0.80, 0), Vector3(L, 0.90, W), blanco)
			var largo_caja2 := L * 0.66
			c.caja("carroceria", Vector3(-hl + largo_caja2 / 2.0, 1.75, 0), Vector3(largo_caja2, 1.0, W * 0.98), blanco)
			c.tronco("carroceria", Vector3(hl - 0.95, 1.25, 0), Vector2(1.5, W * 0.96), Vector2(1.0, W * 0.86), 0.68,
					Vector2(-0.22, 0), [VIDRIO, VIDRIO, blanco, VIDRIO], blanco)
			c.caja("goma", Vector3(0, 0.40, 0), Vector3(L * 0.98, 0.16, W * 0.98), Color(0.12, 0.12, 0.13))
			for lado in [-1.0, 1.0]:
				c.caja("carroceria", Vector3(0, 1.05, lado * (W / 2.0 + 0.01)), Vector3(L * 0.9, 0.2, 0.03), rojo)
				c.caja("carroceria", Vector3(-hl + largo_caja2 / 2.0, 1.85, lado * (W / 2.0 * 0.98 + 0.01)), Vector3(0.22, 0.72, 0.03), rojo)
				c.caja("carroceria", Vector3(-hl + largo_caja2 / 2.0, 1.85, lado * (W / 2.0 * 0.98 + 0.01)), Vector3(0.72, 0.22, 0.03), rojo)
			c.caja("carroceria", Vector3(-hl + largo_caja2 / 2.0, 2.26, 0), Vector3(0.22, 0.03, 0.72), rojo)
			c.caja("carroceria", Vector3(-hl + largo_caja2 / 2.0, 2.26, 0), Vector3(0.72, 0.03, 0.22), rojo)
			c.caja("goma", Vector3(hl - 1.45, 2.00, 0), Vector3(0.28, 0.1, W * 0.7), Color(0.12, 0.12, 0.13))
			_ruedas(c, [hl - 0.95, -hl + 0.95], W, 0.38, 0.26)
			luces_faro = [[Vector3(hl - 0.02, 0.85, 0.7), Vector3(0.08, 0.18, 0.3)], [Vector3(hl - 0.02, 0.85, -0.7), Vector3(0.08, 0.18, 0.3)]]
			luces_freno = [[Vector3(-hl - 0.02, 1.05, 0.8), Vector3(0.08, 0.2, 0.3)], [Vector3(-hl - 0.02, 1.05, -0.8), Vector3(0.08, 0.2, 0.3)]]
			res["ojos"] = Vector3(hl - 1.0, 1.70, -W * 0.22)
			res["faro_pos"] = Vector3(hl, 0.85, 0)
			res["balizas"] = [Vector3(hl - 1.45, 2.1, -0.42), Vector3(hl - 1.45, 2.1, 0.42)]
			for lado in [-1.0, 1.0]:
				var arr3: Array = int_izq if lado < 0.0 else int_der
				arr3.append([Vector3(hl - 0.03, 1.1, lado * (W / 2.0 - 0.1)), Vector3(0.08, 0.14, 0.22)])
				arr3.append([Vector3(-hl + 0.03, 1.1, lado * (W / 2.0 - 0.1)), Vector3(0.08, 0.14, 0.22)])
		_:
			# auto: carrocería baja, cabina con vidrios y techo
			c.caja("carroceria", Vector3(0, 0.50, 0), Vector3(L, 0.62, W), color)
			c.caja("carroceria", Vector3(hl * 0.55, 0.835, 0), Vector3(L * 0.34, 0.06, W * 0.92), color.lightened(0.10))   # capó
			c.caja("carroceria", Vector3(-hl * 0.78, 0.835, 0), Vector3(L * 0.22, 0.06, W * 0.92), color.lightened(0.10))  # baúl
			c.tronco("carroceria", Vector3(-hl * 0.08, 0.81, 0), Vector2(L * 0.50, W * 0.92), Vector2(L * 0.37, W * 0.80), 0.62,
					Vector2(-L * 0.025, 0), [VIDRIO, VIDRIO, VIDRIO, VIDRIO], color.lightened(0.18))
			c.caja("goma", Vector3(hl - 0.04, 0.34, 0), Vector3(0.14, 0.24, W * 0.97), Color(0.08, 0.08, 0.09))
			c.caja("goma", Vector3(-hl + 0.04, 0.34, 0), Vector3(0.14, 0.24, W * 0.97), Color(0.08, 0.08, 0.09))
			_ruedas(c, [hl * 0.62, -hl * 0.62], W, 0.32, 0.22)
			luces_faro = [[Vector3(hl - 0.02, 0.60, 0.62), Vector3(0.08, 0.15, 0.30)], [Vector3(hl - 0.02, 0.60, -0.62), Vector3(0.08, 0.15, 0.30)]]
			luces_freno = [[Vector3(-hl + 0.0, 0.64, 0.66), Vector3(0.08, 0.14, 0.34)], [Vector3(-hl + 0.0, 0.64, -0.66), Vector3(0.08, 0.14, 0.34)]]
			res["ojos"] = Vector3(-hl * 0.04, 1.22, -W * 0.22)
			res["faro_pos"] = Vector3(hl, 0.6, 0)
			for lado in [-1.0, 1.0]:
				var arr4: Array = int_izq if lado < 0.0 else int_der
				arr4.append([Vector3(hl - 0.03, 0.66, lado * (W / 2.0 - 0.09)), Vector3(0.08, 0.12, 0.20)])
				arr4.append([Vector3(-hl + 0.03, 0.70, lado * (W / 2.0 - 0.09)), Vector3(0.08, 0.12, 0.20)])

	res["cuerpo"] = c.malla()
	res["faros"] = _pieza(luces_faro)
	res["frenos"] = _pieza(luces_freno)
	res["int_izq"] = _pieza(int_izq)
	res["int_der"] = _pieza(int_der)
	return res
