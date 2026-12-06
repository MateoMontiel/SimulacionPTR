class_name SemaforosVista
extends Node3D
## Semáforos 3D de la intersección: cuatro postes en las esquinas, con el cabezal mirando hacia el
## tránsito que debe obedecerlo, más los indicadores de las sendas peatonales. De noche cada lámpara
## encendida ilumina los alrededores.

var sim: Simulacion

var _raiz: Node3D = null
var _cabezas: Array = []          # por cabezal: {"lamparas": [3 MeshInstance3D], "luz": OmniLight3D, "dir": 0 horizontal / 1 vertical}
var _peatones: Array = []         # por indicador: {"disco": MeshInstance3D, "cruce": String}
var _ultimo: String = ""

static var _mats: Dictionary = {}

const NOMBRES := ["rojo", "amarillo", "verde"]
const COLORES_ON := [Color(1.0, 0.16, 0.14), Color(1.0, 0.82, 0.10), Color(0.18, 1.0, 0.45)]
const COLORES_OFF := [Color(0.22, 0.05, 0.05), Color(0.22, 0.19, 0.03), Color(0.03, 0.20, 0.08)]


static func _preparar() -> void:
	if not _mats.is_empty():
		return
	for i in range(3):
		var on := StandardMaterial3D.new()
		on.albedo_color = COLORES_ON[i]
		on.emission_enabled = true
		on.emission = COLORES_ON[i]
		on.emission_energy_multiplier = 4.0
		_mats["on%d" % i] = on
		var off := StandardMaterial3D.new()
		off.albedo_color = COLORES_OFF[i]
		off.roughness = 0.3
		_mats["off%d" % i] = off
	var poste := StandardMaterial3D.new()
	poste.albedo_color = Color(0.20, 0.21, 0.23)
	poste.roughness = 0.6
	poste.metallic = 0.5
	_mats["poste"] = poste
	var caja := StandardMaterial3D.new()
	caja.albedo_color = Color(0.07, 0.07, 0.08)
	caja.roughness = 0.5
	_mats["caja"] = caja


func _ready() -> void:
	_preparar()
	reconstruir()


func reconstruir() -> void:
	## Vuelve a ubicar los semáforos (cambia con el ancho de la avenida).
	_preparar()
	if _raiz != null:
		_raiz.queue_free()
	_raiz = Node3D.new()
	add_child(_raiz)
	_cabezas.clear()
	_peatones.clear()
	var ct := Vista3D.centro_mundo()
	var ox := Vista3D.m(Entorno.mitad_v()) + 2.0       # separación lateral al centro (calle vertical)
	var oz := Vista3D.m(Entorno.mitad_h()) + 2.0       # ... y (calle horizontal)
	# [posición, 0 = controla la calle horizontal / 1 = la vertical, giro del cabezal para mirar al tránsito, brazo]
	var datos := [
		[Vector3(ct.x - ox, 0, ct.z + oz), 0, PI, "O"],            # derecha (viene del oeste): mira al oeste
		[Vector3(ct.x + ox, 0, ct.z - oz), 0, 0.0, "E"],           # izquierda (viene del este): mira al este
		[Vector3(ct.x - ox, 0, ct.z - oz), 1, PI / 2.0, "N"],      # abajo (viene del norte): mira al norte
		[Vector3(ct.x + ox, 0, ct.z + oz), 1, -PI / 2.0, "S"],     # arriba (viene del sur): mira al sur
	]
	for d in datos:
		if Entorno.existe(d[3]):
			_crear_cabezal(d[0], d[1], d[2])
	for nombre in ["O", "E", "N", "S"]:
		if not Entorno.existe(nombre):
			continue
		var r := Entorno.rect_cruce(nombre)
		var rm := Rect2(Vista3D.m(r.position.x), Vista3D.m(r.position.y), Vista3D.m(r.size.x), Vista3D.m(r.size.y))
		if nombre == "O" or nombre == "E":
			_crear_indicador_peaton(Vector3(rm.get_center().x, 0, rm.position.y - 0.7), nombre)
			_crear_indicador_peaton(Vector3(rm.get_center().x, 0, rm.end.y + 0.7), nombre)
		else:
			_crear_indicador_peaton(Vector3(rm.position.x - 0.7, 0, rm.get_center().y), nombre)
			_crear_indicador_peaton(Vector3(rm.end.x + 0.7, 0, rm.get_center().y), nombre)
	_ultimo = ""


