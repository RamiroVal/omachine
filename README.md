# Project-Game-Omarchy

Modo consola para Omarchy 4 (Quattro): una interfaz full-screen de **biblioteca
de juegos instalados** navegable con mando — al estilo Big Picture / SteamOS —
pero dibujada con la estetica de Omarchy, porque es un plugin mas de QuickShell.

## Que hay dentro

```
Project-Game-Omarchy/
├── install.sh            Instala/enlaza el plugin y lo habilita en la barra
├── plugin/               El plugin de QuickShell (id: rami.game-mode)
│   ├── manifest.json     Contrato de la shell: service + overlay + bar-widget
│   ├── Service.qml       Cerebro: dueno del daemon del mando, de la biblioteca
│   │                     y de los lanzamientos
│   ├── GameMode.qml      La interfaz full-screen (el overlay)
│   ├── BarWidget.qml     Boton de la barra para entrar/salir
│   └── bin/
│       ├── omarchy-game-moded          Daemon evdev (Python stdlib)
│       ├── omarchy-library             Escanea juegos instalados (un JSON)
│       └── omarchy-game-mode-config    Lee/escribe ajustes del modo consola
├── gamescope/            Capa de renderizado de juegos (opcional, ver abajo)
│   └── omarchy-gamescope  Envuelve un juego en gamescope (FSR, FPS, etc.)
└── hypr/
    └── game-mode.lua     Snippet opcional: workspace gaming + atajo de teclado
```

## Como funciona

Son tres capas, como en SteamOS:

1. **La UI ("modo consola")** es un overlay de QuickShell. Muestra **solo
   juegos instalados** en tu equipo, escaneando las fuentes reales:
   - **Steam**: `libraryfolders.vdf` + `appmanifest_*.acf` (multi-libreria).
     Lanzar con `steam -applaunch <appid>`. Portadas de `librarycache/`.
   - **Epic** (via Heroic): `legendaryConfig/legendary/installed.json`.
     Lanzar con el `legendary` de Heroic (`LEGENDARY_CONFIG_PATH`), pasando
     `--wine` / `--wine-prefix` del `GamesConfig/` para respetar el prefix.
   - **GOG** (via Heroic): `gog_store/installed.json`, lanzando con `gogdl`
     y su `--auth-config-path`.
   - **Sideload**: `sideload_apps/*.json` (ejecutable directo).
   - **Amazon** (via Heroic): `nile_store/installed.json`, lanzando con `nile`.
2. **Gamescope** puede envolver cada juego. `omarchy-gamescope` detecta tu
   resolucion con `hyprctl` y lanza el comando dentro de gamescope full-screen.
   Por defecto los juegos se lanzan **directo** (sin gamescope); los ajustes
   de Pantalla guardan resolucion/refresco listos para cuando quieras envolver.
3. **Hyprland** se queda como compositor del desktop; `hypr/game-mode.lua`
   muestra como mandar los juegos a un workspace dedicado y abrirlos a
   pantalla completa (revisa la sintaxis vigente en la wiki de Hyprland antes
   de activarla, cambia seguido).

El escaneo (`omarchy-library`) corre al abrir el modo consola y cada 30s, asi
instalar o desinstalar un juego se refleja solo. Los escaneos respetan que
fuentes estan activadas (Ajustes > Fuentes).

## Controles

| Entrada | Biblioteca | Detalle | Ajustes |
|---|---|---|---|
| D-Pad / stick izq | mover foco en la rejilla | — | seccion / fila |
| A (south) | lanzar juego · entrar en Ajustes | lanzar | entrar · activar fila |
| B (east) | cerrar | volver | volver un nivel |
| Y (north) | abrir detalle | volver | volver un nivel |
| LB / RB | cambiar pestaña (fuente) | — | cambiar seccion |
| RT | alternar orden A-Z / Z-A | — | — |
| Start | abrir Ajustes | volver | volver |
| PS / Xbox / Steam | abrir y cerrar el modo consola | | |

Tambien funciona con teclado: flechas, Enter, Tab (pestañas), Y (detalle),
S (ajustes), Esc (cerrar).

## Ajustes (pantalla de ajustes del modo consola)

