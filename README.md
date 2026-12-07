# MDK (Shiny, 1997) for PlayStation 5

A PS5 homebrew port of the 1997 shooter *MDK*, built on [mdk-sdl](https://github.com/nautilusbits/mdk-sdl) (nautilusbits), a C++20 /
SDL3 rewrite that reads the original game's data files. The result is a signed homebrew title (`PPSA99802`) that plays the whole game
from your own copy, with the DualSense, at 1080p, 1440p or 4K, in the original or the enhanced look.

> **Bring your own game files.** This repository contains no game data. You need your own copy of MDK (GOG, Steam or the CD).
> The rights belong to their owners: see [LICENSING.md](LICENSING.md).

## What the port does

The game code and shaders of mdk-sdl are untouched except for a few small changes. The rest is a layer for the console:

| | |
| --- | --- |
| Graphics | mdk-sdl draws with SDL3's GPU API on Vulkan. The title links RADV (the console's Vulkan driver, from [PS5_Vulkan](https://github.com/mihawk-99/PS5_Vulkan)) and `ps5/patches/apply.py` teaches SDL's dummy video driver to get its functions from RADV and its surface from `VK_KHR_display`. The SPIR-V shaders are compiled with Microsoft's dxc. |
| Sound | SDL's dummy audio driver hands every mixed block to `sceAudioOut` (48 kHz stereo). |
| Pad | `scePad` is mirrored into an SDL virtual gamepad. The layout is listed below. |
| Display | 1920x1080 by default; 2560x1440 or 3840x2160 with the `data/output` file ([below](#resolution)). |
| Look | The enhanced look is the default (the original one is in Options > Graphics). |
| Exit | Quitting asks the system to close the title (no error screen). |

Changes to mdk-sdl, all in `ps5/patches/apply.py` (applied to a copy in the build volume, the upstream checkout stays clean):

- SDL: SDL_GPU's Vulkan driver refuses a driver that reports no conformance, which is what the console's RADV does; the check is removed. The dummy video driver gets the Vulkan hooks and the display mode; the dummy audio driver plays through the console; SDL's virtual joystick no longer depends on HIDAPI.
- `Program.cpp`: after the last frame the title asks the system to close it instead of running the destructors, which fault inside RADV while the Vulkan objects are torn down.
- `GamepadMap.cpp`: the DualSense layout below; `Input`/`Viewer`: in a level, circle is the scope key only (its menu meaning, Back, would open the pause menu).
- `OverlayView.cpp`: a frame-time graph under the game's own F3 overlay.

## Controller layout (DualSense)

| Button | In a level | In the menus |
| --- | --- | --- |
| Left stick | Walk | Move |
| Right stick | Look | |
| R2 | Fire | |
| L2 or Circle | Scope (sniper mode) on and off | Circle: back |
| Cross | Jump | Accept |
| Square | Use the selected item | |
| Triangle, R1 | Next item | |
| L1 | Previous item | |
| D-pad left / right | Previous / next item | Move |
| D-pad up / down | Zoom in / out (in the scope) | Move |
| L3 | Always run (a toggle) | |
| R3 | Run while held | |
| Options | Pause menu | Back |
| Touchpad | Unused | |
| L3 + R3 held for 2 s | Debug overlay on and off | |

The pad's buttons can be rebound in Options > Gamepad (Options stays the pause button); a rebinding is saved and wins over this layout.

## Debug overlay and logs

Holding **L3 + R3** for two seconds toggles the game's debug overlay: frame rate, timings, draw calls, GPU, and a **frame-time graph**
(240 frames; green up to 17.5 ms, yellow up to 25 ms, red above; the white lines are 16.7 ms and 33.3 ms).

Logs are in the title's `data/` folder (the previous run's is kept with `.prev`):

- `ps5.log`: the launcher, the console glue and SDL's messages (GPU, display, controller, sound), and a **frame-pacing line every 300 frames**
  (average and worst frame time, frames over 20 and 33 ms). Read this first if something fails.
- `mdk.log`: the game's own log (menus, levels, music, mods).

## Resolution

Create a text file `data/output` with one number: `1080` (default), `1440` or `2160`, then start the game. The window follows the
display mode of that height (the console lists 1080p, 1440p and 2160p at 59.94 Hz). The game's own Render scale (Options > Display,
50-200 %) trades sharpness for speed at any of them.

## Status

Tested on one console. "Seen" means it ran there and I read it in the logs or watched it.

| Area | Seen | Not verified |
| --- | --- | --- |
| Start, menus, exit | Boots, menus work, Quit returns to the home screen | |
| Play | Whole levels, the fall, the stream, statistics, saves and quick saves; music changes by area | The later levels, the end movies, every item |
| Display | 1080p, 1440p and 2160p; frame pacing is steady (see `ps5.log`) | 120 Hz |
| Look | Enhanced look with the HD textures mod | The original look on the console |
| Pad | The layout above, including circle leaving the scope and the L3 + R3 overlay | Rebinding in Options, several controllers |
| Sound | The console's sound output opens, music tracks load | Every effect by ear |

Known limits: the game's Android and desktop-only features (touch, mouse, the keyboard-only console, stereo 3D modes, VR) are in the build
but untested here; "Make HD textures" in the game's own Options does not work on the console (see below).

## Requirements

- macOS or Linux with Docker (the toolchain runs in a Fedora container; on Apple silicon it cross-compiles natively).
- About 15 GB of disk for the toolchain volume, and 1 to 2 hours the first time (RADV and the PS5 SDK are built once and cached in a
  Docker volume, shared with the other ports of this stack).
- A PS5 that runs homebrew titles from `/data/homebrew` (the port builds with the [mihawk-99](https://github.com/mihawk-99) toolchain:
  PS5_Vulkan, PS5_PayloadSDK, PS5_Mesa) and ShadowMountPlus (or an equivalent) to mount it.
- Your copy of MDK: the folders `TRAVERSE`, `FALL3D`, `STREAM` and `MISC` of an installed game (GOG, Steam) or of the CD. The GOG installer
  can be unpacked on a Mac or Linux with `innoextract` (the files are under `app/`).

## Build

```bash
git clone https://github.com/tibelchior/MDK-PS5.git && cd MDK-PS5

# 1. your game files: copy the four folders (or the whole installed game) to ./game-files, or set GAME_DIR
mkdir game-files && cp -R /path/to/MDK/{TRAVERSE,FALL3D,STREAM,MISC} game-files/

# 2. everything: shaders, toolchain, SDL3 + game, link and sign, game files
./build.sh all
```

Steps on their own: `shaders` (downloads Microsoft's dxc once, SHA-256 checked, into `tools/dxc/`; it is an x86-64 program and runs in an
amd64 container), `toolchain`, `compile`, `title`, `package` (see the top of [`build.sh`](build.sh)). Options: `GAME_DIR=<folder>`,
`BUILD_VOLUME=<docker volume>` (default `dirt2ps5-build-data`; a new name builds its own toolchain), `MDK_SRC=<an mdk-sdl checkout>`.
All upstream revisions are pinned in [`tools/pins.env`](tools/pins.env). The first build clones mdk-sdl into `upstream/`.
Artwork: `art/icon.png` (1000x1000) and `art/wallpaper.png` (2752x1536).

Copy `dist/PPSA99802` to `/data/homebrew/PPSA99802` on the console, let ShadowMountPlus rescan, and start **MDK**.
The first start writes `data/settings.cfg` (fullscreen, vsync, Vulkan, enhanced look).

## HD textures (optional)

The enhanced look can draw the game's textures upscaled by an AI upscaler ([Real-ESRGAN](https://github.com/xinntao/Real-ESRGAN)), a
feature of mdk-sdl. The console cannot run the upscaler, so you make the textures once on your computer, from your own game files, and the
title carries them. On the author's console at 1080p the difference was small, so they are optional.

```bash
tools/make-hd-textures.sh /path/to/your/MDK            # about 10 minutes on an Apple M4 Pro; 275 MB for the default 2x
./build.sh package                                     # puts hd-textures/mods/hd-textures into the title's data/mods
```

- It builds a desktop mdk-sdl from the pinned source (macOS, or Linux with cmake, ninja and a C++20 compiler), and the game then
  downloads Real-ESRGAN v0.2.5.0 (about 45 MB from GitHub, SHA-256 checked) into `hd-textures/tools/`. It needs a Vulkan GPU (MoltenVK on a Mac).
- Options are passed on: `--hd-model=general|anime` and `--hd-scale=2|4` (4x is 16 times the GPU memory), `--levels=3,7` for some levels.
- On Windows, use the upstream mdk-sdl release: `mdk-sdl --upscale-textures` (or its Options, Mods, "Make HD textures") and copy the
  `mods/hd-textures` folder it makes to `hd-textures/mods/hd-textures` here.
- With the textures in the title, the first start switches them on (`textures=Hd` in `settings.cfg`); Options > Mods turns them off. A level's
  upscaled textures take about four times the GPU memory.
- The images are derived from the game's art: **do not publish them**; releases never contain them.

## Release

`tools/package-release.sh 1.0.0` packs `dist/MDK-PS5-v1.0.0.zip`: the title and the licences, with no game data and no HD textures, and a
note on what to copy into `PPSA99802/MDK/`.

To install a release: unzip it, copy your `TRAVERSE`, `FALL3D`, `STREAM` and `MISC` folders into `PPSA99802/MDK/`, then copy `PPSA99802`
to `/data/homebrew/` on the console. HD textures added after the first start are switched on in Options > Mods.

## Credits and licence

mdk-sdl by nautilusbits (GPL-3.0) and the reverse engineering of the original game it builds on; SDL; RADV and the PS5 Vulkan stack by
mihawk-99. This repository's code is GPL-3.0 (see [LICENSE](LICENSE) and [LICENSING.md](LICENSING.md)).
