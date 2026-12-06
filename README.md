# Simulador de Tráfico 3D (Godot 4.7)

Simulación 3D de una intersección con semáforo. La lógica de tránsito es la de la versión original
(modelo IDM, cambio de carril, giros, peatones, ambulancias con prioridad, choques, estadísticas y
reportes); lo que cambia respecto de la versión 2D es la representación: ahora es un mundo 3D con
modelos, luces y sombras reales, y cuatro cámaras.

> La versión 2D anterior sigue en el historial de git (commit `916afb0`).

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
| `V` | cambiar de cámara (`1` a `4` para elegirla) |
| `Tab` | seguir al siguiente vehículo |
| `F` | centrar la cámara |

### Mouse

| Acción | Efecto |
|---|---|
| Rueda | zoom |
| Botón derecho + arrastrar | girar la cámara |
| Botón central (o `Mayús` + derecho) + arrastrar | mover la cámara |
| Clic sobre un vehículo | seguirlo |

### Cámaras

1. **Orbital**: gira alrededor de la intersección.
2. **Cenital**: vista desde arriba, como en la versión 2D.
3. **Siguiendo**: persigue al vehículo elegido (un anillo amarillo lo marca).
4. **Conductor**: primera persona, desde el asiento. Con el botón derecho se mira alrededor.

También se pueden cambiar desde el panel de controles.

## Armar la intersección

En el menú, **ARMAR LA INTERSECCIÓN** abre un panel a la izquierda; la vista 3D queda a la derecha y se
actualiza en vivo (se puede girar y acercar la cámara mientras se edita). Se elige:

- **Carriles por sentido** de cada calle (de 1 a 4), por separado para la horizontal (E-O) y la vertical (N-S).
- **Brazos** que existen (Norte, Oeste, Este, Sur): con cuatro es una cruz; con tres, una "T" (mínimo 3).
  En el brazo terminal de una "T" no se puede seguir recto: los vehículos giran obligatoriamente y las
  flechas del pavimento reparten los carriles entre las dos vueltas.
- **Caudal** que entra por cada brazo (0 a 200 %); con 0 % no entra nadie por ahí.
- **Giros**: activarlos y la probabilidad de girar a la derecha o a la izquierda.
- **Semáforo**: segundos de verde de cada calle por separado.

`Restablecer` vuelve a la cruz 2×2, `Guardar` escribe el bloque `interseccion` de `config.json` (así
arranca la próxima vez) y `Listo` (o `Esc`) vuelve al menú. Los botones ESTRECHA y ANCHA son atajos a la
cruz 2×2 y 3×3. El editor sólo se usa antes de iniciar; durante la simulación el HUD mantiene los controles
rápidos (el botón de semáforo mueve el verde de las dos calles a la vez).

## Dibujar una red de calles (modo aparte)

El botón **DIBUJAR UNA RED DE CALLES** del menú abre `res://red.tscn`, un modo independiente del de la
intersección única. Se dibuja sobre el plano de la ciudad (300 × 210 m) con nodos y tramos rectos; una curva
se arma con nodos intermedios.

| Herramienta | Qué hace |
|---|---|
| **Calle** `C` | Clic para empezar y un clic por cada punto siguiente; clic derecho o `Esc` termina. Al cruzar otra calle (o hacer clic sobre una) se crea sola una intersección. |
| **Mover** `M` | Arrastrar un nodo. |
| **Elegir** `S` | Clic en un tramo (carriles de 1 a 4 por sentido, límite de velocidad) o en un nodo (verde del semáforo; en un extremo, el caudal de entrada en %; en una intersección, si las fases son "calles opuestas juntas" o "un brazo por vez"). |
| **Borrar** `B` | Clic en un tramo o en un nodo. |
| **Curva** `U` | Tres clics: inicio, punto de control y fin. Se genera una curva suave partida en tramos de ~30 m (nodos de curva), que después se editan como cualquier calle. |

`Ctrl+Z` deshace, `G` activa o desactiva la grilla de 5 m, `Supr` borra lo elegido, `H` oculta el panel.
Colores de los nodos: azul = extremo (por ahí entran y salen vehículos), naranja = intersección con semáforo,
blanco = curva o empalme. Los avisos (calle demasiado corta, ángulo demasiado cerrado, red sin extremos o
desconectada) aparecen abajo. Hay ejemplos (cruz, T, cuadrícula 3×2, curva), y `Guardar` / `Cargar` usan
`redes/red.json` dentro del proyecto.

