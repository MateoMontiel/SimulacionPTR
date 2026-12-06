class_name Vista3D
extends RefCounted
## Conversión entre las coordenadas lógicas de la simulación y el mundo 3D.
##
## La lógica trabaja en píxeles sobre un plano (x hacia el este, y hacia el sur), como en la versión 2D.
## El mundo 3D está en metros (escala de config.json: `escala_px_por_metro`, 15 px = 1 m):
##   X = x / escala     Z = y / escala     Y = altura
## Así, mirando desde arriba con el norte hacia el fondo de la pantalla, la vista coincide con el plano.


static func m(px: float) -> float:
	## Píxeles lógicos a metros.
	return px / Ajustes.PX_POR_METRO


static func p3(x: float, y: float, altura: float = 0.0) -> Vector3:
	return Vector3(x / Ajustes.PX_POR_METRO, altura, y / Ajustes.PX_POR_METRO)


static func p3v(v: Vector2, altura: float = 0.0) -> Vector3:
	return p3(v.x, v.y, altura)


static func p2(v: Vector3) -> Vector2:
	## Posición 3D (metros) a coordenadas lógicas del plano (px).
	return Vector2(v.x * Ajustes.PX_POR_METRO, v.z * Ajustes.PX_POR_METRO)


static func centro_mundo() -> Vector3:
	## Centro de la intersección en el mundo 3D.
	return p3(Entorno.centro_x(), Entorno.centro_y())
