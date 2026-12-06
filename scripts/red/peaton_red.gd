class_name PeatonRed
extends Peaton
## Peatón de la red de calles: cruza por la senda de un brazo de una intersección con semáforo.
## Trabaja en metros: `pos` (plano x, z), `vel` en m/s. Reutiliza el modelo 3D de `Peaton`.

var nodo: int = -1
var brazo: int = -1
var vel: float = 1.3
var espera_s: float = 0.0
var largo_cruce: float = 0.0


func _init(n: int = -1, idx_brazo: int = -1, p_ini: Vector2 = Vector2.ZERO, p_fin: Vector2 = Vector2.ZERO) -> void:
	super._init("")
	nodo = n
	brazo = idx_brazo
	inicio = p_ini
	fin = p_fin
	pos = p_ini
	rumbo = (p_fin - p_ini).angle()
	vel = randf_range(1.15, 1.5)
	largo_cruce = p_ini.distance_to(p_fin)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT


func segundos_para_cruzar() -> float:
	return largo_cruce / vel


func actualizar_red(rt: NodoRed, dt: float, vehiculos_cerca: bool) -> void:
	## `vehiculos_cerca`: hay vehículos con permiso pasando por esa senda.
	if estado == "esperando":
		espera_s += dt
		var ok_vehiculos := not rt.vehiculo_en_cruce(brazo) and not vehiculos_cerca
		var puede := false
		if rt.emergencia_efectiva != -1:
			puede = false                                  # pasa una ambulancia: nadie arranca
		elif not rt.semaforizado():
			puede = true
		elif rt.estado_brazo(brazo) == "rojo":
			# alcanza el tiempo, o ya esperó demasiado y los vehículos van a ceder igual
			puede = rt.tiempo_hasta_verde(brazo) >= 0.55 * segundos_para_cruzar() or espera_s > 25.0
		if puede and ok_vehiculos:
			estado = "cruzando"
	elif estado == "cruzando":
		var d := fin - pos
		var dist := d.length()
		if dist <= vel * dt:
			pos = fin
			estado = "fin"
		else:
			pos += d / dist * vel * dt
		_fase += 9.0 * dt


func sincronizar() -> void:
	position = Vector3(pos.x, 0.0, pos.y)
	rotation.y = -rumbo
	if _pierna_i != null:
		var paso := sin(_fase) * 0.55 if estado == "cruzando" else 0.0
		_pierna_i.rotation.z = paso
		_pierna_d.rotation.z = -paso