- **Pantalla**: modo ventana, resolucion y refresco. Se persisten para usarse
  con gamescope.
- **Fuentes**: activa/desactiva cada fuente escaneada (Steam, Epic, GOG,
  Sideload, Amazon). Persiste y reescanea al cambiar.
- **Energia**: bloquear, suspender, apagar o reiniciar (con confirmacion).
- **Mando**: dispositivo concreto (o "Automatico") y boton de invocacion
  (mode / select / start).
- **Acerca de**: versiones de los componentes.

Los ajustes se guardan en `~/.config/omarchy/extensions/game-mode.json`
(fuentes, recientes, pantalla) y en la entrada del widget en `shell.json`
(dispositivo y boton de invocacion del mando).

## Instalar

```bash
cd ~/Datos/Documents/Programacion/Project-Game-Omarchy
./install.sh
```

Eso enlaza `plugin/` en `~/.config/omarchy/plugins/rami.game-mode/` (edicion
en vivo), instala `omarchy-gamescope` en `~/.local/bin`, y habilita el widget
en la barra. Para una copia real en vez de symlink: `./install.sh --copy`.

Si editas QML, la shell no recarga sola los entry points; corre:

```bash
omarchy-shell shell rescanPlugins
```

Entrar al modo consola:

- Icono de mando en la barra (brilla cuando hay un mando conectado), o
- `omarchy-shell shell toggle rami.game-mode`, o
- El boton PS/Xbox/Steam del mando.

## Estados del mando

- **Pasivo**: el daemon lee el mando y nada mas; todo lo demas lo ve igual.
- **Capturando**: al abrir el modo consola se hace `EVIOCGRAB`, asi el boton
  de invocacion no se filtra a la ventana con foco. Al lanzar un juego se
  suelta (y al cerrar el modo consola), porque el grab es device-wide y un
  juego que lee evdev veria un mando mudo. El kernel suelta el grab solo si
  el proceso muere.

El daemon y los helpers son Python stdlib puro: no hay instalacion de
dependencias. `legendary`, `gogdl` y `nile` se toman de los binarios que ya
incluye Heroic en `/opt/Heroic/resources/.../build/bin/x64/linux/`.

## Sobre gamescope-session y steam-session (tu duda)

Ambos son para una **sesion de login entera** de modo consola — arrancar el
PC directamente a la interfaz tipo consola en vez de al desktop. Es lo que
distingue "modo consola dentro del desktop" (lo que hace este proyecto) de
"consola como sesion" (SteamOS / Bazzite). No estan en los repos oficiales de
pacman: son paquetes de **AUR**.

| Paquete (AUR) | Que es |
|---|---|
| `gamescope-session-git` | Los archivos comunes de sesion del proyecto OpenGamingCollective/ChimeraOS: la sesion Wayland (`.desktop` en `/usr/share/wayland-sessions`), un servicio systemd por instancia, y el selector `gamescope-session-plus` |
| `gamescope-session-steam-git` | Construye sobre el anterior: una sesion de gamescope que arranca Steam en Big Picture. Depende de `gamescope-session-git` |
| `steam-session` | Version mas ligera del mismo concepto (sesion que lanza Steam BP sobre gamescope). Tambien AUR |

`steam-session` ademas esta en el repositorio de colabora/valve para
distribuciones con flatpak (Fedora/Nobara lo usan); en Arch se instala del
AUR. `gamescope` (el micro-compositor en si) SI esta en pacman `[extra]`.

Para usarlos necesitas un display manager (SDDM) con autologin, o entrar por
TTY. Con Omarchy (uwsm) lo natural es una segunda sesion UWSM. Ese es el
paso 3 de la arquitectura — puedes empezar con la UI dentro del desktop y
dejarlo para despues; el proyecto funciona sin ellos.

## Siguiente paso natural

- Que los ajustes de Pantalla se apliquen de verdad envolviendo con
  `omarchy-gamescope` (resolucion, FSR, limite de FPS) cuando el juego lo
  pida.
- Un "modo gaming" que apague blur/animaciones de Hyprland y mande los juegos
  a un workspace dedicado (`hypr/game-mode.lua` es el germen).
- La sesion consola real con gamescope-session para arrancar directo.
