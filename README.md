<div align="center">

<img src="share/omachine.svg" width="88" alt="">

# Omachine

**Your PC, turned into a console: a full-screen game launcher for [Omarchy](https://omarchy.org).**

[![Tests](https://github.com/RamiroVal/omachine/actions/workflows/tests.yml/badge.svg?branch=main)](https://github.com/RamiroVal/omachine/actions/workflows/tests.yml)

[Install](#install) · [Controls](#controls) · [Console mode](#console-mode) · [Translating](#translating) · [Development](#development)

</div>

Omachine puts the games you have installed from Steam, Epic, GOG and Amazon on one
screen, made for the TV or the desk. It follows Omarchy's theme, takes
the place of its shell while in use, like SteamOS's console mode, and exits when a game
starts, leaving all its memory to the game.

![The home screen, with the games played last](docs/images/home.webp)

- **Every store together.** Steam's games and, through [Heroic](https://heroicgameslauncher.com),
  Epic's, GOG's and Amazon's.
- **Made for the gamepad.** Browse, play and switch apps from the couch. The keyboard works too.
- **Always in your theme.** Dark or light, it changes when Omarchy does.
- **Apps over the game.** Chat, music or a browser, with the volume and brightness at hand.
- **Out of the way.** Written in QML and C++, and the interface closes while you play.
- **Your configuration, untouched.** Leaving brings your desktop back as it was.

## A look around

<p align="center"><img src="preview.gif" width="760" alt="The logo is assembled out of pixels and gives way to the home screen"></p>

<table>
  <tr>
    <td width="50%"><img src="docs/images/library.webp" alt="The library"></td>
    <td width="50%"><img src="docs/images/options.webp" alt="The options of a game"></td>
  </tr>
  <tr>
    <td align="center"><b>Library</b><br>All your games, with a jump by letter</td>
    <td align="center"><b>Game options</b><br>Its settings, its store page and its folder</td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/launching.webp" alt="A game opening"></td>
    <td width="50%"><img src="docs/images/light.webp" alt="The home screen with a light theme"></td>
  </tr>
  <tr>
    <td align="center"><b>Opening a game</b><br>Its own artwork until it is ready</td>
    <td align="center"><b>Light themes</b><br>Here, Omarchy's Catppuccin Latte</td>
  </tr>
</table>

The tools open over the game with **View + Menu** (⧉ + ≡), or **Super + S** on the keyboard:
volume, brightness, microphone, music, screenshots and your apps.

![The tools panel](docs/images/tools.webp)

## Install

```bash
omarchy plugin add https://github.com/RamiroVal/omachine.git --enable
```

Enabling it builds the launcher in `~/.local/share/omachine` and starts the
gamepad service; a notification tells when it is ready. If the build fails, its log
is in `~/.cache/omachine/install.log`. What it needs to build comes with Omarchy;
if something is missing:

```bash
omarchy-pkg-add base-devel cmake jq libpulse qt6-base
```

To update it:

```bash
omarchy plugin update ramiroval.omachine
```

When there is a new version, Omachine shows what it brings on opening, and updates only if
you choose to. To know, it asks GitHub for the latest one at most once a day, without
sending anything about you or your games. Turn it off under Menu > Tell about new versions.

[Releases](https://github.com/RamiroVal/omachine/releases) says what each version changes.

To uninstall it, in this order:

```bash
omarchy plugin remove ramiroval.omachine
~/.local/share/omachine/install.sh --remove
```

Your settings stay in `~/.config/omachine`. Disabling the plugin only stops its
updates.

To change the gamepad service, use `systemctl --user edit omachine-pad`. If its file in
`~/.config/systemd/user` is edited instead, updating and uninstalling leave it alone:
updates stop until it is moved away.

Open it from the app launcher or with `omachine`, which also closes it when it
is already open.

## Controls

| Action | Gamepad | Keyboard |
|---|---|---|
| Move | D-pad or stick | Arrows |
| Play / select | A | Enter, Space |
| Back | B | Esc |
| Exit to the desktop | Xbox or PS button | Super + Esc, or Esc at home |
| Game options | X | X |
| Menu | Menu (≡) | M |
| Switch section | LB / RB | Tab |
| Jump by letter, or by page | LT / RT | Page Up / Page Down |
| Search, sort and filter the library | Y | F |
| Tools | View + Menu (⧉ + ≡) | Super + S |
| Screenshot | View + RB (⧉ + RB) | Print |
| Search in the tools | Left from the first app, then A | Left from the first app, then Enter |

The Xbox (or PS) button opens Omachine from the desktop and closes it when it
is open. With something full screen it does nothing: in a game, it is Steam's.

The buttons in this table are Xbox's. On screen you see your gamepad's own, and with
several connected, those of the last one used. Without a gamepad, you see the keys.

It starts with its logo being assembled out of pixels, in a different way each time;
any button skips it. It isn't shown when returning from a game or with Omarchy's
animations off. When leaving, the logo comes apart once the desktop is ready.

Moving around, choosing and going back make short sounds, unless turned off under
Menu > Sounds.

It speaks Omarchy's language, or the system's (`LANG`) without one, and follows it
live. Menu > Language picks another. For now there are English and Spanish; with any
other language it is in English.

Home shows the games played last, as many as fit and at least 12, and "See all" when
there are more; the library has them all.

### Managing Steam's games (experimental)

> [!WARNING]
> This is experimental: use it at your own risk, and back up the saved games you care
> about first. Omachine is not affiliated with Steam or Valve.

Omachine can also install, update and uninstall Steam's games, and change their version
of Proton. It is off until you choose Menu > Stores > Steam > Manage, because Steam has
no official way to do it: a change in Steam can break it at any time. Playing doesn't
depend on it.

With it on, Library adds the Steam games you haven't installed, and Downloads shows
what Steam is downloading. Steam does the work, so it has to be open.

Uninstalling a game also deletes its Proton folder, where many Windows games keep their
saves: the ones that aren't in Steam Cloud are lost. Omachine asks first, and tells what
it knows about the game's Steam Cloud, but that is no guarantee that a save is there.

The top bar shows the CPU and GPU temperature, the RAM in use, the gamepad (with
its battery when wireless), the computer's battery if it has one, and the time. While
Omachine manages Steam, also how full its disks are.

## Gamepads

| Gamepad | Buttons on screen | State |
|---|---|---|
| Xbox, and others in X-input mode | A B X Y | Tested with an Xbox gamepad |
| PlayStation 4 and 5 | ✕ ○ □ △ | Should work, not tested |
| Nintendo Switch Pro | A B X Y, by their letters | Should work, not tested |
| Steam Controller | A B X Y | Uncertain: Steam may keep it for itself while open |
| Any other | A B X Y | Works if Linux reports it as a standard gamepad |

Do you have one that isn't tested, or that doesn't work? With Omachine closed, run:

```bash
omachine --pad-info
```

It shows how the gamepad is identified and what each button does. Send it in a
[gamepad issue](https://github.com/RamiroVal/omachine/issues/new?template=gamepad.yml),
also if everything works: that is how a gamepad gets marked as tested.

To add the buttons of another brand, see [Adding a gamepad](AGENTS.md#adding-a-gamepad).

## How it is built

```
shell/        The interface (QML). shell.qml is the window; Launcher.qml, input
              and screens; Store.qml, games and settings; Theme.qml, the theme
shell/i18n/   The texts, one file per language
shell/gamepads/  The buttons shown for each kind of gamepad, one file per kind
src/          omachine-library, the scanner (C++ and Qt Core): prints the
              installed games as JSON and exits
              omachine-art, which downloads missing artwork once and exits
              omachine-pad, the gamepad service (C++ without Qt): the only one
              always running; in a game it only listens for the Xbox, View and Menu buttons,
              and for RB while View is held
              omachine-sound, the interface sounds, synthesized in memory: runs
              while the launcher or the tools are open
              omachine-stats, the sensors: runs while the launcher is visible
tests/        Tests for the scanner, artwork, gamepad, game runner and console mode
bin/          omachine, which opens or closes the launcher
              omachine-run, which starts a game, waits for it and returns
              omachine-console, which swaps one shell for the other
              omachine-games, which lists, shows and closes the open games
              omachine-screenshot, which saves what is on screen
              omachine-steam, which hides Steam's window
              omachine-update, which asks GitHub for the latest version
              omachine-tools, the tools; omachine-media, the media keys
bin/look      Draws the launcher into an image, without using the screen
hypr/         console.lua, what Hyprland does in console mode
plugin/       What Omarchy loads as a plugin: it only runs install.sh
```

Games come from Steam and, through Heroic, from Epic, GOG and Amazon.
Stores are switched under Menu > Stores and saved in
`~/.config/omachine/config.json`.

Epic, GOG and Amazon rarely provide a logo or large backgrounds. For those games
Omachine asks GOG's public database (gamesdb.gog.com) for the same game on
Steam and downloads its artwork to `~/.cache/omachine/art`. Only the game's
identifier is sent. Turn it off under Menu > Download artwork.

Windows games use the Wine or Proton picked in Heroic, without opening Heroic.
Proton runs inside the Steam runtime it asks for, if installed. When a game
doesn't open, its log is in `~/.cache/omachine/launch.log`.

Omachine doesn't sync the cloud saves of Epic and GOG. If you also play on another
computer, open those games from Heroic. Steam syncs its own.

Steam and Heroic read the gamepad even in the background, so they are closed when
a non-Steam game starts, unless they are downloading or have another game open.
Turn it off under Menu > Close Steam and Heroic while playing.

## Console mode

While Omachine is on screen Omarchy's shell is off (bar, notifications, menu),
and it stays off during the game, when the screen doesn't lock by itself. It
returns when leaving to the desktop, if Omachine fails, and to lock the screen
or suspend. A transient systemd unit, `omachine-console`, watches over it. If it
ever failed to return: `omarchy restart shell`.

Hyprland keeps running underneath with other key bindings (`hypr/console.lua`, in
memory, without touching your configuration):

| Keys | Action |
|---|---|
| Super + S | Tools: apps over the game, in the scratchpad |
| Super + Esc | Back to the desktop |
| Volume, brightness, media, lid | As usual |

Super + W, Super + F, Alt + Tab and Super + arrows also work inside the tools.
Picking an app opens it and lights up its icon, picking it again minimizes it, and
once more brings it back. Y (or Delete, or a right click) closes it, after asking.
A window that was already open on the desktop is brought over, and goes back to its
workspace when leaving.

The controls sit above the apps. On the gamepad, LT / RT change the volume, LB / RB
the brightness, and X mutes; up and down switch rows, and A on a slider lets left
and right move it. Sliders can also be dragged with the mouse.

The volume and brightness indicator is `bin/console/omarchy-osd`, which comes
before Omarchy's in the PATH of these bindings. It opens on a change and closes by
itself.

## When something goes wrong

Omachine writes what it does to the system's journal, which survives a restart.
This collects the last two days, with the versions and the screens:

```bash
omachine --log > omachine.txt
```

If a game from Epic, GOG or Amazon doesn't open, this has what the last one printed:

```bash
omachine --log game > game.txt
```

Nothing is sent anywhere. Your user name, account keys, emails, addresses and disk names are
removed, but read both files before sharing them: no filter knows everything a game may print,
and they have the identifiers of the games you opened. Share these rather than
`~/.cache/omachine/launch.log`, which isn't cleaned.

If the screen ever stops answering, press Ctrl + Alt + F3, log in, run
`systemctl --user stop omachine-console` and go back with Ctrl + Alt + F1.

## Translating

Copy `shell/i18n/en.json` to the language's code (`fr.json`, or `pt-BR.json` for a
region) and translate the values; `language.name` is what the menu shows. Keep the
`%1` placeholders. Whatever is missing shows in English. Entries that count have a
`one` and an `other` form.

## Development

From a checkout, `install.sh` builds in place and links to it, so changes to the
interface apply when reopening the launcher. `install.sh --remove` undoes it.

```bash
./install.sh
cmake -B build && cmake --build build && ctest --test-dir build
bin/check
```

`tests/screens.sh <folder>` draws the main screens with invented games, in several sizes and
themes. Every pull request has those images in its test results.

`bin/check` looks for mistakes in the scripts, with ShellCheck, and in the interface, with
qmllint. `shellcheck` is the only tool it needs that Omarchy may not have.

### Seeing the interface

`bin/look` draws the interface into an image, at any size, without opening the
launcher or changing the screen:

```bash
bin/look /tmp/home.png
LOOK_SIZE=1366x768 bin/look /tmp/library.png nextTab right
LOOK_SIZE=1366x768 bin/look /tmp/menu.png menu
LOOK_SIZE=1366x768 bin/look --tools /tmp/tools.png             # the tools panel
LOOK_SIZE=1366x768 bin/look --tools /tmp/close.png discard     # its dialog
```

The words after the image are the actions to take first: `left`, `right`, `up`,
`down`, `accept`, `back`, `options`, `menu`, `nextTab`, `prevTab`, `nextLetter`,
`prevLetter`, `launching` for the screen shown while a game opens, and `art` for the
artwork shown while idle. With `--tools`:
`left`, `right`, `up`, `down`, `discard`, `back` and `search`.

| Variable | Example | Default |
|---|---|---|
| `LOOK_SIZE` | `1280x800` | `3440x1440` |
| `LOOK_LANGUAGE` | `en` | The one in use |
| `LOOK_PAD` | `playstation`, or another file in `shell/gamepads` | No gamepad |
| `OMACHINE_THEME` | `/usr/share/omarchy/themes/catppuccin-latte` | The current theme |

Try at least 1366x768, 1920x1080, 1280x800 and an ultrawide, and a light theme.

**Without `--tools`, `accept` is real**: it can start a game, change a setting or shut
the computer down. The image doesn't include animations, the windows inside the tools,
or some shadows.

## License

[MIT](LICENSE). Omachine is not affiliated with Omarchy, Valve, Epic Games, GOG,
Amazon or Heroic. Game artwork, in the screenshots too, belongs to its owners and is not
covered by this license.
