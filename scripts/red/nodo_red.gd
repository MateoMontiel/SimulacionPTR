class_name NodoRed
extends RefCounted
## Estado en ejecución de un nodo de la red: su semáforo (fases) y las reservas de cruce.
## Cada vehículo pide permiso antes de entrar al nodo; el permiso se concede si el semáforo lo permite,
## ninguno de los conectores ocupados se cruza con el suyo y hay lugar libre en el carril de salida.

const TODO_ROJO := 1.0

var id: int = -1
var geo: RedGeometria
var fases: Array = []              # cada fase: índices de brazo con verde
var verde: float = 7.0
var amarillo: float = 1.4
var fase: int = 0
var t: float = 0.0
var ocupados: Dictionary = {}      # conector -> cantidad de vehículos con permiso que aún no lo liberaron
var reservas: Dictionary = {}      # carril de salida -> vehículos con permiso que todavía no entraron en él


func _init(g: RedGeometria, nodo: int, verde_s: float) -> void:
	geo = g
	id = nodo
	fases = g.fases[nodo]
	verde = verde_s
	amarillo = clampf(0.2 * verde_s, 1.0, 3.0)


func semaforizado() -> bool:
	return fases.size() >= 2


func actualizar(dt: float) -> void:
	if not semaforizado():
		return
	t += dt
	if t >= verde + TODO_ROJO:
		t = 0.0
		fase = (fase + 1) % fases.size()


func estado_brazo(i: int) -> String:
	if not semaforizado():
		return "verde"
	if not (i in (fases[fase] as Array)):
		return "rojo"
	if t < verde - amarillo:
		return "verde"
	if t < verde:
		return "amarillo"
	return "rojo"


func segundos_restantes() -> float:
	return maxf(0.0, verde - t) if semaforizado() else 0.0


func espacio_libre(carril: Camino) -> float:
	## Largo libre al comienzo del carril (hasta la cola del primer vehículo que está en él).
	var libre := carril.largo
	for w in carril.vehiculos:
		libre = minf(libre, (w as VehiculoRed).s - (w as VehiculoRed).largo / 2.0)
	return libre


func puede_pasar(v: VehiculoRed, plan: Camino, dist_linea: float, vehiculos_cerca: Array) -> bool:
	# 1. semáforo
	if semaforizado():
		var est := estado_brazo(plan.grupo)
		if est == "rojo":
			return false
		if est == "amarillo" and v.v * v.v / (2.0 * v.b_conf) < dist_linea - 1.0:
			return false           # alcanza a frenar: no cruza en amarillo
	# 2. lugar en el carril de salida (no se bloquea la intersección)
	var pendientes: int = int(reservas.get(plan.salida, 0))
	if espacio_libre(plan.salida) < (v.largo + 3.0) * (1 + pendientes):
		return false
	# 3. conflictos con los que ya tienen permiso
	for c2 in ocupados:
		if ocupados[c2] > 0 and geo.hay_conflicto(plan, c2):
			return false
	# 4. el giro a la izquierda deja pasar a quien viene de frente y está por llegar (salvo que ya esperó mucho)
	if plan.maniobra == "izquierda" and v.espera_linea < 8.0:
		for w: VehiculoRed in vehiculos_cerca:
			if w == v or w.concedido or w.plan == null or w.camino == null or w.camino.es_conector:
				continue
			if w.plan.maniobra == "izquierda":
				continue
			var d := w.camino.largo - w.s - w.largo / 2.0
			if d < 45.0 and d / maxf(w.v, 2.0) < 3.0 and geo.hay_conflicto(plan, w.plan):
				return false
	return true


func reservar(plan: Camino) -> void:
	ocupados[plan] = int(ocupados.get(plan, 0)) + 1
	reservas[plan.salida] = int(reservas.get(plan.salida, 0)) + 1


func entro_en_salida(plan: Camino) -> void:
	reservas[plan.salida] = maxi(0, int(reservas.get(plan.salida, 0)) - 1)


func libero_conector(plan: Camino) -> void:
	ocupados[plan] = maxi(0, int(ocupados.get(plan, 0)) - 1)
