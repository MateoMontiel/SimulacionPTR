extends SceneTree
## Costo de la simulación de la red por cuadro (sin dibujar).
##   godot --headless --path . --script res://tests/medir_red.gd -- [ejemplo] [caudal]
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	Ajustes.cargar()
	var nombre: String = args[0] if args.size() > 0 else "cuadricula"
	var red := RedModelo.new()
	red.ejemplo(nombre)
	var geo := RedGeometria.new()
	geo.construir(red)
	var sim := SimulacionRed.new()
	root.add_child(sim)
	sim.caudal = float(args[1]) if args.size() > 1 else 6.0
	sim.iniciar(geo)
	for i in range(60 * 60):
		sim.paso()
	var t0 := Time.get_ticks_usec()
	var n := 0
	var max_us := 0
	var veh := 0
	for i in range(60 * 60):
		var a := Time.get_ticks_usec()
		sim.paso()
		max_us = maxi(max_us, Time.get_ticks_usec() - a)
		veh += sim.vehiculos.size()
		n += 1
	var medio := float(Time.get_ticks_usec() - t0) / n
	print("[%s] %.0f µs por paso (máx %d µs) con %.0f vehículos de media  -> %.1f%% de un cuadro a 60 fps" % [nombre, medio, max_us, float(veh) / n, medio / 16667.0 * 100.0])
	quit()
