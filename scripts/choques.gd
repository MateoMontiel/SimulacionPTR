class_name Choques
extends RefCounted
## Detección de choques entre vehículos.
##
## Un choque ocurre cuando dos vehículos visibles se superponen físicamente. Las causas que el
## modelo contempla son:
##   - conductor distraído que no ve al coche de adelante (más frecuente con lluvia),
##   - conductor que pasa un semáforo en rojo y se cruza con el tránsito de la otra calle,
##   - error de apreciación del hueco en un giro a la izquierda sin protección.
## Los vehículos chocados quedan detenidos como obstáculo hasta que "llega la grúa".

## Los primeros cuadros de vida no cuentan: un vehículo recién ubicado no debe chocar.
const EDAD_MINIMA := 90
const MARGEN := 8.0   # se achica cada rectángulo para ignorar roces


static func detectar(vehiculos: Array) -> Array:
	## Marca como chocados a los vehículos que se superponen. Devuelve la lista de pares nuevos.
	var candidatos: Array = []
	var rects: Array[Rect2] = []
	for v: Vehiculo in vehiculos:
		if v.eliminar or v.edad < EDAD_MINIMA or not v.en_pantalla():
			continue
		candidatos.append(v)
		rects.append(v.obtener_rect().grow(-MARGEN / 2.0))

	var pares: Array = []
	for i in range(candidatos.size()):
		var a: Vehiculo = candidatos[i]
		for j in range(i + 1, candidatos.size()):
			var b: Vehiculo = candidatos[j]
			if a.chocado and b.chocado:
				continue
			if rects[i].intersects(rects[j]):
				pares.append([a, b])

	for par in pares:
		par[0].chocar()
		par[1].chocar()
	return pares
