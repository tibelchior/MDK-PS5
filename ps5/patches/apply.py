#!/usr/bin/env python3
"""PS5 patches for the SDL 3.5.0 in mdk-sdl's third_party/SDL (applied to a copy in the build volume; idempotent).
 - dummy video: Vulkan hooks (RADV's entry point, VK_KHR_display surface) so SDL_GPU's Vulkan driver runs on the
   console, and a desktop mode the title chooses (mdk_ps5_display_size)
 - dummy audio: mixed blocks go to mdk_ps5_audio_play (sceAudioOut), 48 kHz S16 stereo
"""
import sys, pathlib
root = pathlib.Path(sys.argv[1]) / "third_party" / "SDL"

def patch(path, old, new, marker, base=None):
    p = (base or root) / path
    s = p.read_text()
    if marker in s:
        return
    if old not in s:
        sys.exit(f"patch anchor not found in {path}: {old[:60]!r}")
    p.write_text(s.replace(old, new, 1))

# ---- video: Vulkan on the console's display
V = "src/video/dummy/SDL_nullvideo.c"
patch(V, '#include "SDL_nullvideo.h"\n',
      '#include "SDL_nullvideo.h"\n'
      '#include "../SDL_vulkan_internal.h" /* PS5 */\n'
      '\n'
      '/* PS5: provided by the title (ps5_vulkan.cpp); weak so other builds link without them. */\n'
      'extern void *mdk_ps5_vk_proc(void *instance, const char *name) __attribute__((weak));\n'
      'extern int mdk_ps5_vk_surface(void *instance, int width, int height, unsigned long long *surface) __attribute__((weak));\n'
      'extern void mdk_ps5_display_size(int *width, int *height, int *hz) __attribute__((weak));\n',
      "mdk_ps5_vk_proc")
patch(V, 'static bool DUMMY_SetWindowPosition(',
      '#ifdef SDL_VIDEO_VULKAN\n'
      'static bool DUMMY_Vulkan_LoadLibrary(SDL_VideoDevice *_this, const char *path)\n{\n'
      '    if (!mdk_ps5_vk_proc) {\n        return SDL_SetError("No Vulkan on this build");\n    }\n'
      '    _this->vulkan_config.vkGetInstanceProcAddr = (SDL_FunctionPointer)mdk_ps5_vk_proc;\n'
      '    _this->vulkan_config.vkEnumerateInstanceExtensionProperties = NULL;\n'
      '    SDL_strlcpy(_this->vulkan_config.loader_path, "(linked in)", sizeof(_this->vulkan_config.loader_path));\n'
      '    return true;\n}\n\n'
      'static void DUMMY_Vulkan_UnloadLibrary(SDL_VideoDevice *_this)\n{\n}\n\n'
      'static char const *const *DUMMY_Vulkan_GetInstanceExtensions(SDL_VideoDevice *_this, Uint32 *count)\n{\n'
      '    static const char *const names[] = { VK_KHR_SURFACE_EXTENSION_NAME, VK_KHR_DISPLAY_EXTENSION_NAME };\n'
      '    *count = SDL_arraysize(names);\n    return names;\n}\n\n'
      'static bool DUMMY_Vulkan_CreateSurface(SDL_VideoDevice *_this, SDL_Window *window, VkInstance instance,\n'
      '                                       const struct VkAllocationCallbacks *allocator, VkSurfaceKHR *surface)\n{\n'
      '    unsigned long long handle = 0;\n'
      '    if (!mdk_ps5_vk_surface || mdk_ps5_vk_surface((void *)instance, window->w, window->h, &handle) != 0) {\n'
      '        return SDL_SetError("The display surface could not be created");\n    }\n'
      '    *surface = (VkSurfaceKHR)(uintptr_t)handle;\n    return true;\n}\n\n'
      'static void DUMMY_Vulkan_DestroySurface(SDL_VideoDevice *_this, VkInstance instance, VkSurfaceKHR surface,\n'
      '                                        const struct VkAllocationCallbacks *allocator)\n{\n'
      '    PFN_vkDestroySurfaceKHR destroy = (PFN_vkDestroySurfaceKHR)mdk_ps5_vk_proc((void *)instance, "vkDestroySurfaceKHR");\n'
      '    if (destroy) {\n        destroy(instance, surface, allocator);\n    }\n}\n'
      '#endif\n\n'
      'static bool DUMMY_SetWindowPosition(',
      "DUMMY_Vulkan_LoadLibrary")