**SIMULAR** (o `Enter`) construye los carriles y conectores de cada intersección, arma los semáforos
(fases por pares de brazos opuestos, amarillo y todo-rojo) y suelta vehículos desde cada extremo
(`veh/min por entrada`, multiplicado por el caudal en % de cada extremo) que eligen un destino al azar y
recorren la ruta más corta. Conducen con IDM, respetan semáforos, ceden en los giros a la izquierda, no
bloquean la intersección y cambian de carril para tomar la salida que quieren.

En la simulación de la red también están:

- **Peatones**: cada intersección con semáforo tiene una senda por brazo. Esperan en la vereda hasta que su
  calle tiene rojo, queda tiempo suficiente y no hay vehículos pasando por la senda; los vehículos que giran
  hacia esa calle esperan a que termine de cruzar. Se ajusta la cantidad por senda y por minuto.
- **Ambulancias**: aparecen cada ~45 s con sirena. Piden verde en la intersección que van a cruzar (con un
  tope de tiempo para no dejar sin verde a las demás calles), los vehículos de su carril se apartan hacia la
  derecha y ella rebasa por la izquierda.
- **Choques**: dos vehículos chocan si sus cajas se superponen. Las causas son un conductor distraído (más
  probable con lluvia), cruzar en rojo y girar a la izquierda sin esperar el hueco. Los chocados quedan
  detenidos con balizas y humo hasta que llega la grúa (~14 s). Cada causa se cuenta aparte.
- **Estadísticas y reportes**: gráficos (`G`, con `<` `>` para cambiar) y exportación a CSV / JSON (`E`) en
  la carpeta `reportes/` con el prefijo `red_`; el resumen incluye choques por causa y salidas por extremo.
  Se pueden prender y apagar peatones, ambulancias y choques (`P` para los peatones).

Los modelos nuevos están en `scripts/red/`: `red_modelo.gd` (datos y validaciones), `red_geometria.gd`
(esquinas, carriles, conectores, fases), `red_sim.gd` (simulación en unidades SI), `mundo_red.gd` y
`semaforos_red.gd` (3D), `peaton_red.gd` y `gestor_peatones_red.gd`, `choques_red.gd`, `estadisticas_red.gd`,
`red_editor.gd` y `red_ui.gd` (edición e interfaz), `red_main.gd` (escena).

## Qué hay en el mundo 3D

- Calles con textura y marcas viales (sendas, líneas de parada, divisiones de carril, flechas de giro).
- Cuadras con edificios de distintas alturas, azoteas con equipos, un parque con estanque y árboles.
- Vehículos modelados por tipo (auto, camión, colectivo, ambulancia) con luces de freno, intermitentes
  y faros; la ambulancia tiene balizas y una onda de sirena.
- Peatones que caminan por las sendas, semáforos con cabezales orientados al tránsito.
- Sol con sombras. De noche hay luna, farolas, faros de los vehículos y ventanas encendidas.
- Con lluvia: cielo cubierto, niebla, gotas, asfalto mojado con reflejos, charcos y salpicaduras.

## Configuración

Todos los parámetros están en `config.json` (la intersección, en el bloque `interseccion`:
`carriles_h`, `carriles_v`, `brazos`, `flujo` y `verde_h_s` / `verde_v_s`; con 0 se usa lo que dicen
`tipo_avenida` y `duracion_semaforo_s`). Si falta el archivo o una clave tiene un tipo inválido,
se usa el valor por defecto y se avisa por la consola. La escala del mundo 3D sale de
`escala_px_por_metro` (15 px = 1 m): un auto mide unos 3,5 m y un carril 4 m.

## Estructura

