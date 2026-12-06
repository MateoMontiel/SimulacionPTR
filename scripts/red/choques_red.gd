class_name ChoquesRed
extends RefCounted
## Detección de choques en la red: dos vehículos chocan cuando sus rectángulos (orientados según su rumbo)
## se superponen. Se achican un poco para ignorar los roces. Los chocados quedan detenidos hasta que llega
## la grúa. Causas: conductor distraído, cruce en rojo y giro a la izquierda sin esperar el hueco.

const EDAD_MINIMA := 3.0         # s: un vehículo recién creado no cuenta
const MARGEN := 0.25             # m que se achica cada lado


static func _ejes(v: VehiculoRed) -> Array:
	var d := Vector2(cos(v.yaw), sin(v.yaw))
	return [d, Vector2(-d.y, d.x)]


static func _proyeccion(c: Vector2, ejes: Array, semi: Vector2, eje: Vector2) -> Vector2:
	var r: float = absf(eje.dot(ejes[0])) * semi.x + absf(eje.dot(ejes[1])) * semi.y
	var m := eje.dot(c)
	return Vector2(m - r, m + r)


static func se_superponen(a: VehiculoRed, b: VehiculoRed, ca: Vector2 = Vector2.INF, cb: Vector2 = Vector2.INF) -> bool:
	if ca == Vector2.INF:
		ca = a.posicion_plano()
	if cb == Vector2.INF:
		cb = b.posicion_plano()
	if ca.distance_squared_to(cb) > 64.0:
		return false
	var ea := _ejes(a)
	var eb := _ejes(b)
	var sa := Vector2(a.largo / 2.0 - MARGEN, a.anch / 2.0 - MARGEN)
	var sb := Vector2(b.largo / 2.0 - MARGEN, b.anch / 2.0 - MARGEN)
	for eje: Vector2 in [ea[0], ea[1], eb[0], eb[1]]:
		var pa := _proyeccion(ca, ea, sa, eje)
		var pb := _proyeccion(cb, eb, sb, eje)
		if pa.y < pb.x or pb.y < pa.x:
			return false
	return true


static func causa(a: VehiculoRed, b: VehiculoRed) -> String:
	if a.imprudente == "semaforo" or b.imprudente == "semaforo":
		return "semáforo en rojo"
	if a.imprudente == "giro" or b.imprudente == "giro":
		return "giro sin esperar"
	if a.distraido > 0.0 or b.distraido > 0.0 or a.distraccion_reciente > 0.0 or b.distraccion_reciente > 0.0:
		return "distracción"
	return "otra"


static func detectar(vehiculos: Array) -> Array:
	## Devuelve los pares [a, b, causa] que chocan en este instante (y todavía no estaban chocados juntos).
	var cand: Array = []
	var pos: PackedVector2Array = PackedVector2Array()
	for v: VehiculoRed in vehiculos:
		if not v.eliminar and v.edad >= EDAD_MINIMA and v.camino != null:
			cand.append(v)
			pos.append(v.posicion_plano())
	var out: Array = []
	for i in range(cand.size()):
		var a: VehiculoRed = cand[i]
		var pa := pos[i]
		for j in range(i + 1, cand.size()):
			var pb := pos[j]
			if absf(pa.x - pb.x) > 8.0 or absf(pa.y - pb.y) > 8.0:
				continue
			var b: VehiculoRed = cand[j]
			if a.chocado and b.chocado:
				continue
			if se_superponen(a, b, pa, pb):
				out.append([a, b, causa(a, b)])
	return out