patch(V, '    device->free = DUMMY_DeleteDevice;\n',
      '    device->free = DUMMY_DeleteDevice;\n'
      '#ifdef SDL_VIDEO_VULKAN\n'
      '    if (mdk_ps5_vk_proc) {\n'
      '        device->Vulkan_LoadLibrary = DUMMY_Vulkan_LoadLibrary;\n'
      '        device->Vulkan_UnloadLibrary = DUMMY_Vulkan_UnloadLibrary;\n'
      '        device->Vulkan_GetInstanceExtensions = DUMMY_Vulkan_GetInstanceExtensions;\n'
      '        device->Vulkan_CreateSurface = DUMMY_Vulkan_CreateSurface;\n'
      '        device->Vulkan_DestroySurface = DUMMY_Vulkan_DestroySurface;\n'
      '    }\n'
      '#endif\n',
      "device->Vulkan_LoadLibrary")
patch(V, '    mode.w = 1024;\n    mode.h = 768;\n',
      '    mode.w = 1024;\n    mode.h = 768;\n'
      '    if (mdk_ps5_display_size) { /* PS5: the mode the title will scan out */\n'
      '        int hz = 60;\n        mdk_ps5_display_size(&mode.w, &mode.h, &hz);\n        mode.refresh_rate = (float)hz;\n    }\n',
      "mdk_ps5_display_size(&mode.w")

# ---- audio: the console's output
A = "src/audio/dummy/SDL_dummyaudio.c"
patch(A, 'static bool DUMMYAUDIO_WaitDevice(SDL_AudioDevice *device)\n{\n',
      '/* PS5: the title provides the console\'s audio output (ps5_io.cpp); it blocks at the console\'s pace. */\n'
      'extern void mdk_ps5_audio_play(const void *frames, int count) __attribute__((weak));\n\n'
      'static bool DUMMYAUDIO_PlayDevice(SDL_AudioDevice *device, const Uint8 *buffer, int buflen)\n{\n'
      '    mdk_ps5_audio_play(buffer, buflen / 4); /* S16 stereo frames */\n    return true;\n}\n\n'
      'static bool DUMMYAUDIO_WaitDevice(SDL_AudioDevice *device)\n{\n'
      '    if (mdk_ps5_audio_play && !device->recording) {\n        return true;\n    }\n',
      "DUMMYAUDIO_PlayDevice")
patch(A, 'static bool DUMMYAUDIO_OpenDevice(SDL_AudioDevice *device)\n{\n',
      'static bool DUMMYAUDIO_OpenDevice(SDL_AudioDevice *device)\n{\n'
      '    if (mdk_ps5_audio_play && !device->recording) {\n'
      '        device->spec.format = SDL_AUDIO_S16;\n        device->spec.channels = 2;\n        device->spec.freq = 48000;\n'
      '        device->sample_frames = 1024;\n        SDL_UpdatedAudioDeviceFormat(device);\n    }\n',
      "device->sample_frames = 1024")
patch(A, '    impl->GetDeviceBuf = DUMMYAUDIO_GetDeviceBuf;\n',
      '    impl->GetDeviceBuf = DUMMYAUDIO_GetDeviceBuf;\n    if (mdk_ps5_audio_play) {\n        impl->PlayDevice = DUMMYAUDIO_PlayDevice;\n    }\n',
      "impl->PlayDevice")
# ---- joystick: the virtual joystick option is tied to HIDAPI in SDL's CMake; the title feeds it from scePad
patch("CMakeLists.txt",
      'dep_option(SDL_VIRTUAL_JOYSTICK    "Enable the virtual-joystick driver" ON SDL_HIDAPI OFF)',
      'option(SDL_VIRTUAL_JOYSTICK "Enable the virtual-joystick driver" ON) # PS5: no HIDAPI dependency',
      "PS5: no HIDAPI dependency")
# ---- SDL_GPU Vulkan: say why a physical device is refused (the console log is all there is to go on)
G = "src/gpu/vulkan/SDL_gpu_vulkan.c"
patch(G, "    if ((!deviceFeatures.independentBlend && features->desiredVulkan10DeviceFeatures.independentBlend) ||",
      '    SDL_LogWarn(SDL_LOG_CATEGORY_GPU, "PS5 device check: independentBlend %d imageCubeArray %d depthClamp %d shaderClipDistance %d drawIndirectFirstInstance %d sampleRateShading %d samplerAnisotropy %d",\n'
      '        (int)deviceFeatures.independentBlend, (int)deviceFeatures.imageCubeArray, (int)deviceFeatures.depthClamp, (int)deviceFeatures.shaderClipDistance,\n'
      '        (int)deviceFeatures.drawIndirectFirstInstance, (int)deviceFeatures.sampleRateShading, (int)deviceFeatures.samplerAnisotropy);\n'
      '    if ((!deviceFeatures.independentBlend && features->desiredVulkan10DeviceFeatures.independentBlend) ||',
      "PS5 device check")
