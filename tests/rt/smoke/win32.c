/* SPDX-License-Identifier: MIT */
#define WIN32_LEAN_AND_MEAN
#include <winsock2.h>
#include <windows.h>
#include <setjmp.h>
#include <stdio.h>
#include <string.h>

#if !defined(__arm__) || !defined(__thumb2__) || !defined(_WIN32) || defined(_WIN64)
#error "This probe requires 32-bit Windows ARM/Thumb-2"
#endif

static __attribute__((noinline)) void jump_from_callee(jmp_buf target)
{
    longjmp(target, 42);
}

static int check_unwind(void)
{
    jmp_buf target;
    switch (setjmp(target)) {
    case 0:
        jump_from_callee(target);
        return 0;
    case 42:
        return 1;
    default:
        return 0;
    }
}

static DWORD WINAPI worker(LPVOID arg)
{
    return *(const DWORD *)arg;
}

static int check_thread(void)
{
    static const DWORD expected = 73;
    DWORD result = 0;
    HANDLE thread = CreateThread(NULL, 0, worker, (LPVOID)&expected, 0, NULL);
    if (thread == NULL)
        return 0;
    int passed = WaitForSingleObject(thread, 5000) == WAIT_OBJECT_0
        && GetExitCodeThread(thread, &result) && result == expected;
    CloseHandle(thread);
    return passed;
}

static int check_unicode_file(void)
{
    static const char payload[] = "Pragtical RT";
    WCHAR directory[MAX_PATH], filename[MAX_PATH];
    DWORD length = GetTempPathW(MAX_PATH, directory);
    if (length == 0 || length >= MAX_PATH
        || GetTempFileNameW(directory, L"\uD55C\uAE00", 0, filename) == 0)
        return 0;

    HANDLE file = CreateFileW(filename, GENERIC_READ | GENERIC_WRITE, 0, NULL,
        OPEN_EXISTING, FILE_ATTRIBUTE_TEMPORARY, NULL);
    int passed = 0;
    if (file != INVALID_HANDLE_VALUE) {
        char readback[sizeof payload];
        DWORD written, read;
        LARGE_INTEGER start = { 0 };
        passed = WriteFile(file, payload, sizeof payload, &written, NULL)
            && written == sizeof payload
            && SetFilePointerEx(file, start, NULL, FILE_BEGIN)
            && ReadFile(file, readback, sizeof readback, &read, NULL)
            && read == sizeof readback
            && memcmp(payload, readback, sizeof payload) == 0;
        CloseHandle(file);
    }
    return DeleteFileW(filename) && passed;
}

static int check_winsock(void)
{
    WSADATA data;
    int status = WSAStartup(MAKEWORD(2, 2), &data);
    if (status != 0)
        return 0;
    SOCKET endpoint = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    int passed = 0;
    if (endpoint != INVALID_SOCKET) {
        struct sockaddr_in loopback = { 0 };
        loopback.sin_family = AF_INET;
        loopback.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
        passed = bind(endpoint, (const struct sockaddr *)&loopback, sizeof loopback) == 0;
        closesocket(endpoint);
    }
    return WSACleanup() == 0 && passed;
}

static int check_system_export(void)
{
    HMODULE kernel = GetModuleHandleW(L"kernel32.dll");
    return kernel != NULL && GetProcAddress(kernel, "GetTickCount64") != NULL;
}

static const struct {
    const char *name;
    int (*run)(void);
} checks[] = {
    { "setjmp / longjmp", check_unwind },
    { "Win32 thread callback", check_thread },
    { "Unicode temporary file read/write", check_unicode_file },
    { "Winsock loopback bind", check_winsock },
    { "System DLL export lookup", check_system_export },
};

#ifdef RT_GUI
int WINAPI wWinMain(HINSTANCE instance, HINSTANCE previous, PWSTR command, int show)
{
    (void)instance;
    (void)previous;
    (void)command;
    (void)show;
    for (size_t i = 0; i < sizeof checks / sizeof checks[0]; i++) {
        if (!checks[i].run()) {
            MessageBoxA(NULL, checks[i].name, "Pragtical RT smoke: FAIL", MB_OK | MB_ICONERROR);
            return (int)i + 1;
        }
    }
    return MessageBoxW(NULL, L"ARM32 Win32 checks passed. \uD55C\uAE00",
        L"Pragtical RT smoke", MB_OK | MB_ICONINFORMATION) == IDOK ? 0 : 7;
}
#else
int main(void)
{
    for (size_t i = 0; i < sizeof checks / sizeof checks[0]; i++) {
        int passed = checks[i].run();
        printf("%s %s\n", passed ? "PASS" : "FAIL", checks[i].name);
        fflush(stdout);
        if (!passed)
            return (int)i + 1;
    }
    return 0;
}
#endif
