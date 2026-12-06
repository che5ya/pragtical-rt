/* SPDX-License-Identifier: MIT */
#define PSAPI_VERSION 2
#include <windows.h>
#include <psapi.h>
#include <stdio.h>
#include <string.h>

static const wchar_t ready_file[] = L"evidence\\m8-ready";
static const wchar_t active_file[] = L"evidence\\m8-active";
static const wchar_t done_file[] = L"evidence\\m8-done";

static int exists(const wchar_t *path) {
  return GetFileAttributesW(path) != INVALID_FILE_ATTRIBUTES;
}

static int clear_marker(const wchar_t *path) {
  return DeleteFileW(path) || GetLastError() == ERROR_FILE_NOT_FOUND;
}

static ULONGLONG ticks(FILETIME time) {
  return ((ULONGLONG) time.dwHighDateTime << 32) | time.dwLowDateTime;
}

struct sample {
  ULONGLONG process_ticks;
  ULONGLONG system_ticks;
  size_t private_kib;
  size_t working_kib;
};

static int sample_process(HANDLE process, struct sample *result) {
  PROCESS_MEMORY_COUNTERS_EX memory = {0};
  FILETIME created, exited, kernel, user;
  FILETIME idle, system_kernel, system_user;
  memory.cb = sizeof(memory);
  if (!GetProcessMemoryInfo(process, (PROCESS_MEMORY_COUNTERS *) &memory, sizeof(memory)) ||
      !GetProcessTimes(process, &created, &exited, &kernel, &user) ||
      !GetSystemTimes(&idle, &system_kernel, &system_user)) {
    return 0;
  }
  result->process_ticks = ticks(kernel) + ticks(user);
  result->system_ticks = ticks(system_kernel) + ticks(system_user);
  result->private_kib = memory.PrivateUsage / 1024;
  result->working_kib = memory.WorkingSetSize / 1024;
  return 1;
}

static int wait_for_editor(HANDLE process, ULONGLONG started) {
  while (!exists(ready_file)) {
    if (WaitForSingleObject(process, 25) != WAIT_TIMEOUT) return 0;
    if (GetTickCount64() - started >= 120000) return 0;
  }
  return 1;
}

static int monitor(HANDLE process, ULONGLONG ready) {
  struct sample idle_first = {0}, idle_last = {0}, current = {0};
  size_t idle_private = 0, idle_working = 0, peak_private = 0, peak_working = 0;
  ULONGLONG next_log = ready;
  unsigned idle_samples = 0, samples = 0;
  int was_active = 0;
  DWORD wait_status;

  do {
    int active = exists(active_file);
    ULONGLONG now = GetTickCount64();
    if (now - ready >= 8ULL * 60 * 60 * 1000) {
      puts("M8 monitoring stopped after eight hours");
      return 0;
    }
    if (sample_process(process, &current)) {
      samples++;
      if (current.private_kib > peak_private) peak_private = current.private_kib;
      if (current.working_kib > peak_working) peak_working = current.working_kib;
      if (!active) {
        if (!idle_samples++) idle_first = current;
        idle_last = current;
        if (current.private_kib > idle_private) idle_private = current.private_kib;
        if (current.working_kib > idle_working) idle_working = current.working_kib;
      }
      if (now >= next_log || active != was_active) {
        printf("M8 %s elapsed_sec=%llu private_KiB=%zu working_KiB=%zu\n",
               active ? "workload" : "idle", (now - ready) / 1000,
               current.private_kib, current.working_kib);
        next_log = now + 60000;
        was_active = active;
      }
    }
    wait_status = WaitForSingleObject(process, 2000);
  } while (wait_status == WAIT_TIMEOUT);

  if (idle_samples >= 2 && idle_last.system_ticks > idle_first.system_ticks) {
    double cpu = 100.0 * (double) (idle_last.process_ticks - idle_first.process_ticks) /
                 (double) (idle_last.system_ticks - idle_first.system_ticks);
    printf("M8 idle peak_private_KiB=%zu peak_working_KiB=%zu cpu_machine_percent=%.2f samples=%u\n",
           idle_private, idle_working, cpu, idle_samples);
  } else {
    puts("M8 idle CPU unavailable");
  }
  printf("M8 session peak_private_KiB=%zu peak_working_KiB=%zu samples=%u\n",
         peak_private, peak_working, samples);
  return wait_status == WAIT_OBJECT_0 && samples > 0 && idle_samples >= 2;
}

static int run_editor(const wchar_t *mode, const char *label, unsigned run, int observe) {
  if (!clear_marker(ready_file) || !clear_marker(active_file) || !clear_marker(done_file) ||
      !SetEnvironmentVariableW(L"PRAGTICAL_RT_M8_MODE", mode)) {
    printf("M8 %s %u setup failed: %lu\n", label, run, GetLastError());
    return 0;
  }

  STARTUPINFOW startup = {0};
  PROCESS_INFORMATION child = {0};
  wchar_t command[] = L"pragtical.exe m8-project";
  startup.cb = sizeof(startup);
  ULONGLONG started = GetTickCount64();
  if (!CreateProcessW(L".\\pragtical.exe", command, NULL, NULL, FALSE, 0, NULL, NULL,
                      &startup, &child)) {
    printf("M8 %s %u launch failed: %lu\n", label, run, GetLastError());
    return 0;
  }
  CloseHandle(child.hThread);
  int ready = wait_for_editor(child.hProcess, started);
  int passed = 0;
  if (ready) {
    ULONGLONG now = GetTickCount64();
    printf("M8 %s %u first_document_frame_ms=%llu\n", label, run, now - started);
    passed = observe ? monitor(child.hProcess, now) :
      WaitForSingleObject(child.hProcess, 20000) == WAIT_OBJECT_0;
  } else {
    printf("M8 %s %u editor readiness failed or timed out\n", label, run);
  }
  DWORD exit_code = STILL_ACTIVE;
  if (!GetExitCodeProcess(child.hProcess, &exit_code)) passed = 0;
  CloseHandle(child.hProcess);
  printf("M8 %s %u exit=%lu workload_completed=%s\n",
         label, run, exit_code, exists(done_file) ? "yes" : "no");
  return passed && exit_code == 0 && exists(done_file);
}

int main(int argc, char **argv) {
  if (argc != 2 || (strcmp(argv[1], "quick") != 0 && strcmp(argv[1], "full") != 0)) {
    fputs("Usage: m8-observer.exe quick|full\n", stderr);
    return 2;
  }
  setvbuf(stdout, NULL, _IONBF, 0);
  int full = strcmp(argv[1], "full") == 0;
  printf("M8 mode=%s sample_interval_sec=2\n", argv[1]);
  if (!run_editor(L"startup", "first-launch", 1, 0)) return 1;
  for (unsigned i = 1; i <= (full ? 10u : 1u); i++) {
    if (!run_editor(L"startup", "restart", i, 0)) return 1;
  }
  return run_editor(full ? L"full" : L"quick", "measured-launch", 1, 1) ? 0 : 1;
}