patch(G, "    allExtensionsSupported = CheckDeviceExtensions(\n        availableExtensions,\n        extensionCount,\n        physicalDeviceExtensions);\n",
      "    allExtensionsSupported = CheckDeviceExtensions(\n        availableExtensions,\n        extensionCount,\n        physicalDeviceExtensions);\n"
      '    SDL_LogWarn(SDL_LOG_CATEGORY_GPU, "PS5 device extensions: %u listed, swapchain %d maintenance1 %d", (unsigned)extensionCount,\n'
      '        (int)physicalDeviceExtensions->KHR_swapchain, (int)physicalDeviceExtensions->KHR_maintenance1);\n',
      "PS5 device extensions")
patch(G, "        if (!supportsPresent ||\n            !(queueProps[i].queueFlags & VK_QUEUE_GRAPHICS_BIT)) {",
      '        SDL_LogWarn(SDL_LOG_CATEGORY_GPU, "PS5 queue family %u: flags 0x%x present %d", (unsigned)i, (unsigned)queueProps[i].queueFlags, (int)supportsPresent);\n'
      "        if (!supportsPresent ||\n            !(queueProps[i].queueFlags & VK_QUEUE_GRAPHICS_BIT)) {",
      "PS5 queue family")
patch(G, "    if (renderer->requireHardwareAcceleration) {\n        if (deviceType != VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU &&",
      '    SDL_LogWarn(SDL_LOG_CATEGORY_GPU, "PS5 device rank: type %d conformant %d requireHardware %d", (int)deviceType, (int)isConformant, (int)renderer->requireHardwareAcceleration);\n'
      "    if (renderer->requireHardwareAcceleration) {\n        if (deviceType != VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU &&",
      "PS5 device rank")
# The console's RADV reports conformance 0 (it is not a certified driver), which SDL turns away.
patch(G, "    if (!isConformant) {\n        return 0;\n    }",
      "    /* PS5: RADV on the console is not certified (conformanceVersion 0); it is the only GPU, so accept it. */\n    (void)isConformant;",
      "PS5: RADV on the console is not certified")
# ---- the game: leave through the console after the last frame. Tearing the Vulkan objects down in C++ destructors
# faults inside RADV on the console (seen on the Quit item), so the title asks the system to close it instead.
patch("src/app/Program.cpp", "    Flow::Game game(data, *gameOptions);\n    game.Run();\n    return 0;",
      "    Flow::Game game(data, *gameOptions);\n    game.Run();\n    if (mdk_ps5_quit) {\n        mdk_ps5_quit(0); /* PS5: does not return */\n    }\n    return 0;",
      "mdk_ps5_quit(0)", base=pathlib.Path(sys.argv[1]))
patch("src/app/Program.cpp", "int main(int argc, char** argv)",
      'extern "C" void mdk_ps5_quit(int code) __attribute__((weak)); /* PS5: provided by the title (ps5_launch.cpp) */\n\nint main(int argc, char** argv)',
      "void mdk_ps5_quit(int code)", base=pathlib.Path(sys.argv[1]))
# ---- gamepad layout for the DualSense (the game's own is Xbox-minded: LT sniper, B turbo, so circle never left the scope)
patch("src/engine/platform/GamepadMap.cpp",
      "            case PadButton::RightTrigger: return Key::Fire;\n            case PadButton::LeftTrigger: return Key::Sniper;\n            case PadButton::South: return Key::Jump;\n            case PadButton::East: return Key::Turbo;\n            case PadButton::LeftStick: return Key::AlwaysRun;\n",
      "            case PadButton::RightTrigger: return Key::Fire;\n            case PadButton::LeftTrigger:\n            case PadButton::East: return Key::Sniper; /* PS5: L2 and circle: the scope in and out */\n            case PadButton::South: return Key::Jump;\n            case PadButton::RightStick: return Key::Turbo; /* PS5: R3 runs while held */\n            case PadButton::LeftStick: return Key::AlwaysRun;\n",
      "the scope in and out", base=pathlib.Path(sys.argv[1]))

