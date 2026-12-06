class_name Camino
extends RefCounted
## Trayectoria sobre el plano (x, z en metros) como polilínea con longitud acumulada. Un carril de un
## tramo es un Camino recto; un conector de una intersección es un Camino curvo (Bézier muestreada).

var pts: PackedVector2Array = PackedVector2Array()
var acum: PackedFloat32Array = PackedFloat32Array()
var largo: float = 0.0
var vmax: float = 14.0                      # m/s
var etiqueta: String = ""

# --- datos de la red (los completa RedGeometria) ---
var es_conector: bool = false
var tramo: int = -1                         # carril: tramo al que pertenece
var hacia_b: bool = true                    # carril: sentido a -> b
var indice: int = 0                         # carril: 0 = el más cercano a la línea central
var nodo_ini: int = -1
var nodo_fin: int = -1
var entrada: Camino = null                  # conector: carril del que sale
var salida: Camino = null                   # conector: carril al que llega
var maniobra: String = "recto"              # conector: "recto", "izquierda" o "derecha"
var legal: bool = true                      # conector: respeta las flechas del carril
var grupo: int = -1                         # carril: brazo (para el semáforo); conector: brazo de entrada
var brazo_sal: int = -1                     # conector: brazo por el que sale

# --- estado de la simulación ---
var vehiculos: Array = []                   # vehículos que están sobre este camino


static func desde_puntos(p: PackedVector2Array) -> Camino:
	var c := Camino.new()
	c.pts = p
	c._acumular()
	return c


func _acumular() -> void:
	acum = PackedFloat32Array()
	acum.resize(pts.size())
	var t := 0.0
	for i in range(pts.size()):
		if i > 0:
			t += pts[i].distance_to(pts[i - 1])
		acum[i] = t
	largo = t


func _tramo_en(s: float) -> int:
	## Índice i tal que acum[i] <= s <= acum[i+1].
	var n := pts.size()
	if n < 2:
		return 0
	if s <= 0.0:
		return 0
	if s >= largo:
		return n - 2
	var lo := 0
	var hi := n - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if acum[mid] <= s:
			lo = mid
		else:
			hi = mid
	return lo


func punto(s: float) -> Vector2:
	var i := _tramo_en(s)
	var d := acum[i + 1] - acum[i]
	var f := 0.0 if d < 1e-6 else (s - acum[i]) / d
	return pts[i].lerp(pts[i + 1], f)


func tangente(s: float) -> Vector2:
	var i := _tramo_en(s)
	var v := pts[i + 1] - pts[i]
	if v.length_squared() < 1e-12:
		return Vector2.RIGHT
	return v.normalized()


func inicio() -> Vector2:
	return pts[0]


func fin() -> Vector2:
	return pts[pts.size() - 1]


func distancia_minima(otro: Camino, umbral: float) -> float:
	## Menor distancia entre puntos de las dos polilíneas (muestreadas cada ~1,5 m); se corta apenas
	## baja del umbral. Sirve para saber si dos conectores se cruzan o se juntan.
	var mejor := 1e9
	var paso := 1.5
	var a_s := 0.0
	while a_s <= largo + 0.01:
		var pa := punto(minf(a_s, largo))
		var b_s := 0.0
		while b_s <= otro.largo + 0.01:
			var d := pa.distance_to(otro.punto(minf(b_s, otro.largo)))
			if d < mejor:
				mejor = d
				if mejor < umbral:
					return mejor
			b_s += paso
		a_s += paso
	return mejor


func curvatura_media() -> float:
	## Ángulo total girado / largo (rad/m), para limitar la velocidad en las curvas.
	if pts.size() < 3 or largo < 0.1:
		return 0.0
	var total := 0.0
	for i in range(1, pts.size() - 1):
		var a := (pts[i] - pts[i - 1]).normalized()
		var b := (pts[i + 1] - pts[i]).normalized()
		total += absf(a.angle_to(b))
	return total / largo
