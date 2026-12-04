class_name SemaforosRed
extends Node3D
## Semáforos 3D de una red: un poste con cabezal junto a la línea de parada de cada brazo de cada
## intersección con semáforo. Los colores siguen el estado de `SimulacionRed`.

var sim: SimulacionRed = null
var _raiz: Node3D = null
var _cabezas: Array = []            # {"lamparas": Array[MeshInstance3D], "luz": OmniLight3D, "nodo": int, "brazo": int}
var _ultimo: String = ""


func reconstruir(geo: RedGeometria) -> void:
	SemaforosVista._preparar()
	if _raiz != null:
		_raiz.queue_free()
	_raiz = Node3D.new()
	add_child(_raiz)
	_cabezas.clear()
	_ultimo = ""
	if geo == null:
		return
	for n in geo.red.nodos:
		if not geo.es_semaforizado(n):
			continue
		var lista: Array = geo.brazos[n]
		for i in range(lista.size()):
			var a: Dictionary = lista[i]
			var entra: Array = a["entra"]
			var ult: Camino = entra[entra.size() - 1]
			var tg := ult.tangente(0.0)
			var der := Vector2(-tg.y, tg.x)
			var base := ult.fin() + der * (RedGeometria.ANCHO_CARRIL / 2.0 + 1.5) + tg * 0.6
			_cabezal(Vector3(base.x, 0.0, base.y), -atan2((a["dir"] as Vector2).y, (a["dir"] as Vector2).x), n, i)


func _malla(malla: Mesh, material: Material, pos: Vector3, padre: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malla
	mi.material_override = material
	mi.position = pos
	padre.add_child(mi)
	return mi


func _cabezal(base: Vector3, giro: float, nodo: int, brazo: int) -> void:
	var m: Dictionary = SemaforosVista._mats
	var y0 := ALTO_BASE
	var cil := CylinderMesh.new()
	cil.top_radius = 0.07
	cil.bottom_radius = 0.09
	cil.height = 4.4
	cil.radial_segments = 8
	_malla(cil, m["poste"], Vector3(base.x, y0 + 2.2, base.z), _raiz)
	var cab := Node3D.new()
	cab.position = Vector3(base.x, y0 + 4.9, base.z)
	cab.rotation.y = giro
	_raiz.add_child(cab)
	var caja := BoxMesh.new()
	caja.size = Vector3(0.38, 1.30, 0.46)
	_malla(caja, m["caja"], Vector3.ZERO, cab)
	var visera := BoxMesh.new()
	visera.size = Vector3(0.20, 0.05, 0.44)
	var disco := CylinderMesh.new()
	disco.top_radius = 0.17
	disco.bottom_radius = 0.17
	disco.height = 0.05
	disco.radial_segments = 14
	var lamparas: Array = []
	for i in range(3):
		var yy := 0.43 - 0.43 * i
		_malla(visera, m["caja"], Vector3(0.24, yy + 0.19, 0), cab)
		var l := _malla(disco, m["off%d" % i], Vector3(0.20, yy, 0), cab)
		l.rotation.z = -PI / 2.0
		lamparas.append(l)
	_cabezas.append({"lamparas": lamparas, "nodo": nodo, "brazo": brazo, "luz": null})


const ALTO_BASE := 0.15


func _process(_delta: float) -> void:
	if sim == null or _raiz == null or not sim.activa:
		return
	var partes: Array = []
	for c in _cabezas:
		var rt: NodoRed = sim.nodos_rt.get(c["nodo"])
		if rt != null:
			partes.append(rt.estado_brazo(c["brazo"]).substr(0, 1))
	var clave := "".join(partes)
	if clave == _ultimo:
		return
	_ultimo = clave
	var m: Dictionary = SemaforosVista._mats
	for c in _cabezas:
		var rt: NodoRed = sim.nodos_rt.get(c["nodo"])
		if rt == null:
			continue
		var idx: int = SemaforosVista.NOMBRES.find(rt.estado_brazo(c["brazo"]))
		for i in range(3):
			c["lamparas"][i].material_override = m[("on%d" if i == idx else "off%d") % i]
