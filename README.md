# Simulador de Tráfico (Godot 4.7)

Versión en Godot de la simulación de la intersección con semáforo. Es una reescritura en GDScript
de la versión pygame: la lógica de tránsito es la misma (modelo IDM, cambio de carril, giros,
peatones, ambulancias, choques, estadísticas y reportes) y la vista está mejorada.

## Cómo abrirla

Abrir esta carpeta con Godot 4.7 y ejecutar (`F5`). La escena principal es `main.tscn`.

## Controles

| Tecla | Acción |
|---|---|
| `Espacio` | pausar / reanudar |
| `H` | HUD completo → solo estadísticas → sin HUD |
| `G` | mostrar / ocultar gráficos |
| `E` | exportar reporte (CSV + JSON) |
| `C` | provocar un choque (distrae al conductor más expuesto) |
| `A` | llamar una ambulancia |
| `N` | modo noche |
| `R` | reiniciar |
| `Esc` | volver al menú |
| Rueda del mouse | zoom |
| Botón derecho o central | mover la cámara |
| `F` | centrar la cámara |

También se pueden hacer con los botones del panel de controles.

## Qué se ve distinto respecto de la versión pygame

- Cuadras con edificios con volumen y sombras, un parque, veredas, farolas y flechas pintadas.
- Vehículos con carrocería propia por tipo (auto, camión, colectivo, ambulancia).
- Día, noche y lluvia: de noche hay farolas, faros y luz en los semáforos; con lluvia, asfalto
  mojado con charcos, gotas y salpicaduras.
- Cámara con zoom y desplazamiento.
- Movimiento interpolado (la simulación corre a 60 Hz y se dibuja a la frecuencia del monitor).
- HUD armado con nodos de Godot, con avisos que aparecen y se desvanecen.

## Configuración

Todos los parámetros están en `config.json` (igual que en la versión Python). Si falta el archivo o
una clave tiene un tipo inválido, se usa el valor por defecto y se avisa por la consola.

## Estructura

```
main.tscn / scripts/main.gd   escena principal: cámara, ambiente, teclado, conexión de todo
scripts/ajustes.gd            configuración global (lee config.json)
scripts/entorno.gd            geometría de la intersección (carriles, líneas de parada, sendas)
scripts/simulacion.gd         estado y reglas de la simulación (se prueba sin ventana)
scripts/vehiculo.gd           conducción (IDM, cambio de carril, giros, ambulancia, choques) y dibujo
scripts/peaton.gd             peatones                scripts/gestor_peatones.gd
scripts/semaforo.gd           semáforo                scripts/semaforos_vista.gd (dibujo)
scripts/choques.gd            detección de choques
scripts/estadisticas.gd       estadísticas y exportación CSV/JSON
scripts/mundo.gd              fondo estático (calles, cuadras, parque, farolas)
scripts/efectos.gd            salpicaduras y humo
scripts/hud.gd, grafico.gd, menu.gd   interfaz
```

## Pruebas

Se ejecutan sin ventana (reemplazar `godot` por la ruta del ejecutable, preferentemente la versión
`_console`):

```
godot --headless --path . --script res://tests/test_logica.gd     # 13 pruebas de la lógica
godot --headless --path . --script res://tests/test_ui.gd         # menú, botones, teclas, exportación
godot --headless --path . --script res://tests/diag.gd -- estrecha seco 11 18000 24
```

El último imprime un diagnóstico de 5 minutos simulados (flujo, giros, choques, esperas) para
`<avenida> <clima> <semilla> <cuadros> <autos>`.

## Modo captura

Para generar imágenes sin usar la interfaz:

```
godot --path . -- --captura=ruta.png --cuadros=1800 --clima=lluvia --noche --avenida=ancha --zoom=1.5
```

Opciones: `--captura= --cuadros= --clima= --avenida= --noche --semilla= --hud=0|1|2 --grafico=0..3
--zoom= --foco=x,y --autos= --menu`.

## Reportes

Se guardan en la carpeta `reportes/` del proyecto (si se ejecuta desde el editor) o en la carpeta de
datos de usuario (si está exportado). Se generan al presionar `E`, al reiniciar, al volver al menú y
al cerrar, siempre que la simulación haya durado al menos 10 s.
