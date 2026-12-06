class_name GestorPeatones
extends RefCounted
## Crea, actualiza y retira a los peatones.

var lista: Array = []
var cruzaron: int = 0
var contenedor: Node = null     # nodo del que cuelgan los peatones (opcional)


func limpiar() -> void:
	for p in lista:
		p.queue_free()
	lista = []


func cruzando() -> int:
	var n := 0
	for p in lista:
		if p.estado == "cruzando":
			n += 1
	return n


func esperando() -> int:
	var n := 0
	for p in lista:
		if p.estado == "esperando":
			n += 1
	return n


func actualizar(semaforo: Semaforo, vehiculos: Array) -> void:
	if not Ajustes.peatones_activados:
		limpiar()
		return

	if lista.size() < Ajustes.p_max:
		if randf() < Ajustes.p_por_min / 60.0 / Ajustes.FPS:
			var existentes: Array[String] = []
			for nombre in Peaton.CRUCES_NOMBRES:
				if Entorno.existe(nombre):
					existentes.append(nombre)
			var p := Peaton.new(existentes[randi() % existentes.size()], 1 if randf() < 0.5 else -1)
			lista.append(p)
			if contenedor != null:
				contenedor.add_child(p)
				p.sincronizar()
				p.reset_physics_interpolation()

	var quedan: Array = []
	for p in lista:
		p.actualizar(semaforo, vehiculos)
		if p.estado == "fin":
			cruzaron += 1
			p.queue_free()
		else:
			quedan.append(p)
			p.sincronizar()
	lista = quedan
