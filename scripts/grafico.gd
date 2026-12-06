class_name Grafico
extends Control
## Gráficos de estadísticas dibujados con _draw(): líneas (doble eje), barras y circular.

const PALETA: Array[Color] = [
	Color8(86, 180, 233), Color8(230, 159, 0), Color8(0, 158, 115),
	Color8(204, 121, 167), Color8(213, 94, 0), Color8(240, 228, 66),
]
const C_EJE := Color(0.43, 0.47, 0.53)
const C_GRILLA := Color(0.18, 0.21, 0.26)
const C_TEXTO := Color(0.78, 0.82, 0.88)
const C_TEXTO_SUAVE := Color(0.51, 0.56, 0.62)

var sim                  # Simulacion o SimulacionRed (se usa stats, vehiculos y peatones)
var modo: int = 0     # 0 líneas, 1 salidas por sentido, 2 composición, 3 eventos


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _texto(pos: Vector2, txt: String, color: Color = C_TEXTO, ancla: String = "izq", tam: int = 12) -> Vector2:
	var fuente := get_theme_default_font()
	var ancho := fuente.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam).x
	var p := pos
	if ancla == "der":
		p.x -= ancho
	elif ancla == "centro":
		p.x -= ancho / 2.0
	draw_string(fuente, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, tam, color)
	return Vector2(p.x + ancho, p.y)


static func _fmt(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, floorf(v)) else String.num(v, 1)


static func _bonito(maximo: float) -> float:
	## Redondea el máximo del eje hacia un valor "lindo" (1, 2, 5, 10...).
	if maximo <= 0.0:
		return 1.0
	var exp10 := pow(10.0, floor(log(maximo) / log(10.0)))
	for paso in [1.0, 2.0, 5.0, 10.0]:
		if maximo <= paso * exp10:
			return paso * exp10
	return 10.0 * exp10


func _draw() -> void:
	if sim == null:
		return
	match modo:
		0:
			_lineas()
		1:
			var datos: Array = []
			if sim.has_method("datos_salidas"):
				datos = sim.datos_salidas()
			else:
				for d in range(4):
					datos.append([Entorno.NOMBRE_SENTIDO[d], sim.stats.salidas[d]])
			_barras(datos)
		2:
			var conteo: Dictionary = {}
			for v in sim.vehiculos:
				if not v.eliminar:
					conteo[v.tipo] = int(conteo.get(v.tipo, 0)) + 1
			var claves := conteo.keys()
			claves.sort()
			var datos2: Array = []
			for k in claves:
				datos2.append([k, conteo[k]])
			_circular(datos2)
		_:
			_barras([
				["Giro izq.", sim.stats.giros["izquierda"]],
				["Giro der.", sim.stats.giros["derecha"]],
				["Peatones", sim.peatones.cruzaron],
				["Choques", sim.stats.choques],
				["Ambul.", sim.stats.ambulancias],
			])


func _lineas() -> void:
	var series := [
		["Vel. prom. (km/h)", sim.stats.serie("vel_prom_kmh"), PALETA[0]],
		["Detenidos", sim.stats.serie("detenidos"), PALETA[1]],
	]
	var area := Rect2(36.0, 20.0, size.x - 72.0, size.y - 28.0)
	var lx := 36.0
	for s in series:
		draw_rect(Rect2(lx, 6.0, 10.0, 4.0), s[2])
		var fin := _texto(Vector2(lx + 14.0, 12.0), s[0])
		lx = fin.x + 12.0
	if series[0][1].size() < 2:
		_texto(area.get_center(), "Reuniendo datos...", C_TEXTO_SUAVE, "centro")
		return
	for i in range(5):
		var y := area.position.y + area.size.y * i / 4.0
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), C_GRILLA, 1.0)
	draw_line(Vector2(area.position.x, area.end.y), area.end, C_EJE, 1.0)
	for k in range(2):
		var valores: Array = series[k][1]
		if valores.size() < 2:
			continue
		var maximo := _bonito(maxf(float(valores.max()), 1e-9))
		var pts := PackedVector2Array()
		for i in range(valores.size()):
			var px := area.position.x + area.size.x * i / float(valores.size() - 1)
			var py := area.end.y - area.size.y * minf(float(valores[i]), maximo) / maximo
			pts.append(Vector2(px, py))
		draw_polyline(pts, series[k][2], 2.0, true)
		draw_circle(pts[pts.size() - 1], 3.0, series[k][2])
		var etiqueta := _fmt(maximo)
		if k == 0:
			_texto(Vector2(area.position.x - 4.0, area.position.y + 9.0), etiqueta, series[k][2], "der", 11)
			_texto(Vector2(area.position.x - 4.0, area.end.y), "0", series[k][2], "der", 11)
		else:
			_texto(Vector2(area.end.x + 4.0, area.position.y + 9.0), etiqueta, series[k][2], "izq", 11)
			_texto(Vector2(area.end.x + 4.0, area.end.y), "0", series[k][2], "izq", 11)


