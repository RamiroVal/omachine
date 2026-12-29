<div align="center">

<img src="share/omachine.svg" width="88" alt="">

# Omachine

**Your PC, turned into a console: a full-screen game launcher for [Omarchy](https://omarchy.org).**

[Install](#install) · [Controls](#controls) · [Console mode](#console-mode) · [Translating](#translating) · [Development](#development)

</div>

Omachine puts the games you have installed from Steam, Epic, GOG and Amazon on one
screen, made for the TV or the desk. It follows Omarchy's theme, takes
the place of its shell while in use, like SteamOS's console mode, and exits when a game
starts, leaving all its memory to the game.

![The home screen, with the games played last](docs/images/home.webp)

- **Every store together.** Steam's games and, through [Heroic](https://heroicgameslauncher.com),
  Epic's, GOG's, Amazon's and your own.
- **Made for the gamepad.** Browse, play and switch apps from the couch. The keyboard works too.
- **Always in your theme.** Dark or light, it changes when Omarchy does.
- **Apps over the game.** Chat, music or a browser, with the volume and brightness at hand.
- **Out of the way.** Written in QML and C++, and the interface closes while you play.
- **Your configuration, untouched.** Leaving brings your desktop back as it was.

## A look around

<p align="center"><img src="docs/images/intro.gif" width="760" alt="The logo is assembled out of pixels and gives way to the home screen"></p>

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

The tools open over the game: volume, brightness, microphone, music and your apps.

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
| Back / exit | B | Esc |
| Game options | X | X |
| Menu | Menu (≡) | M |
| Switch section | LB / RB | Tab |
| Jump by letter, or by page | LT / RT | Page Up / Page Down |
| Search, sort and filter | Y | F |
| Search | Y, then A | / |
| Change the order of the downloads | LT / RT | Page Up / Page Down |
| Pause or resume all the downloads | Y | F |
| Tools | View + Menu (⧉ + ≡) | Super + S |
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

Home shows the 12 games played last, and "See all" when there are more. Installed
has the ones you can play.

### Managing Steam's games (experimental)

Omachine can also install, update and uninstall Steam's games, and change their
version of Proton. It is off until you turn on Menu > Manage Steam, because Steam has
no official way to do it: Omachine reads Steam's own files and gives it commands that
aren't documented, so a change in Steam can break it at any time. Playing doesn't
depend on it. Turning it off hides all of this and leaves Steam as it is: what was
downloading goes on, and what was paused is resumed from Steam.

With it on, Library adds the Steam games you haven't installed,
dimmed and with a download mark. It shows what they take on disk and to download,
which is approximate, in red when it doesn't fit. The list comes from Steam's own
files on your computer, so a refunded game or an expired free weekend may still
appear.

Installing a game asks for the disk, among Steam's own folders, and Steam downloads
it: closing Omachine or playing something else doesn't cancel it, though Steam
pauses downloads while playing unless told otherwise. New games go to the end of the
line. The updates that Steam finds for installed games are in the same line; Omachine
doesn't look for them itself, so Steam has to be open. While there are any, a Downloads section shows them, with the progress
measured from the files on disk: A pauses, resumes or downloads one first, Y pauses
or resumes everything, and X has the rest, such as cancelling. What is paused stays
paused, even if you download another game meanwhile. LT or RT start
changing the order: A picks a game up and drops it, and leaving with B gives Steam
the new order.

Steam's games are uninstalled from their options, after confirming. Steam deletes
the game and its Proton folder, where many Windows games keep their saves: the ones
that aren't in Steam Cloud are lost.

Compatibility, in the options of a Steam game, chooses the version of Proton that
runs it among the installed ones, GE-Proton included, or the Linux version when
there is one. Automatic leaves it to Steam. Going from Linux to Windows or back can
download the game again, and each version may keep its saves in a different place,
so it asks first.

### Finding a game

In Installed and Library, Y opens a menu to search, sort (by name, last played, time played or size), choose the
stores to show, and see the hidden games. To search, write with the letters on screen
or with a keyboard: accents and punctuation don't matter. A game is hidden from its
options, only in Omachine, and also leaves Home.

The top bar shows the CPU and GPU temperature, the RAM in use, how full each disk
where Steam installs is, the gamepad (with its battery when wireless), the
computer's battery if it has one, and the time.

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
              always running; in a game it only listens for the Xbox, View and Menu buttons
              omachine-sound, the interface sounds, synthesized in memory: runs
              while the launcher or the tools are open
              omachine-stats, the sensors: runs while the launcher is visible
tests/        Tests for the scanner, artwork, gamepad, game runner and console mode
bin/          omachine, which opens or closes the launcher
              omachine-run, which starts a game, waits for it and returns
              omachine-console, which swaps one shell for the other
              omachine-steam, which hides Steam's window
              omachine-tools, the tools; omachine-media, the media keys
bin/look      Draws the launcher into an image, without using the screen
hypr/         console.lua, what Hyprland does in console mode
plugin/       What Omarchy loads as a plugin: it only runs install.sh
```

Games come from Steam and, through Heroic, from Epic, GOG, Amazon and sideloaded
ones. Stores are switched under Menu > Stores and saved in
`~/.config/omachine/config.json`.

Epic, GOG and Amazon rarely provide a logo or large backgrounds. For those games
Omachine asks GOG's public database (gamesdb.gog.com) for the same game on
Steam and downloads its artwork to `~/.cache/omachine/art`. Only the game's
identifier is sent. Turn it off under Menu > Download artwork.

Windows games use the Wine or Proton picked in Heroic, without opening Heroic.
Proton runs inside the Steam runtime it asks for, if installed. When a game
doesn't open, its log is in `~/.cache/omachine/launch.log`.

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
```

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
`prevLetter`, and `launching` for the screen shown while a game opens. With `--tools`:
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

[MIT](LICENSE). Omachine is not affiliated with Omarchy, Valve, Epic Games, GOG or
Heroic. Game artwork, in the screenshots too, belongs to its owners and is not covered
by this license.