```
main.tscn / scripts/main.gd   escena principal: arma todo, teclado y mouse
scripts/ajustes.gd            configuración global (lee config.json)
scripts/entorno.gd            geometría de la intersección (carriles por calle, brazos, giros posibles, sendas)
scripts/vista3d.gd            conversión de coordenadas lógicas (px, plano) al mundo 3D (metros)
scripts/simulacion.gd         estado y reglas de la simulación (se prueba sin ventana)
scripts/vehiculo.gd           conducción (IDM, cambio de carril, giros, ambulancia, choques) y su nodo 3D
scripts/peaton.gd, gestor_peatones.gd, semaforo.gd, choques.gd, estadisticas.gd   lógica
--- 3D ---
scripts/constructor3d.gd      arma mallas con cajas, troncos, cilindros y esferas (color por vértice)
scripts/modelos_vehiculo.gd   modelos de los vehículos
scripts/mundo.gd              calles, veredas, edificios, parque, farolas, charcos
scripts/semaforos_vista.gd    semáforos 3D
scripts/efectos.gd            salpicaduras y humo (MultiMesh)
scripts/ambiente.gd           cielo, sol, niebla y lluvia (día / noche / lluvia)
scripts/camara_rig.gd         las cuatro cámaras
--- Interfaz 2D encima del 3D ---
scripts/hud.gd, grafico.gd, menu.gd, editor_interseccion.gd
```

La lógica trabaja en el plano con coordenadas en píxeles (igual que antes) y se traduce al mundo 3D
sólo al dibujar; por eso las pruebas de la lógica no necesitan ventana.

## Pruebas

Se ejecutan sin ventana (reemplazar `godot` por la ruta del ejecutable, preferentemente la versión
`_console`):

```
godot --headless --path . --script res://tests/test_logica.gd     # 17 pruebas de la lógica
godot --headless --path . --script res://tests/test_ui.gd         # menú, botones, teclas, cámaras, exportación
godot --headless --path . --script res://tests/test_red.gd        # red: modelo, geometría, conectores, fases
godot --headless --path . --script res://tests/test_red_editor.gd # editor con clics proyectados y simulación
godot --headless --path . --script res://tests/test_red_sim.gd -- cruz 120 6   # ejemplo, segundos, veh/min
godot --headless --path . --script res://tests/test_red_eventos.gd -- cruz 240 11   # peatones, ambulancias, choques (ejemplo, s, semilla)
godot --headless --path . --script res://tests/medir_red.gd -- cuadricula 6   # costo de la simulación por cuadro
godot --headless --path . --script res://tests/diag.gd -- estrecha seco 11 18000 24
```

El último imprime un diagnóstico de 5 minutos simulados (flujo, giros, choques, esperas) para
`<avenida> <clima> <semilla> <cuadros> <autos>`. La avenida es `estrecha`, `ancha` o `HxV[:brazos]`
(por ejemplo `2x3:OEN` = 2 carriles en la horizontal, 3 en la vertical y sin brazo sur).

### Rendimiento

```
godot --path . --script res://tests/medir_fps.gd -- <avenida> <clima> <noche 0|1> <autos> <segundos> [variantes]
```

Mide los cuadros por segundo sin límite de sincronización vertical. Las variantes (`sin_sombras`,
`sin_msaa`, `sin_focos`, `sin_glow`, `sin_niebla`, `sin_sim`) apagan de a una las partes costosas
para ver cuál limita. En una GPU integrada AMD: ~78 FPS de día y ~58 de noche con la cruz 2×2. Las
intersecciones muy anchas con mucho tránsito pesan más (4×4, lluvia, noche, 40 autos: ~24 FPS).

Si en otra computadora anda lento, bajar la calidad en `project.godot`
(`anti_aliasing/quality/msaa_3d`, `lights_and_shadows/directional_shadow/size`) o apagar las sombras.

## Modo captura

Para generar imágenes sin usar la interfaz:

```
godot --path . -- --captura=ruta.png --cuadros=1800 --clima=lluvia --noche --camara=seguir --vehiculo=3
```

Opciones: `--captura= --cuadros= --clima= --avenida= --noche --semilla= --hud=0|1|2 --grafico=0..3
--autos= --menu --editor --camara=orbital|cenital|seguir|conductor --vehiculo= --yaw= --pitch= --dist=
--foco=x,z --lh= --lv= (carriles 1-4) --brazos=ONES (letras de los brazos que existen) --flujo=O,E,N,S
--verde=h,v`. Ejemplo de una "T": `--brazos=OEN`.

## Reportes

Se guardan en la carpeta `reportes/` del proyecto (si se ejecuta desde el editor) o en la carpeta de
datos de usuario (si está exportado). Se generan al presionar `E`, al reiniciar, al volver al menú y
al cerrar, siempre que la simulación haya durado al menos 10 s.
