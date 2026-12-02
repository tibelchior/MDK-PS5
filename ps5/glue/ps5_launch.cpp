// Launch glue for the installed title. The console mounts the title folder as /app0:
//   /app0/MDK/    the PC game's files (FALL3D, MISC, STREAM, TRAVERSE, ...), read only
//   /app0/data/   everything the port writes: settings.cfg, saves, ps5.log (the glue's, previous run ps5.prev.log) and mdk.log (the game's own)
// If /app0/data cannot be written, /data/mdk is used instead.
#include <cerrno>
#include <csignal>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <exception>
#include <filesystem>
#include <string>
#include <system_error>

#include <SDL3/SDL.h>

#include <fcntl.h>
#include <pthread.h>
#include <ucontext.h>
#include <sys/stat.h>
#include <unistd.h>

extern "C" int __real_main(int argc, char **argv);
extern "C" int sceSystemServiceLoadExec(const char *path, char *const argv[]);
extern "C" void mdk_ps5_input_start(void);

namespace {
std::string g_data = "/app0/data";

bool writable(const std::string &dir) {
    std::error_code ec;
    std::filesystem::create_directories(dir, ec);
    const std::string probe = dir + "/.write-test";
    if (FILE *f = std::fopen(probe.c_str(), "w")) {
        std::fclose(f);
        std::remove(probe.c_str());
        return true;
    }
    return false;
}

// One log for everything: stdout and stderr go to <data>/mdk.log from the first instruction on; the previous run
// is kept as mdk.prev.log.
void open_log() {
    const std::string log = g_data + "/ps5.log";
    std::rename(log.c_str(), (g_data + "/ps5.prev.log").c_str());
    // A title's stderr is not a file descriptor to dup2 onto: reopen the streams on the file, line buffered so a
    // crash keeps everything before it.
    if (!std::freopen(log.c_str(), "a", stderr)) return;
    setvbuf(stderr, nullptr, _IOLBF, 0);
    if (std::freopen(log.c_str(), "a", stdout)) setvbuf(stdout, nullptr, _IOLBF, 0);
}

void crash(int sig, siginfo_t *info, void *ctx) {
    char text[256];
    const ucontext_t *uc = static_cast<const ucontext_t *>(ctx);
    const int n = std::snprintf(text, sizeof text, "\n[ps5-launch] CRASH: signal %d, fault address %p, code %d, rip %p, rsp %p\n",
        sig, info ? info->si_addr : nullptr, info ? info->si_code : 0, uc ? (void *)uc->uc_mcontext.mc_rip : nullptr,
        uc ? (void *)uc->uc_mcontext.mc_rsp : nullptr);
    if (n > 0) (void)!write(fileno(stderr), text, size_t(n));
    if (uc) {  // words at the top of the stack: look the return addresses up in the linked eboot.elf (code starts at 0x400000)
        const unsigned long *sp = reinterpret_cast<const unsigned long *>(uc->uc_mcontext.mc_rsp);
        for (int i = 0; i < 48; i++) {
            const int m = std::snprintf(text, sizeof text, "[ps5-launch] stack[%d] %lx\n", i, sp[i]);
            if (m > 0) (void)!write(fileno(stderr), text, size_t(m));
        }
    }
    signal(sig, SIG_DFL);
    raise(sig);
}

void install_crash_handlers() {
    static char alt_stack[64 * 1024];
    stack_t ss{};
    ss.ss_sp = alt_stack;
    ss.ss_size = sizeof alt_stack;
    sigaltstack(&ss, nullptr);
    struct sigaction sa = {};
    sa.sa_sigaction = crash;
    sa.sa_flags = SA_SIGINFO | SA_ONSTACK;
    for (int sig : {SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGABRT}) sigaction(sig, &sa, nullptr);
    std::set_terminate([] {
        std::fprintf(stderr, "[ps5-launch] CRASH: uncaught C++ exception, terminating\n");
        if (auto eptr = std::current_exception()) {
            try { std::rethrow_exception(eptr); }
            catch (const std::exception &e) { std::fprintf(stderr, "[ps5-launch] exception: %s\n", e.what()); }
            catch (...) { std::fprintf(stderr, "[ps5-launch] exception of an unknown type\n"); }
        }
        std::abort();
    });
}

struct MainArgs { int argc; char **argv; int code; };

void *game_thread(void *p) {
    auto *a = static_cast<MainArgs *>(p);
    a->code = __real_main(a->argc, a->argv);
    return nullptr;
}
}  // namespace

// Ending the process from inside makes the console report an error; asking the system to close the title is how a
// game quits. Called by the game after its last frame (patched into Program.cpp), without running destructors:
// RADV faults while the Vulkan objects are torn down.
extern "C" void mdk_ps5_quit(int code) {
    std::fprintf(stderr, "[ps5-launch] game finished (%d), asking the system to close the title\n", code);
    std::fflush(nullptr);
    usleep(300 * 1000);
    const int rc = sceSystemServiceLoadExec("exit", nullptr);
    std::fprintf(stderr, "[ps5] the system did not close the title: %d\n", rc);
    usleep(1500 * 1000);
    _exit(code);
}