func _malla(malla: Mesh, material: Material, pos: Vector3, padre: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malla
	mi.material_override = material
	mi.position = pos
	padre.add_child(mi)
	return mi


func _crear_cabezal(base: Vector3, controla: int, giro: float) -> void:
	var y0 := 0.15
	var cil := CylinderMesh.new()
	cil.top_radius = 0.07
	cil.bottom_radius = 0.09
	cil.height = 4.4
	cil.radial_segments = 8
	_malla(cil, _mats["poste"], Vector3(base.x, y0 + 2.2, base.z), _raiz)

	var cab := Node3D.new()
	cab.position = Vector3(base.x, y0 + 4.9, base.z)
	cab.rotation.y = giro
	_raiz.add_child(cab)
	var caja := BoxMesh.new()
	caja.size = Vector3(0.38, 1.30, 0.46)
	_malla(caja, _mats["caja"], Vector3.ZERO, cab)
	var visera := BoxMesh.new()
	visera.size = Vector3(0.20, 0.05, 0.44)
	var disco := CylinderMesh.new()
	disco.top_radius = 0.17
	disco.bottom_radius = 0.17
	disco.height = 0.05
	disco.radial_segments = 14
	var lamparas: Array = []
	for i in range(3):
		var y := 0.43 - 0.43 * i
		_malla(visera, _mats["caja"], Vector3(0.24, y + 0.19, 0), cab)
		var l := _malla(disco, _mats["off%d" % i], Vector3(0.20, y, 0), cab)
		l.rotation.z = -PI / 2.0     # el disco mira hacia +X (de cara al tránsito)
		lamparas.append(l)
	var luz := OmniLight3D.new()
	luz.position = Vector3(1.2, 0.0, 0.0)
	luz.omni_range = 8.0
	luz.light_energy = 2.5
	luz.shadow_enabled = false
	luz.visible = false
	cab.add_child(luz)
	_cabezas.append({"lamparas": lamparas, "luz": luz, "dir": controla})


func _crear_indicador_peaton(base: Vector3, cruce: String) -> void:
	var y0 := 0.15
	var cil := CylinderMesh.new()
	cil.top_radius = 0.05
	cil.bottom_radius = 0.06
	cil.height = 1.8
	cil.radial_segments = 6
	_malla(cil, _mats["poste"], Vector3(base.x, y0 + 0.9, base.z), _raiz)
	var caja := BoxMesh.new()
	caja.size = Vector3(0.28, 0.34, 0.28)
	_malla(caja, _mats["caja"], Vector3(base.x, y0 + 1.95, base.z), _raiz)
	var disco := SphereMesh.new()
	disco.radius = 0.11
	disco.height = 0.22
	disco.radial_segments = 8
	disco.rings = 4
	var d := _malla(disco, _mats["on0"], Vector3(base.x, y0 + 1.95, base.z), _raiz)
	d.scale = Vector3(1.5, 1.5, 1.5)
	_peatones.append({"disco": d, "cruce": cruce})


func _process(_delta: float) -> void:
	if sim == null or _raiz == null:
		return
	var s := sim.semaforo
	var clave := "%s|%s|%s" % [s.horizontal, s.vertical, str(Ajustes.noche)]
	if clave == _ultimo:
		return
	_ultimo = clave
	for c in _cabezas:
		var estado: String = s.horizontal if c["dir"] == 0 else s.vertical
		var idx: int = NOMBRES.find(estado)
		for i in range(3):
			c["lamparas"][i].material_override = _mats[("on%d" if i == idx else "off%d") % i]
		var luz: OmniLight3D = c["luz"]
		luz.visible = Ajustes.noche
		luz.light_color = COLORES_ON[idx]
	for p in _peatones:
		var camina := Peaton.senal_peaton(p["cruce"], s)
		p["disco"].material_override = _mats["on2" if camina else "on0"]
