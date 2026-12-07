/* SPDX-License-Identifier: MIT */
#define COBJMACROS
#include <windows.h>
#include <shlobj.h>
#include <wchar.h>

#ifndef PRODUCT_NAME
#define PRODUCT_NAME L"Pragtical WinRT"
#endif
#ifndef DISPLAY_NAME
#define DISPLAY_NAME PRODUCT_NAME
#endif

typedef wchar_t Path[MAX_PATH];

static BOOL join(Path out, const wchar_t *base, const wchar_t *name) {
  size_t base_len = wcslen(base), name_len = wcslen(name);
  if (base_len + name_len + 2 > MAX_PATH) {
    SetLastError(ERROR_FILENAME_EXCED_RANGE);
    return FALSE;
  }
  memcpy(out, base, base_len * sizeof(wchar_t));
  out[base_len] = L'\\';
  memcpy(out + base_len + 1, name, (name_len + 1) * sizeof(wchar_t));
  return TRUE;
}

static BOOL is_directory(const wchar_t *path) {
  DWORD attrs = GetFileAttributesW(path);
  return attrs != INVALID_FILE_ATTRIBUTES && (attrs & FILE_ATTRIBUTE_DIRECTORY) &&
    !(attrs & FILE_ATTRIBUTE_REPARSE_POINT);
}

static BOOL ensure_directory(const wchar_t *path) {
  return CreateDirectoryW(path, NULL) || (GetLastError() == ERROR_ALREADY_EXISTS && is_directory(path));
}

static BOOL is_file(const wchar_t *path) {
  DWORD attrs = GetFileAttributesW(path);
  return attrs != INVALID_FILE_ATTRIBUTES && !(attrs & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT));
}

/* Both operations reject reparse points so traversal stays within this package. */
static BOOL walk_tree(const wchar_t *from, const wchar_t *to, BOOL retain_marker) {
  Path pattern;
  if (!is_directory(from) || (to && !ensure_directory(to)) || !join(pattern, from, L"*")) return FALSE;
  WIN32_FIND_DATAW entry;
  HANDLE search = FindFirstFileW(pattern, &entry);
  if (search == INVALID_HANDLE_VALUE) return FALSE;
  BOOL ok = TRUE;
  do {
    if (!wcscmp(entry.cFileName, L".") || !wcscmp(entry.cFileName, L"..")) continue;
    if (retain_marker && !wcscmp(entry.cFileName, L".pragtical-rt-install")) continue;
    Path source, destination;
    if (entry.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT) {
      SetLastError(ERROR_NOT_SUPPORTED);
      ok = FALSE;
    } else if (!join(source, from, entry.cFileName) || (to && !join(destination, to, entry.cFileName))) {
      ok = FALSE;
    } else if (entry.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
      ok = walk_tree(source, to ? destination : NULL, FALSE);
    } else if (to) {
      ok = CopyFileW(source, destination, TRUE);
    } else {
      ok = DeleteFileW(source);
    }
  } while (ok && FindNextFileW(search, &entry));
  DWORD error = GetLastError();
  FindClose(search);
  if (!ok || error != ERROR_NO_MORE_FILES) {
    SetLastError(error);
    return FALSE;
  }
  return to != NULL || retain_marker || RemoveDirectoryW(from);
}

static BOOL owned_app(const wchar_t *directory) {
  Path marker;
  return is_directory(directory) && join(marker, directory, L".pragtical-rt-install") && is_file(marker);
}

static BOOL mark_app(const wchar_t *directory) {
  Path marker;
  if (!join(marker, directory, L".pragtical-rt-install")) return FALSE;
  HANDLE file = CreateFileW(marker, GENERIC_WRITE, 0, NULL, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, NULL);
  return file != INVALID_HANDLE_VALUE && CloseHandle(file);
}

static BOOL remove_app(const wchar_t *directory) {
  if (GetFileAttributesW(directory) == INVALID_FILE_ATTRIBUTES) return GetLastError() == ERROR_FILE_NOT_FOUND;
  if (!owned_app(directory)) {
    SetLastError(ERROR_ACCESS_DENIED);
    return FALSE;
  }
  Path marker;
  if (!join(marker, directory, L".pragtical-rt-install") || !walk_tree(directory, NULL, TRUE) ||
      !DeleteFileW(marker)) return FALSE;
  if (RemoveDirectoryW(directory)) return TRUE;
  DWORD error = GetLastError();
  mark_app(directory);
  SetLastError(error);
  return FALSE;
}

