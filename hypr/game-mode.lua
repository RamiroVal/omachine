-- game-mode.lua -- piezas opcionales de Hyprland para el modo consola.
--
-- Este archivo NO se carga solo: para activarlo anade al final de tu
-- ~/.config/hypr/hyprland.lua:
--
--     require("game-mode")
--
-- (con game-mode.lua copiado a ~/.config/hypr/). Asi queda fuera de
-- caminos tocados por `omarchy refresh hyprland` que no es tuyo.
--
-- El proposito: cuando el modo consola lanza un juego, conviene que el juego
-- abra en su propio workspace, a pantalla completa y sin la barra encima.
-- Tambien ofrece un atajo para entrar al modo consola desde el mando/teclado
-- sin tocar la barra.

-- Manda los juegos lanzados (comandos que mencionan gamescope o steam) al
-- workspace gaming y los abre a pantalla completa. Solo actua mientras la
-- etiqueta del workspace lo reclama.
-- o.window("class:^(gamescope|steam)$", { workspace = "10:gaming", fullscreen = true })

-- Atajo de teclado para abrir el modo consola via la IPC de la shell.
-- o.bind("SUPER + G", "Game mode", "omarchy-shell shell toggle rami.game-mode")

-- Anima la entrada/salida del workspace gaming como un cambio de "modo".
-- (consulta `hyprctl getoption animations:enabled` antes de depender de esto)
