class_name Constructor3D
extends RefCounted
## Arma mallas a partir de formas simples (cajas, troncos, cilindros, esferas, prismas) con color por
## vértice. Las formas se agrupan por material y todo el conjunto sale como UNA sola malla: así una
## ciudad entera o un vehículo se dibujan con muy pocas llamadas.
##
## Convención: los cuatro vértices de cada cara se pasan en cualquier orden cíclico consistente;
## `hacia` indica hacia dónde mira la cara y el constructor ordena los vértices para que Godot la
## considere frontal.

var _st: Dictionary = {}     # nombre del material -> SurfaceTool
var _mat: Dictionary = {}    # nombre del material -> Material


func registrar(nombre: String, material: Material) -> void:
	_mat[nombre] = material


func _s(nombre: String) -> SurfaceTool:
	if not _st.has(nombre):
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[nombre] = s
	return _st[nombre]


func _v(s: SurfaceTool, p: Vector3, n: Vector3, c: Color, uv: Vector2) -> void:
	s.set_normal(n)
	s.set_color(c)
	s.set_uv(uv)
	s.add_vertex(p)


func cara(nombre: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color,
		hacia: Vector3 = Vector3.ZERO, uv_a: Vector2 = Vector2.ZERO, uv_b: Vector2 = Vector2.ZERO,
		uv_c: Vector2 = Vector2.ZERO, uv_d: Vector2 = Vector2.ZERO) -> void:
	## Cuadrilátero a-b-c-d.
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		n = (c - a).cross(d - a)          # a, b, c alineados: usar otra terna
	n = n.normalized()
	if hacia != Vector3.ZERO and n.dot(hacia) < 0.0:
		# invertir el orden de los vértices para que la cara mire hacia `hacia`
		var t := b
		b = d
		d = t
		var tu := uv_b
		uv_b = uv_d
		uv_d = tu
		n = -n
	var s := _s(nombre)
	# Godot considera frontales las caras en sentido horario: se emiten (a,c,b) y (a,d,c)
	_v(s, a, n, color, uv_a)
	_v(s, c, n, color, uv_c)
	_v(s, b, n, color, uv_b)
	_v(s, a, n, color, uv_a)
	_v(s, d, n, color, uv_d)
	_v(s, c, n, color, uv_c)


func triangulo(nombre: String, a: Vector3, b: Vector3, c: Vector3, color: Color, hacia: Vector3) -> void:
	var n := (b - a).cross(c - a).normalized()
	if n.dot(hacia) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	var s := _s(nombre)
	_v(s, a, n, color, Vector2.ZERO)
	_v(s, c, n, color, Vector2.ZERO)
	_v(s, b, n, color, Vector2.ZERO)


# --------------------------------------------------
# Formas
# --------------------------------------------------
func caja(nombre: String, centro: Vector3, tam: Vector3, color: Color, yaw: float = 0.0,
		uv_m: Vector2 = Vector2.ZERO, color_techo: Color = Color(-1, 0, 0)) -> void:
	## Caja con centro en `centro`. `yaw` la gira alrededor del eje Y. Con `uv_m` (metros por baldosa)
	## las paredes llevan coordenadas de textura para repetir una textura de ventanas.
	var h := tam / 2.0
	var rot := Basis(Vector3.UP, yaw)
	var techo := color if color_techo.r < 0.0 else color_techo
	var caras := [
		# [normal local, eje u local, eje v local, color]
		[Vector3.RIGHT, Vector3(0, 0, -1), Vector3.UP, color],
		[Vector3.LEFT, Vector3(0, 0, 1), Vector3.UP, color],
		[Vector3.BACK, Vector3(1, 0, 0), Vector3.UP, color],
		[Vector3.FORWARD, Vector3(-1, 0, 0), Vector3.UP, color],
		[Vector3.UP, Vector3(1, 0, 0), Vector3(0, 0, 1), techo],
		[Vector3.DOWN, Vector3(1, 0, 0), Vector3(0, 0, -1), color],
	]
	for f in caras:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var base := n * Vector3(h.x, h.y, h.z)
		var su := absf(u.x) * h.x + absf(u.y) * h.y + absf(u.z) * h.z
		var sv := absf(v.x) * h.x + absf(v.y) * h.y + absf(v.z) * h.z
		var p00 := centro + rot * (base - u * su - v * sv)
		var p10 := centro + rot * (base + u * su - v * sv)
		var p11 := centro + rot * (base + u * su + v * sv)
		var p01 := centro + rot * (base - u * su + v * sv)
		var uva := Vector2.ZERO
		var uvb := Vector2.ZERO
		var uvc := Vector2.ZERO
		var uvd := Vector2.ZERO
		if uv_m != Vector2.ZERO and absf(n.y) < 0.5:
			var w := 2.0 * su / uv_m.x
			var alto := 2.0 * sv / uv_m.y
			uva = Vector2(0.0, alto)
			uvb = Vector2(w, alto)
			uvc = Vector2(w, 0.0)
			uvd = Vector2(0.0, 0.0)
		cara(nombre, p00, p10, p11, p01, f[3], rot * n, uva, uvb, uvc, uvd)


