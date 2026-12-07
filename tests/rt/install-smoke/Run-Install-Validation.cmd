@echo off
setlocal DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
if not exist "Validation-Profile.cmd" goto profile_failed
set "RT_PRODUCT="
call Validation-Profile.cmd
if not defined RT_PRODUCT goto profile_failed
set "REPORT=%CD%\winrt-install-validation.txt"
if defined RT_VALIDATION_REPORT set "REPORT=%RT_VALIDATION_REPORT%"
set "INSTALL=%LOCALAPPDATA%\%RT_PRODUCT% Validation"
set "APP=%INSTALL%\app"
set "PRAGTICAL_USERDIR=%INSTALL%\user"
set "PPM_CERTS=%APP%\data\cacert.pem"
set "UNINSTALL=HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\%RT_PRODUCT% Validation"
set "RESULT=0"

if not defined RT_VALIDATION_REPORT type nul > "%REPORT%"
>> "%REPORT%" echo %RT_PRODUCT% Windows RT ARM32 installation validation
>> "%REPORT%" ver
>> "%REPORT%" echo Processor: %PROCESSOR_ARCHITECTURE%
if exist "evidence\luajit\Run-LuaJIT-Validation.cmd" (
  call "evidence\luajit\Run-LuaJIT-Validation.cmd" --no-pause
  if errorlevel 1 set "RESULT=1"
  type "evidence\luajit\winrt-luajit-validation.txt" >> "%REPORT%" 2>&1
)
echo Installing a separate validation copy...
start "" /wait setup.exe --install-test
if errorlevel 1 goto install_failed
reg query "%UNINSTALL%" /v UninstallString >> "%REPORT%" 2>&1
if errorlevel 1 goto install_failed
> "%PRAGTICAL_USERDIR%\validation-marker.txt" echo Pragtical validation profile
if errorlevel 1 goto install_failed
start "" /wait setup.exe --install-test
if errorlevel 1 goto install_failed
findstr /x /c:"Pragtical validation profile" "%PRAGTICAL_USERDIR%\validation-marker.txt" >> "%REPORT%" 2>&1
if errorlevel 1 goto install_failed
>> "%REPORT%" echo PASS per-user install, registry entry and reinstall retaining the profile

"%APP%\pragtical.com" --version >> "%REPORT%" 2>&1
if errorlevel 1 goto install_failed
echo Running the editor and PPM checks. The HTTPS checks use public endpoints.
for %%T in ("%CD%\evidence\tests\*.lua") do (
  >> "%REPORT%" echo Running %%~nxT...
  "%APP%\pragtical.com" test "%%~fT" >> "%REPORT%" 2>&1
  if errorlevel 1 set "RESULT=1"
)

if /i "%~1"=="--automatic" (
  >> "%REPORT%" echo Manual editor checks skipped for the Lua 5.4 comparison
  goto remove_validation
)
if "%RT_AI%"=="1" echo In the editor, open Assistant and send a short prompt using your preferred OpenAI sign-in method.
echo In the editor, open both sample tabs, search for RT_SMOKE_FIND, then type, save and reopen a Korean-named file.
echo Open the Plugin Manager once. Close the editor when finished.
start "" /wait "%APP%\pragtical.exe" "%CD%\smoke-project"
set "EDITOR_EXIT=%ERRORLEVEL%"
>> "%REPORT%" echo GUI exit code: %EDITOR_EXIT%
if not "%EDITOR_EXIT%"=="0" set "RESULT=1"
choice /c YN /n /m "Did the manual editor checks pass? [Y/N] "
if "%ERRORLEVEL%"=="1" (
  >> "%REPORT%" echo Manual editor checks PASS by user confirmation
) else (
  >> "%REPORT%" echo Manual editor checks FAIL or incomplete
  set "RESULT=1"
)
if "%RT_AI%"=="1" call :assistant_result

:remove_validation
start "" /wait setup.exe --remove-test
if errorlevel 1 goto remove_failed
if exist "%APP%\pragtical.exe" goto remove_failed
reg query "%UNINSTALL%" /v UninstallString > nul 2>&1
if not errorlevel 1 goto remove_failed
findstr /x /c:"Pragtical validation profile" "%PRAGTICAL_USERDIR%\validation-marker.txt" >> "%REPORT%" 2>&1
if errorlevel 1 goto remove_failed
>> "%REPORT%" echo PASS validation copy removed and profile retained
goto finish

:assistant_result
choice /c YNS /n /m "Did the OpenAI prompt get a reply? [Y/N/S=Skipped] "
set "ASSISTANT_RESULT=%ERRORLEVEL%"
if "%ASSISTANT_RESULT%"=="3" (
  >> "%REPORT%" echo OpenAI conversation SKIPPED
) else if "%ASSISTANT_RESULT%"=="1" (
  >> "%REPORT%" echo OpenAI conversation PASS by user confirmation
) else (
  >> "%REPORT%" echo OpenAI conversation FAIL by user confirmation
  set "RESULT=1"
)
exit /b 0

:install_failed
>> "%REPORT%" echo FAIL install, reinstall, registry entry, profile or executable
set "RESULT=1"
goto finish

:remove_failed
>> "%REPORT%" echo FAIL validation removal or profile retention
set "RESULT=1"

:finish
>> "%REPORT%" echo Validation exit: %RESULT%
if not defined RT_VALIDATION_REPORT echo Report: "%REPORT%"
if /i not "%~1"=="--automatic" if /i not "%~1"=="--no-pause" pause
popd
exit /b %RESULT%

:profile_failed
echo Could not load "%CD%\Validation-Profile.cmd".
popd
exit /b 1
