#include "StarCrashTrace.h"
#include <mach-o/getsect.h>
#include <mach-o/loader.h>
#include <pthread.h>
#include <signal.h>
#include <stdint.h>
#include <string.h>
#include <sys/ucontext.h>
#include <unistd.h>

extern const struct mach_header_64 __dso_handle;
static int file = -1;
static uintptr_t image, imageEnd;
static volatile sig_atomic_t busy;
static char alternate[64 * 1024] __attribute__((aligned(16)));
static const int fatal[] = { SIGSEGV, SIGBUS, SIGILL, SIGTRAP, SIGABRT, SIGFPE };

static void text(const char *s) { write(file, s, strlen(s)); }
static void number(uintptr_t v, unsigned base) {
    char b[24]; int i = sizeof b;
    do { b[--i] = "0123456789abcdef"[v % base]; v /= base; } while (v && i > 0);
    write(file, b + i, sizeof b - i);
}
static void address(uintptr_t a) {
    if (a >= image && a < imageEnd) { text(" app+0x"); number(a - image, 16); } else { text(" 0x"); number(a, 16); }
}

static void crashed(int sig, siginfo_t *info, void *context) {
    for (unsigned i = 0; i < sizeof fatal / sizeof *fatal; i++) signal(fatal[i], SIG_DFL);
    if (busy) return;
    busy = 1;
    const ucontext_t *u = context;
#if defined(__arm64__)
    uintptr_t pc = arm_thread_state64_get_pc(u->uc_mcontext->__ss), fp = arm_thread_state64_get_fp(u->uc_mcontext->__ss);
    uintptr_t sp = arm_thread_state64_get_sp(u->uc_mcontext->__ss), lr = arm_thread_state64_get_lr(u->uc_mcontext->__ss);
#else
    uintptr_t pc = u->uc_mcontext->__ss.__rip, fp = u->uc_mcontext->__ss.__rbp, sp = u->uc_mcontext->__ss.__rsp, lr = 0;
#endif
    uintptr_t top = (uintptr_t)pthread_get_stackaddr_np(pthread_self()), size = pthread_get_stacksize_np(pthread_self());
    text("  CRASHED with signal "); number(sig, 10);
    text(pthread_main_np() ? " on the main thread, stack used " : " on another thread, stack used "); number((top - sp) / 1024, 10);
    text(" of "); number(size / 1024, 10); text(" KB, at"); address(pc); text(" touching 0x"); number((uintptr_t)info->si_addr, 16);
    text("\n  called from:"); if (lr) address(lr);
    for (int n = 0; n < 96 && fp > top - size && fp < top - 16 && fp % 8 == 0; n++) {
        uintptr_t next = ((uintptr_t *)fp)[0], ret = ((uintptr_t *)fp)[1] & 0x0000007fffffffffULL;
        if (ret) address(ret);
        if (next <= fp) break;
        fp = next;
    }
    text("\n"); fsync(file);
    // Returning runs the faulting instruction again, which now ends the app the normal way.
}

void StarTraceCrashes(int f) {
    if (f < 0) return;
    file = f;
    unsigned long size = 0;
    image = (uintptr_t)&__dso_handle;
    getsegmentdata(&__dso_handle, "__TEXT", &size); imageEnd = image + size;
    stack_t s = { .ss_sp = alternate, .ss_size = sizeof alternate, .ss_flags = 0 };
    sigaltstack(&s, NULL);
    struct sigaction a; memset(&a, 0, sizeof a);
    a.sa_sigaction = crashed; a.sa_flags = SA_SIGINFO | SA_ONSTACK; sigemptyset(&a.sa_mask);
    for (unsigned i = 0; i < sizeof fatal / sizeof *fatal; i++) sigaction(fatal[i], &a, NULL);
}
