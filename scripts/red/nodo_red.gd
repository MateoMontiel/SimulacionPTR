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
var emergencia_brazo: int = -1     # brazo por el que se acerca una ambulancia (se le da verde)
var gestor_peatones: GestorPeatonesRed = null
var emergencia_efectiva: int = -1  # la que se está atendiendo (con límite de tiempo para no dejar a nadie sin verde)
var _sostenido: float = 0.0
var _bloqueo_emergencia: float = 0.0
const MAX_SOSTENER := 12.0
const ESPERA_TRAS_SOSTENER := 20.0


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
	_bloqueo_emergencia = maxf(0.0, _bloqueo_emergencia - dt)
	emergencia_efectiva = emergencia_brazo if _bloqueo_emergencia <= 0.0 else -1
	if emergencia_efectiva == -1:
		_sostenido = 0.0
	else:
		var f_amb := fase_con(emergencia_efectiva)
		if f_amb != fase:
			if t < verde - amarillo:
				t = verde - amarillo              # se corta el verde: amarillo y luego todo-rojo
		elif t > verde - amarillo - 0.3:
			t = verde - amarillo - 0.3            # se sostiene el verde hasta que pase la ambulancia
			_sostenido += dt
			if _sostenido > MAX_SOSTENER:         # la ambulancia no avanza: se vuelve al ciclo normal un rato
				_bloqueo_emergencia = ESPERA_TRAS_SOSTENER
				_sostenido = 0.0
	if t >= verde + TODO_ROJO:
		t = 0.0
		var f_e := fase_con(emergencia_efectiva) if emergencia_efectiva != -1 else -1
		fase = f_e if f_e != -1 else (fase + 1) % fases.size()


func fase_con(brazo: int) -> int:
	for i in range(fases.size()):
		if brazo in (fases[i] as Array):
			return i
	return -1


func tiempo_hasta_verde(brazo: int) -> float:
	## Segundos hasta que el brazo tenga verde (0 si ya lo tiene).
	if not semaforizado():
		return 0.0
	var f := fase_con(brazo)
	if f == fase:
		return 0.0 if t < verde else (verde + TODO_ROJO - t) + (fases.size() - 1) * (verde + TODO_ROJO)
	var ciclo := verde + TODO_ROJO
	var faltan := (f - fase + fases.size()) % fases.size()
	return (ciclo - t) + (faltan - 1) * ciclo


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
	var emergencia_pasa := v.prioridad and v.espera_linea > 6.0     # la ambulancia cruza con precaución
	if semaforizado() and not emergencia_pasa:
		var est := estado_brazo(plan.grupo)
		if est == "rojo":
			return false
		if est == "amarillo" and v.v * v.v / (2.0 * v.b_conf) < dist_linea - 1.0:
			return false           # alcanza a frenar: no cruza en amarillo
	# 1b. peatones cruzando por donde pasará (senda de entrada o de salida)
	if gestor_peatones != null and (gestor_peatones.cruzando_en(id, plan.grupo) or gestor_peatones.cruzando_en(id, plan.brazo_sal)):
		return false
	# 2. lugar en el carril de salida (no se bloquea la intersección)
	var pendientes: int = int(reservas.get(plan.salida, 0))
	if espacio_libre(plan.salida) < (v.largo + 3.0) * (1 + pendientes):
		return false
	var arriesga := v.imprudente == "giro" and plan.maniobra == "izquierda"
	# 3. conflictos con los que ya tienen permiso
	if not arriesga:
		for c2 in ocupados:
			if ocupados[c2] > 0 and geo.hay_conflicto(plan, c2):
				return false
	# 4. el giro a la izquierda deja pasar a quien viene de frente y está por llegar (salvo que ya esperó mucho)
	if plan.maniobra == "izquierda" and v.espera_linea < 8.0 and not arriesga:
		for w: VehiculoRed in vehiculos_cerca:
			if w == v or w.concedido or w.plan == null or w.camino == null or w.camino.es_conector:
				continue
			if w.plan.maniobra == "izquierda":
				continue
			var d := w.camino.largo - w.s - w.largo / 2.0
			if d < 45.0 and d / maxf(w.v, 2.0) < 3.0 and geo.hay_conflicto(plan, w.plan):
				return false
	# 5. quien espera hace mucho (y tiene verde) pasa antes: se evita que un giro quede esperando indefinidamente
	if v.espera_linea < 20.0:
		for w: VehiculoRed in vehiculos_cerca:
			if w == v or w.concedido or w.plan == null or w.camino == null or w.camino.es_conector:
				continue
			if w.espera_linea >= 20.0 and w.nodos[w.k] == id and w.camino.largo - w.s < 12.0 					and estado_brazo(w.plan.grupo) != "rojo" and geo.hay_conflicto(plan, w.plan):
				return false
	return true


func vehiculo_en_cruce(brazo: int) -> bool:
	## Hay vehículos con permiso (o dentro del cruce) que pasan por la senda de ese brazo.
	for c in ocupados:
		if ocupados[c] > 0 and ((c as Camino).grupo == brazo or (c as Camino).brazo_sal == brazo):
			return true
	return false


func reservar(plan: Camino) -> void:
	ocupados[plan] = int(ocupados.get(plan, 0)) + 1
	reservas[plan.salida] = int(reservas.get(plan.salida, 0)) + 1


func entro_en_salida(plan: Camino) -> void:
	reservas[plan.salida] = maxi(0, int(reservas.get(plan.salida, 0)) - 1)


func libero_conector(plan: Camino) -> void:
	ocupados[plan] = maxi(0, int(ocupados.get(plan, 0)) - 1)