func suelo(nombre: String, rect: Rect2, y: float, color: Color, uv_m: float = 0.0) -> void:
	## Rectángulo horizontal (visto desde arriba) en el plano XZ, a altura `y`.
	var a := Vector3(rect.position.x, y, rect.position.y)
	var b := Vector3(rect.end.x, y, rect.position.y)
	var c := Vector3(rect.end.x, y, rect.end.y)
	var d := Vector3(rect.position.x, y, rect.end.y)
	var uva := Vector2.ZERO
	var uvb := Vector2.ZERO
	var uvc := Vector2.ZERO
	var uvd := Vector2.ZERO
	if uv_m > 0.0:
		uva = Vector2(a.x, a.z) / uv_m
		uvb = Vector2(b.x, b.z) / uv_m
		uvc = Vector2(c.x, c.z) / uv_m
		uvd = Vector2(d.x, d.z) / uv_m
	cara(nombre, a, b, c, d, color, Vector3.UP, uva, uvb, uvc, uvd)


func poligono(nombre: String, pts: Array, y: float, color: Color, uv_m: float = 0.0) -> void:
	## Polígono horizontal cualquiera (se triangula) en el plano XZ a altura `y`, visto desde arriba.
	## `pts` son Vector2 (x, z). Con `uv_m` la textura se repite cada `uv_m` metros.
	var n := pts.size()
	if n < 3:
		return
	var idx := Geometry2D.triangulate_polygon(PackedVector2Array(pts))
	if idx.is_empty():
		return
	var s := _s(nombre)
	for t in range(0, idx.size(), 3):
		var a: Vector2 = pts[idx[t]]
		var b: Vector2 = pts[idx[t + 1]]
		var c: Vector2 = pts[idx[t + 2]]
		var va := Vector3(a.x, y, a.y)
		var vb := Vector3(b.x, y, b.y)
		var vc := Vector3(c.x, y, c.y)
		# se emite (a, c, b): para que mire hacia arriba la normal (b-a)x(c-a) debe apuntar hacia +Y
		if (vb - va).cross(vc - va).y < 0.0:
			var tmp := vb
			vb = vc
			vc = tmp
		var inv := uv_m if uv_m > 0.0 else 0.0
		for v in [va, vc, vb]:
			var uv := Vector2.ZERO if inv <= 0.0 else Vector2(v.x, v.z) / inv
			_v(s, v, Vector3.UP, color, uv)


func prisma_poligono(nombre: String, pts: Array, y0: float, y1: float, color: Color, color_techo: Color = Color(-1, 0, 0)) -> void:
	## Extrusión de un polígono cualquiera (no hace falta que sea convexo) del plano XZ.
	var n := pts.size()
	if n < 3:
		return
	var techo := color if color_techo.r < 0.0 else color_techo
	poligono(nombre, pts, y1, techo)
	var area := 0.0
	for i in range(n):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	for i in range(n):
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[(i + 1) % n]
		var e := b - a
		if e.length_squared() < 1e-6:
			continue
		var normal := Vector2(e.y, -e.x) if area > 0.0 else Vector2(-e.y, e.x)
		cara(nombre, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), color, Vector3(normal.x, 0.0, normal.y))


