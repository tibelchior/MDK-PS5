# Licences

The port's code is released under the GNU GPL v3 (see `LICENSE`), because it is built on and distributed with mdk-sdl, which is GPL-3.0.
That covers only what the port's author wrote. Everything below belongs to its owners and stays under their terms.

## What this repository contains

| Path | Is | Terms |
| --- | --- | --- |
| `build.sh`, `tools/`, `docker/`, `ps5/glue/`, `ps5/*.c`, `ps5/CMakeLists.ps5.txt`, `ps5/title/` | The port's own scripts and code (parts follow the sibling PS5 ports on the same stack) | GPL-3.0 |
| `ps5/patches/apply.py` | Patches applied to mdk-sdl and to the SDL 3.5.0 inside it | GPL-3.0 (mdk-sdl) / zlib (SDL) |
| `art/` | Home-screen icon and wallpaper that show MDK's logo and character | The rights holders' artwork (MDK, Shiny Entertainment / Interplay), used as the title's art only |

## What is not here, and where it comes from

| Part | Project | Licence |
| --- | --- | --- |
| The game | [mdk-sdl](https://github.com/nautilusbits/mdk-sdl) by nautilusbits, fetched at the commit in `tools/pins.env` | GPL-3.0 |
| SDL 3.5.0 (inside mdk-sdl) | libsdl.org | zlib |
| miniz, libdeflate, nlohmann/json (inside mdk-sdl) | their authors | MIT |
| Game data (`TRAVERSE`, `MISC`, `FALL3D`, `STREAM`, ...) | MDK (1997), Shiny Entertainment (the rights now with others) | Rights holders'. **Never part of this repository or a release**; each player adds their own copy |
| HD textures (optional, `tools/make-hd-textures.sh`) | Made on your computer from your game data with [Real-ESRGAN](https://github.com/xinntao/Real-ESRGAN) (BSD-3-Clause; ncnn-Vulkan executable MIT) | Derived from the game's art: **never distributed**, they stay on your computer and console |
| Microsoft DirectXShaderCompiler (`tools/shaders.sh`, downloaded once to `tools/dxc/`) | Microsoft | LLVM/Apache-2.0 with LLVM exceptions; used at build time only, not shipped |
| The Vulkan driver | RADV from [PS5_Mesa](https://github.com/mihawk-99/PS5_Mesa), linked by [PS5_Vulkan](https://github.com/mihawk-99/PS5_Vulkan) | MIT (Mesa); the stack's tools GPL-3.0 |
| The platform layer and SDK | [PS5_PayloadSDK](https://github.com/mihawk-99/PS5_PayloadSDK) | GPL-3.0 |

## Releases

A release zip (`tools/package-release.sh`) holds a built `eboot.bin`, the title's artwork and the licence texts (in `licenses/`), but none of the game's data and no HD textures.
It links the GPL-3.0 platform layer, whose source is the PS5_PayloadSDK project linked above, and mdk-sdl, whose source is the pinned commit
plus the patches in `ps5/`. If a rights holder objects to the release or to the artwork, it is withdrawn.