func _barras(datos: Array) -> void:
	var area := Rect2(8.0, 20.0, size.x - 16.0, size.y - 20.0 - 22.0)
	var mayor := 1.0
	for d in datos:
		mayor = maxf(mayor, float(d[1]))
	var maximo := _bonito(mayor)
	var n := datos.size()
	var hueco := 10.0
	var ancho_barra := maxf(8.0, (area.size.x - hueco * (n + 1)) / n)
	for i in range(5):
		var y := area.position.y + area.size.y * i / 4.0
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), C_GRILLA, 1.0)
	draw_line(Vector2(area.position.x, area.end.y), area.end, C_EJE, 1.0)
	_texto(Vector2(area.end.x, 10.0), "máx %s" % _fmt(maximo), C_TEXTO_SUAVE, "der", 11)
	for i in range(n):
		var bx := area.position.x + hueco + i * (ancho_barra + hueco)
		var alto := area.size.y * minf(float(datos[i][1]), maximo) / maximo
		draw_rect(Rect2(bx, area.end.y - alto, ancho_barra, alto), PALETA[i % PALETA.size()])
		_texto(Vector2(bx + ancho_barra / 2.0, area.end.y - alto - 4.0), str(datos[i][1]), C_TEXTO, "centro")
		_texto(Vector2(bx + ancho_barra / 2.0, area.end.y + 15.0), str(datos[i][0]), C_TEXTO_SUAVE, "centro", 11)


func _circular(datos: Array) -> void:
	var total := 0.0
	for d in datos:
		total += float(d[1])
	if total <= 0.0:
		_texto(size / 2.0, "Sin datos", C_TEXTO_SUAVE, "centro")
		return
	var radio := minf(size.y / 2.0 - 6.0, size.x / 3.0)
	var centro := Vector2(radio + 12.0, size.y / 2.0)
	var angulo := -PI / 2.0
	for i in range(datos.size()):
		var valor := float(datos[i][1])
		if valor <= 0.0:
			continue
		var barrido := TAU * valor / total
		var pasos := maxi(2, int(barrido / 0.08))
		var pts := PackedVector2Array([centro])
		for k in range(pasos + 1):
			var a := angulo + barrido * k / pasos
			pts.append(centro + Vector2(cos(a), sin(a)) * radio)
		draw_colored_polygon(pts, PALETA[i % PALETA.size()])
		var borde := pts.duplicate()
		borde.append(pts[0])
		draw_polyline(borde, Color(0.08, 0.10, 0.14), 1.0, true)
		angulo += barrido
	var lx := centro.x + radio + 22.0
	var ly := 18.0
	for i in range(datos.size()):
		draw_rect(Rect2(lx, ly - 10.0, 11.0, 11.0), PALETA[i % PALETA.size()])
		_texto(Vector2(lx + 17.0, ly), "%s: %d (%d%%)" % [datos[i][0], datos[i][1], roundi(100.0 * float(datos[i][1]) / total)])
		ly += 20.0