// The console's getcwd() jumps to a bad address; the title has no working directory to report, so the link wraps
// it (--wrap=getcwd) and answers with the data folder.
extern "C" char *__wrap_getcwd(char *buf, size_t size) {
    const std::string &dir = g_data;
    if (!buf) {
        buf = static_cast<char *>(std::malloc(dir.size() + 1));
        if (!buf) return nullptr;
    } else if (size < dir.size() + 1) {
        errno = ERANGE;
        return nullptr;
    }
    std::memcpy(buf, dir.c_str(), dir.size() + 1);
    return buf;
}

extern "C" const char *mdk_ps5_data_dir(void) { return g_data.c_str(); }

// The title's entry point (app_crt.cpp calls "main", the link wraps it).
extern "C" int __wrap_main(int argc, char **argv) {
    if (!writable(g_data)) g_data = "/data/mdk";
    std::error_code ec;
    std::filesystem::create_directories(g_data, ec);
    open_log();
    install_crash_handlers();
    const std::time_t now = std::time(nullptr);
    std::fprintf(stderr, "[ps5-launch] MDK PS5 starting, %s", std::ctime(&now));
    std::fprintf(stderr, "[ps5-launch] data folder %s, game folder /app0/MDK\n", g_data.c_str());
    for (const char *sub : {"MISC", "TRAVERSE", "FALL3D", "STREAM"})
        std::fprintf(stderr, "[ps5-launch] /app0/MDK/%s %s\n", sub,
                     std::filesystem::exists(std::string("/app0/MDK/") + sub, ec) ? "present" : "MISSING (game files not copied?)");
    // The game finds its data through MDK_DATA_DIR and writes settings and saves to MDK_USER_DIR.
    // The console has no window system: SDL's dummy drivers, patched to draw through Vulkan and play through sceAudioOut.
    // Hints, not setenv: SDL keeps its own copy of the environment.
    SDL_SetHint(SDL_HINT_VIDEO_DRIVER, "dummy");
    SDL_SetHint(SDL_HINT_AUDIO_DRIVER, "dummy");
    SDL_SetHint(SDL_HINT_LOGGING, "*=info,gpu=debug,video=debug");  // SDL's own messages go to the log
    setenv("MDK_DATA_DIR", "/app0/MDK", 1);
    setenv("MDK_USER_DIR", g_data.c_str(), 1);
    setenv("HOME", g_data.c_str(), 1);
    // First run: the display is the window. Everything not named here keeps the game's defaults; later changes in
    // the Options menu are saved by the game and stay.
    {
        const std::string settings = g_data + "/settings.cfg";
        if (!std::filesystem::exists(settings, ec)) {
            if (FILE *f = std::fopen(settings.c_str(), "w")) {
                std::fputs("fullscreen=Desktop\nvsync=On\ngpu_backend=Vulkan\n", f);
                std::fclose(f);
                std::fprintf(stderr, "[ps5-launch] wrote the default %s\n", settings.c_str());
            }
        }
    }
    // This port's look: the enhanced one, with the HD textures mod when the title carries it (once; the Options menu
    // changes it afterwards).
    {
        const std::string marker = g_data + "/.defaults-enhanced-2";
        if (!std::filesystem::exists(marker, ec)) {
            if (FILE *f = std::fopen((g_data + "/settings.cfg").c_str(), "a")) {  // the last line of a key wins
                std::fputs("graphics=Enhanced\n", f);
                if (std::filesystem::exists(g_data + "/mods/hd-textures", ec)) std::fputs("textures=Hd\n", f);
                std::fclose(f);
            }
            if (FILE *m = std::fopen(marker.c_str(), "w")) { std::fputs("enhanced look applied\n", m); std::fclose(m); }
        }
    }
    mdk_ps5_input_start();
    std::fprintf(stderr, "[ps5-launch] entering the game\n");
    // The game and the driver's pipeline compiler run on a thread with a big stack.
    static char gpu_arg[] = "--gpu=vulkan";
    static char *args[64];
    int n = 0;
    args[n++] = argc > 0 ? argv[0] : const_cast<char *>("mdk-sdl");
    args[n++] = gpu_arg;
    for (int i = 1; i < argc && n < 62; i++) args[n++] = argv[i];
    args[n] = nullptr;
    MainArgs ma{n, args, 0};
    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_setstacksize(&attr, 64u << 20);
    pthread_t thread;
    if (pthread_create(&thread, &attr, game_thread, &ma) == 0) {
        pthread_join(thread, nullptr);
    } else {
        std::fprintf(stderr, "[ps5-launch] no thread with a big stack, running on the main thread\n");
        ma.code = __real_main(ma.argc, ma.argv);
    }
    mdk_ps5_quit(ma.code);
    return ma.code;
}