# ---- debug overlay (F3): a frame-time graph under its lines
O = "src/game/dev_tools/OverlayView.cpp"
patch(O, '#include "core/DotNet.h"', '#include <chrono>\n#include <algorithm>\n\n#include "core/DotNet.h"', "#include <chrono>", base=pathlib.Path(sys.argv[1]))
patch(O, "            baseline += DevTextView::LineHeight;\n        }\n",
      "            baseline += DevTextView::LineHeight;\n        }\n"
      "\n"
      "        /* PS5: frame times of the last frames as bars: 16.7 ms (60 fps) and 33.3 ms (30 fps) are the lines. */\n"
      "        {\n"
      "            using Clock = std::chrono::steady_clock;\n"
      "            constexpr int Samples = 240;\n"
      "            constexpr float GraphHeight = 40.f, TopMs = 50.f;\n"
      "            static Clock::time_point last{};\n"
      "            static float ring[Samples] = {};\n"
      "            static int head = 0;\n"
      "            auto now = Clock::now();\n"
      "            if (last.time_since_epoch().count() != 0)\n"
      "            {\n"
      "                ring[head] = static_cast<float>(std::chrono::duration<double, std::milli>(now - last).count());\n"
      "                head = (head + 1) % Samples;\n"
      "            }\n"
      "            last = now;\n"
      "            auto graphTop = top + height + 2.f;\n"
      "            auto graphWidth = static_cast<float>(Samples) + 2.f * Margin;\n"
      "            _text.Fill(RectangleF(0.f, graphTop, graphWidth, GraphHeight + 2.f * Margin), Background);\n"
      "            auto floor = graphTop + Margin + GraphHeight;\n"
      "            for (int i = 0; i < Samples; i++)\n"
      "            {\n"
      "                auto ms = ring[(head + i) % Samples];\n"
      "                if (ms <= 0.f)\n"
      "                {\n"
      "                    continue;\n"
      "                }\n"
      "                auto h = std::min(ms, TopMs) / TopMs * GraphHeight;\n"
      "                auto colour = ms <= 17.5f ? Vector4{0.2f, 0.9f, 0.3f, 0.95f} : ms <= 25.f ? Vector4{0.95f, 0.85f, 0.2f, 0.95f} : Vector4{0.95f, 0.25f, 0.2f, 0.95f};\n"
      "                _text.Fill(RectangleF(Margin + static_cast<float>(i), floor - h, 1.f, h), colour);\n"
      "            }\n"
      "            for (auto line : {16.7f, 33.3f})\n"
      "            {\n"
      "                _text.Fill(RectangleF(Margin, floor - line / TopMs * GraphHeight, static_cast<float>(Samples), 0.5f), Vector4{1.f, 1.f, 1.f, 0.5f});\n"
      "            }\n"
      "        }\n",
      "frame times of the last frames", base=pathlib.Path(sys.argv[1]))
# ---- circle leaves the scope in a level: its menu meaning (Back) would open the pause menu there
patch("src/engine/platform/Input.h", "        // Pressed this frame.\n        bool WasPressed(Key key) const",
      "        // PS5: the gamepad's circle is the menus' Back; a level turns that off (it is the scope key there) except under the pause menu.\n        bool CircleGoesBack = true;\n\n        // Pressed this frame.\n        bool WasPressed(Key key) const",
      "CircleGoesBack", base=pathlib.Path(sys.argv[1]))
patch("src/engine/platform/Input.cpp", "        if (auto menuKey = GamepadMap::Menu(button))\n        {\n            SetPadMenu(*menuKey, state);",
      "        if (auto menuKey = GamepadMap::Menu(button))\n        {\n            if (button == PadButton::East && !CircleGoesBack)\n            {\n                return;\n            }\n\n            SetPadMenu(*menuKey, state);",
      "button == PadButton::East && !CircleGoesBack", base=pathlib.Path(sys.argv[1]))
patch("src/game/Viewer.cpp", "        auto& input = _ui.Input();\n\n        // While the game waits, the mouse and the wheel don't pile up for Kurt.",
      "        auto& input = _ui.Input();\n        input.CircleGoesBack = _pause->Open() || _snapshotPrompt != nullptr; /* PS5 */\n\n        // While the game waits, the mouse and the wheel don't pile up for Kurt.",
      "input.CircleGoesBack", base=pathlib.Path(sys.argv[1]))
patch("src/game/Viewer.cpp", "    Viewer::~Viewer() = default;", "    Viewer::~Viewer()\n    {\n        _ui.Input().CircleGoesBack = true; /* PS5 */\n    }",
      "CircleGoesBack = true; /* PS5 */", base=pathlib.Path(sys.argv[1]))
print("sdl3 patches ok")