static BOOL write_shortcut(const wchar_t *path, const wchar_t *target, const wchar_t *arguments) {
  HRESULT result = CoInitializeEx(NULL, COINIT_APARTMENTTHREADED);
  if (FAILED(result)) return FALSE;
  IShellLinkW *link = NULL;
  IPersistFile *persist = NULL;
  result = CoCreateInstance(&CLSID_ShellLink, NULL, CLSCTX_INPROC_SERVER, &IID_IShellLinkW, (void **)&link);
  if (SUCCEEDED(result)) result = IShellLinkW_SetPath(link, target);
  if (SUCCEEDED(result)) result = IShellLinkW_SetArguments(link, arguments);
  if (SUCCEEDED(result)) result = IShellLinkW_SetIconLocation(link, target, 0);
  if (SUCCEEDED(result)) result = IShellLinkW_QueryInterface(link, &IID_IPersistFile, (void **)&persist);
  if (SUCCEEDED(result)) result = IPersistFile_Save(persist, path, TRUE);
  if (persist) IPersistFile_Release(persist);
  if (link) IShellLinkW_Release(link);
  CoUninitialize();
  if (FAILED(result)) SetLastError((DWORD)result);
  return SUCCEEDED(result);
}

static BOOL shortcut_points_to(const wchar_t *path, const wchar_t *target) {
  if (!is_file(path) || FAILED(CoInitializeEx(NULL, COINIT_APARTMENTTHREADED))) return FALSE;
  IShellLinkW *link = NULL;
  IPersistFile *persist = NULL;
  Path linked_target = {0};
  HRESULT result = CoCreateInstance(&CLSID_ShellLink, NULL, CLSCTX_INPROC_SERVER, &IID_IShellLinkW, (void **)&link);
  if (SUCCEEDED(result)) result = IShellLinkW_QueryInterface(link, &IID_IPersistFile, (void **)&persist);
  if (SUCCEEDED(result)) result = IPersistFile_Load(persist, path, STGM_READ);
  if (SUCCEEDED(result)) result = IShellLinkW_GetPath(link, linked_target, MAX_PATH, NULL, SLGP_RAWPATH);
  if (persist) IPersistFile_Release(persist);
  if (link) IShellLinkW_Release(link);
  CoUninitialize();
  return result == S_OK && !_wcsicmp(linked_target, target);
}

static LONG register_uninstall(const wchar_t *key_path, const wchar_t *helper,
                               const wchar_t *root, const wchar_t *name, BOOL test) {
  HKEY key;
  LONG result = RegCreateKeyExW(HKEY_CURRENT_USER, key_path, 0, NULL, 0, KEY_SET_VALUE, NULL, &key, NULL);
  if (result != ERROR_SUCCESS) return result;
  wchar_t args[MAX_PATH + 24];
  wsprintfW(args, L"\"%s\" %s", helper, test ? L"--remove-test" : L"--remove");
  const wchar_t *fields[] = { L"DisplayName", L"DisplayIcon", L"InstallLocation", L"UninstallString" };
  const wchar_t *values[] = { name, helper, root, args };
  for (size_t index = 0; index < sizeof(fields) / sizeof(fields[0]) && result == ERROR_SUCCESS; index++) {
    DWORD size = (DWORD)((wcslen(values[index]) + 1) * sizeof(wchar_t));
    result = RegSetValueExW(key, fields[index], 0, REG_SZ, (const BYTE *)values[index], size);
  }
  RegCloseKey(key);
  return result;
}