func tronco(nombre: String, centro_base: Vector3, base: Vector2, tope: Vector2, alto: float,
		desplaz_tope: Vector2, colores: Array, color_techo: Color) -> void:
	## Tronco de pirámide (cabina de un auto). `colores` son los de las caras +X, +Z, -X y -Z.
	var bx := base.x / 2.0
	var bz := base.y / 2.0
	var tx := tope.x / 2.0
	var tz := tope.y / 2.0
	var y1 := centro_base.y + alto
	var b0 := centro_base + Vector3(-bx, 0, -bz)
	var b1 := centro_base + Vector3(bx, 0, -bz)
	var b2 := centro_base + Vector3(bx, 0, bz)
	var b3 := centro_base + Vector3(-bx, 0, bz)
	var cx := centro_base.x + desplaz_tope.x
	var cz := centro_base.z + desplaz_tope.y
	var t0 := Vector3(cx - tx, y1, cz - tz)
	var t1 := Vector3(cx + tx, y1, cz - tz)
	var t2 := Vector3(cx + tx, y1, cz + tz)
	var t3 := Vector3(cx - tx, y1, cz + tz)
	cara(nombre, b1, b2, t2, t1, colores[0], Vector3.RIGHT)     # +X
	cara(nombre, b2, b3, t3, t2, colores[1], Vector3.BACK)      # +Z
	cara(nombre, b3, b0, t0, t3, colores[2], Vector3.LEFT)      # -X
	cara(nombre, b0, b1, t1, t0, colores[3], Vector3.FORWARD)   # -Z
	cara(nombre, t0, t1, t2, t3, color_techo, Vector3.UP)


func prisma(nombre: String, puntos: Array, y0: float, y1: float, color: Color, color_techo: Color = Color(-1, 0, 0)) -> void:
	## Extrusión de un polígono convexo del plano XZ (Vector2 con x, z en metros) entre dos alturas.
	var techo := color if color_techo.r < 0.0 else color_techo
	var c := Vector2.ZERO
	for p in puntos:
		c += p
	c /= puntos.size()
	var centro_top := Vector3(c.x, y1, c.y)
	var n := puntos.size()
	for i in range(n):
		var a: Vector2 = puntos[i]
		var b: Vector2 = puntos[(i + 1) % n]
		var m := (a + b) / 2.0 - c
		var hacia := Vector3(m.x, 0.0, m.y)
		cara(nombre, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), color, hacia)
		triangulo(nombre, centro_top, Vector3(a.x, y1, a.y), Vector3(b.x, y1, b.y), techo, Vector3.UP)


func cilindro(nombre: String, base: Vector3, radio: float, alto: float, color: Color, seg: int = 10,
		eje: Vector3 = Vector3.UP, color_tapa: Color = Color(-1, 0, 0)) -> void:
	## Cilindro cuyo extremo inferior está en `base` y que se extiende `alto` a lo largo de `eje`.
	var tapa := color if color_tapa.r < 0.0 else color_tapa
	eje = eje.normalized()
	var u := eje.cross(Vector3.RIGHT if absf(eje.x) < 0.9 else Vector3.UP).normalized()
	var v := eje.cross(u).normalized()
	var arriba := base + eje * alto
	for i in range(seg):
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var r0 := u * cos(a0) + v * sin(a0)
		var r1 := u * cos(a1) + v * sin(a1)
		var hacia := (r0 + r1).normalized()
		cara(nombre, base + r0 * radio, base + r1 * radio, arriba + r1 * radio, arriba + r0 * radio, color, hacia)
		triangulo(nombre, arriba, arriba + r0 * radio, arriba + r1 * radio, tapa, eje)
		triangulo(nombre, base, base + r0 * radio, base + r1 * radio, tapa, -eje)


func esfera(nombre: String, centro: Vector3, radio: float, color: Color, seg: int = 8, anillos: int = 5) -> void:
	for j in range(anillos):
		var f0 := PI * j / anillos
		var f1 := PI * (j + 1) / anillos
		for i in range(seg):
			var a0 := TAU * i / seg
			var a1 := TAU * (i + 1) / seg
			var p00 := centro + radio * Vector3(sin(f0) * cos(a0), cos(f0), sin(f0) * sin(a0))
			var p10 := centro + radio * Vector3(sin(f0) * cos(a1), cos(f0), sin(f0) * sin(a1))
			var p11 := centro + radio * Vector3(sin(f1) * cos(a1), cos(f1), sin(f1) * sin(a1))
			var p01 := centro + radio * Vector3(sin(f1) * cos(a0), cos(f1), sin(f1) * sin(a0))
			var hacia := ((p00 + p10 + p11 + p01) / 4.0 - centro)
			if j == 0:
				triangulo(nombre, p00, p11, p01, color, hacia)
			elif j == anillos - 1:
				triangulo(nombre, p00, p10, p01, color, hacia)
			else:
				cara(nombre, p00, p10, p11, p01, color, hacia)


# --------------------------------------------------
# Resultado
# --------------------------------------------------
func malla() -> ArrayMesh:
	var m := ArrayMesh.new()
	for nombre in _st:
		var s: SurfaceTool = _st[nombre]
		if _mat.has(nombre):
			s.set_material(_mat[nombre])
		s.commit(m)
	return m
