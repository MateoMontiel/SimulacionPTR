extends SceneTree
## Prueba del editor de red: dibuja con "clics" reales (proyectados desde la cámara cenital) y comprueba el modelo.
##   godot --headless --path . --script res://tests/test_red_editor.gd

var fallos := 0
var comprobaciones := 0


func ok(cond: bool, texto: String) -> void:
	comprobaciones += 1
	if not cond:
		fallos += 1
		print("  FALLO: ", texto)


func _initialize() -> void:
	call_deferred("_correr")


func _pantalla(m: Node3D, p: Vector2) -> Vector2:
	return m.rig.camara.unproject_position(Vector3(p.x, 0.0, p.y))


func _correr() -> void:
	var escena: Node3D = load("res://red.tscn").instantiate()
	root.add_child(escena)
	for i in range(4):
		await process_frame
	escena.rig.camara.global_transform = escena.rig._objetivo_transform()
	var ed: EditorRed = escena.editor
	var red: RedModelo = escena.red
	await process_frame

	print("-- carga inicial")
	ok(ed != null and escena.ui != null, "editor e interfaz creados")
	ok(red.tramos.size() == 4, "ejemplo cruz inicial: 4 tramos (hay %d)" % red.tramos.size())

	print("-- dibujar desde cero")
	escena._cargar_ejemplo("vacio")
	ok(red.vacia(), "red vacía")
	ed.cambiar_herramienta(EditorRed.Herramienta.CALLE)
	ed.clic(_pantalla(escena, Vector2(-100, 0)))
	ok(ed._inicio != -1, "primer clic crea nodo de inicio")
	ed.mover_mouse(_pantalla(escena, Vector2(0, 0)))
	ok(ed._hover_valido, "vista previa válida")
	ed.clic(_pantalla(escena, Vector2(0, 0)))
	ok(red.tramos.size() == 1, "un tramo creado (%d)" % red.tramos.size())
	ed.clic(_pantalla(escena, Vector2(100, 0)))
	ok(red.tramos.size() == 2 and red.nodos.size() == 3, "cadena: 2 tramos 3 nodos (%d, %d)" % [red.tramos.size(), red.nodos.size()])
	ed.clic_derecho()
	ok(ed._inicio == -1, "clic derecho termina la cadena")

	print("-- cruce automático")
	ed.clic(_pantalla(escena, Vector2(0, -80)))
	ed.clic(_pantalla(escena, Vector2(0, 80)))
	ed.clic_derecho()
	ok(red.nodos.size() == 5, "cruce con la calle existente: 5 nodos (%d)" % red.nodos.size())
	var centro := red.nodo_cercano(Vector2(0, 0), 1.0)
	ok(centro != -1 and red.grado(centro) == 4, "el centro es una intersección de 4 brazos")
	ok(red.problemas().is_empty(), "la red dibujada no tiene problemas: %s" % str(red.problemas()))

	print("-- validaciones")
	ed.clic(_pantalla(escena, Vector2(-100, 0)))
	ed.mover_mouse(_pantalla(escena, Vector2(-95, 5)))
	ok(not ed._hover_valido, "calle demasiado corta no es válida")
	var antes := red.tramos.size()
	ed.clic(_pantalla(escena, Vector2(-95, 5)))
	ok(red.tramos.size() == antes, "no se crea la calle inválida")
	ed.clic_derecho()

	print("-- deshacer")
	var n_antes := red.tramos.size()
	ed.clic(_pantalla(escena, Vector2(-60, 60)))
	ed.clic(_pantalla(escena, Vector2(-60, 100)))
	ed.clic_derecho()
	ok(red.tramos.size() > n_antes, "se dibujó algo más")
	ed.deshacer()
	ok(red.tramos.size() == n_antes, "deshacer vuelve al estado anterior (%d vs %d)" % [red.tramos.size(), n_antes])

	print("-- mover un nodo")
	ed.cambiar_herramienta(EditorRed.Herramienta.MOVER)
	var ext := red.nodo_cercano(Vector2(100, 0), 1.0)
	ed.clic(_pantalla(escena, Vector2(100, 0)))
	ok(ed._arrastrando == ext, "se agarra el nodo")
	ed.mover_mouse(_pantalla(escena, Vector2(100, 40)))
	ed.soltar()
	ok(red.pos(ext).distance_to(Vector2(100, 40)) < 1.0, "el nodo se movió a (100, 40): %s" % str(red.pos(ext)))
	ed.deshacer()
	ok(red.pos(ext).distance_to(Vector2(100, 0)) < 1.0, "deshacer devuelve el nodo")

	print("-- seleccionar y editar propiedades")
	ed.cambiar_herramienta(EditorRed.Herramienta.SELECCIONAR)
	ed.clic(_pantalla(escena, Vector2(50, 0)))
	ok(ed.sel_tipo == "tramo", "se selecciona el tramo")
	var c0: int = red.tramos[ed.sel_id]["carriles"]
	ed.cambiar_carriles(1)
	ok(red.tramos[ed.sel_id]["carriles"] == mini(c0 + 1, 4), "carriles +1")
	ed.cambiar_limite(10.0)
	ok(float(red.tramos[ed.sel_id]["limite"]) == 60.0, "límite 60")
	ed.clic(_pantalla(escena, Vector2(0, 0)))
	ok(ed.sel_tipo == "nodo", "se selecciona el nodo central")
	var v0: float = red.nodos[ed.sel_id]["verde"]
	ed.cambiar_verde(3.0)
	ok(float(red.nodos[ed.sel_id]["verde"]) == v0 + 3.0, "verde +3 s")

	print("-- borrar")
	ed.cambiar_herramienta(EditorRed.Herramienta.BORRAR)
	var tr_antes := red.tramos.size()
	ed.clic(_pantalla(escena, Vector2(0, -40)))
	ok(red.tramos.size() == tr_antes - 1, "se borra un tramo")

	print("-- simular")
	escena._cargar_ejemplo("cruz")
	escena._entrar_sim()
	ok(escena._modo_sim and escena.sim.activa, "modo simulación activo")
	for i in range(900):
		escena.sim.paso()
	ok(escena.sim.vehiculos.size() > 0, "aparecen vehículos (%d)" % escena.sim.vehiculos.size())
	escena._entrar_edicion()
	ok(not escena._modo_sim and not escena.sim.activa and escena.sim.vehiculos.is_empty(), "vuelve a edición y limpia la simulación")
	escena._cargar_ejemplo("vacio")
	escena._entrar_sim()
	ok(not escena._modo_sim, "no se puede simular una red vacía")

	print("-- guardar / cargar")
	escena._cargar_ejemplo("t")
	var n_t := red.tramos.size()
	escena._guardar()
	escena._cargar_ejemplo("vacio")
	ok(escena._cargar(false), "se carga la red guardada")
	ok(red.tramos.size() == n_t, "misma cantidad de tramos tras cargar")
	escena._cargar_ejemplo("cruz")

	print("\n%d comprobaciones, %d fallos" % [comprobaciones, fallos])
	quit(1 if fallos > 0 else 0)