static BOOL install(const wchar_t *module, const wchar_t *root, const wchar_t *app,
                    const wchar_t *shortcut, const wchar_t *legacy_shortcut,
                    const wchar_t *key_path, const wchar_t *display_name, BOOL test) {
  Path source, pending, previous, helper, helper_new, editor, ppm;
  size_t len = wcslen(module);
  if (len >= MAX_PATH) return FALSE;
  wcscpy(source, module);
  wchar_t *separator = wcsrchr(source, L'\\');
  if (!separator) return FALSE;
  wcscpy(separator + 1, L"");
  if (wcslen(source) + wcslen(L"payload") >= MAX_PATH) return FALSE;
  wcscat(source, L"payload");
  if (!join(editor, source, L"pragtical.exe") || !is_file(editor) ||
      !join(ppm, source, L"data\\plugins\\plugin_manager\\ppm.arm-windows.exe") || !is_file(ppm) ||
      !join(pending, root, L"app.new") || !join(previous, root, L"app.old") ||
      !join(helper, root, L"maintenance.exe") || !join(helper_new, root, L"maintenance.new.exe")) return FALSE;
  if (!test && GetFileAttributesW(shortcut) != INVALID_FILE_ATTRIBUTES &&
      !shortcut_points_to(shortcut, helper)) {
    SetLastError(ERROR_ALREADY_EXISTS);
    return FALSE;
  }

  if (GetFileAttributesW(app) == INVALID_FILE_ATTRIBUTES && owned_app(previous) &&
      !MoveFileExW(previous, app, MOVEFILE_WRITE_THROUGH)) return FALSE;
  BOOL updating = GetFileAttributesW(app) != INVALID_FILE_ATTRIBUTES;
  if (updating && !owned_app(app)) {
    SetLastError(ERROR_ACCESS_DENIED);
    return FALSE;
  }
  if (!remove_app(pending) || !remove_app(previous) || !CreateDirectoryW(pending, NULL)) return FALSE;
  if (!mark_app(pending)) {
    DWORD error = GetLastError();
    RemoveDirectoryW(pending);
    SetLastError(error);
    return FALSE;
  }
  if (!walk_tree(source, pending, FALSE)) goto discard;
  if (GetFileAttributesW(helper_new) != INVALID_FILE_ATTRIBUTES &&
      (!is_file(helper_new) || !DeleteFileW(helper_new))) goto discard;
  if (!CopyFileW(module, helper_new, TRUE)) goto discard;
  if (!MoveFileExW(helper_new, helper, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
    DWORD error = GetLastError();
    DeleteFileW(helper_new);
    SetLastError(error);
    goto discard;
  }
  if (!write_shortcut(shortcut, helper, test ? L"--launch-test" : L"--launch")) goto discard;
  LONG registry = register_uninstall(key_path, helper, root, display_name, test);
  if (registry != ERROR_SUCCESS) {
    SetLastError((DWORD)registry);
    goto discard;
  }
  if (updating && !MoveFileExW(app, previous, MOVEFILE_WRITE_THROUGH)) goto discard;
  if (!MoveFileExW(pending, app, MOVEFILE_WRITE_THROUGH)) {
    DWORD error = GetLastError();
    if (updating) MoveFileExW(previous, app, MOVEFILE_WRITE_THROUGH);
    SetLastError(error);
    goto discard;
  }
  if (updating) remove_app(previous);
  if (!test && _wcsicmp(shortcut, legacy_shortcut) && shortcut_points_to(legacy_shortcut, helper)) {
    DeleteFileW(legacy_shortcut);
  }
  return TRUE;

discard: {
    DWORD error = GetLastError();
    remove_app(pending);
    SetLastError(error);
    return FALSE;
  }
}

static int launch(const wchar_t *app, const wchar_t *profile) {
  Path editor, ca;
  if (!owned_app(app) || !join(editor, app, L"pragtical.exe") || !join(ca, app, L"data\\cacert.pem") ||
      !SetEnvironmentVariableW(L"PRAGTICAL_USERDIR", profile) ||
      !SetEnvironmentVariableW(L"PPM_CERTS", ca)) return 1;
  STARTUPINFOW startup = {0};
  PROCESS_INFORMATION child = {0};
  startup.cb = sizeof(startup);
  if (!CreateProcessW(editor, NULL, NULL, NULL, FALSE, 0, NULL, profile, &startup, &child)) return 1;
  CloseHandle(child.hThread);
  DWORD status = 1;
  if (WaitForSingleObject(child.hProcess, INFINITE) == WAIT_OBJECT_0) GetExitCodeProcess(child.hProcess, &status);
  CloseHandle(child.hProcess);
  return (int)status;
}

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE previous, PWSTR command, int show) {
  (void)instance; (void)previous; (void)command; (void)show;
  Path local, programs, root, app, profile, lock_path, shortcut, legacy_shortcut, module, key_path;
  int argc;
  wchar_t **argv = CommandLineToArgvW(GetCommandLineW(), &argc);
  if (!argv) return 1;
  BOOL test_install = argc == 2 && !wcscmp(argv[1], L"--install-test");
  BOOL test_remove = argc == 2 && !wcscmp(argv[1], L"--remove-test");
  BOOL test_launch = argc == 2 && !wcscmp(argv[1], L"--launch-test");
  BOOL launching = test_launch || (argc == 2 && !wcscmp(argv[1], L"--launch"));
  BOOL removing = test_remove || (argc == 2 && !wcscmp(argv[1], L"--remove"));
  BOOL testing = test_install || test_remove || test_launch;
  BOOL valid = argc == 1 || testing || launching || removing;
  LocalFree(argv);
  if (!valid) return 2;
  if (!testing && !launching && MessageBoxW(NULL,
      removing ? L"Remove the installed editor? Your user profile will be kept." :
        L"Install or update the editor for this Windows account?",
      DISPLAY_NAME, MB_OKCANCEL | MB_ICONQUESTION) != IDOK) return 2;

  const wchar_t *name = testing ? PRODUCT_NAME L" Validation" : PRODUCT_NAME;
  const wchar_t *display_name = testing ? name : DISPLAY_NAME;
  const wchar_t *link = testing ? PRODUCT_NAME L" Validation.lnk" : DISPLAY_NAME L".lnk";
  DWORD module_len = GetModuleFileNameW(NULL, module, MAX_PATH);
  if (!module_len || module_len >= MAX_PATH ||
      FAILED(SHGetFolderPathW(NULL, CSIDL_LOCAL_APPDATA, NULL, SHGFP_TYPE_CURRENT, local)) ||
      FAILED(SHGetFolderPathW(NULL, CSIDL_PROGRAMS, NULL, SHGFP_TYPE_CURRENT, programs)) ||
      !join(root, local, name) || !join(app, root, L"app") || !join(profile, root, L"user") ||
      !join(lock_path, root, L"installation.lock") || !join(shortcut, programs, link) ||
      !join(legacy_shortcut, programs, PRODUCT_NAME L".lnk") ||
      !join(key_path, L"Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall", name)) return 1;
  if (launching || removing) {
    if (!is_directory(root) || !is_directory(profile) || !is_file(lock_path)) return 1;
  } else if (!ensure_directory(root) || !ensure_directory(profile)) {
    return 1;
  }
  HANDLE lock = CreateFileW(lock_path, launching ? GENERIC_READ : GENERIC_READ | GENERIC_WRITE,
    launching ? FILE_SHARE_READ : 0, NULL, launching || removing ? OPEN_EXISTING : OPEN_ALWAYS,
    FILE_ATTRIBUTE_NORMAL | FILE_FLAG_OPEN_REPARSE_POINT, NULL);
  if (lock == INVALID_HANDLE_VALUE) {
    if (!testing) MessageBoxW(NULL, L"Close the running editor or installer and repeat the operation.", DISPLAY_NAME, MB_ICONERROR);
    return 1;
  }
  BY_HANDLE_FILE_INFORMATION lock_info;
  if (!GetFileInformationByHandle(lock, &lock_info) || (lock_info.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)) {
    CloseHandle(lock);
    return 1;
  }
  int status;
  if (launching) {
    status = launch(app, profile);
  } else if (removing) {
    Path pending, previous;
    status = join(pending, root, L"app.new") && join(previous, root, L"app.old") &&
      remove_app(pending) && remove_app(previous) && remove_app(app) ? 0 : 1;
    if (!status && is_file(shortcut) && !DeleteFileW(shortcut)) status = 1;
    if (!status) {
      LONG registry = RegDeleteKeyW(HKEY_CURRENT_USER, key_path);
      if (registry != ERROR_SUCCESS && registry != ERROR_FILE_NOT_FOUND) status = 1;
    }
  } else {
    status = install(module, root, app, shortcut, legacy_shortcut, key_path, display_name, testing) ? 0 : 1;
  }
  DWORD error = GetLastError();
  CloseHandle(lock);
  if (!testing && !launching) {
    if (status) {
      wchar_t message[180];
      wsprintfW(message, L"The operation did not finish (Windows error %lu). Your user profile was kept.", error);
      MessageBoxW(NULL, message, DISPLAY_NAME, MB_ICONERROR);
    } else {
      MessageBoxW(NULL, removing ? L"The editor was removed. Your user profile was kept." :
        L"The editor is ready. Open it from the Start menu.", DISPLAY_NAME, MB_ICONINFORMATION);
    }
  }
  return status;
}
