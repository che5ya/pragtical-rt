@echo off
setlocal
pushd "%~dp0" || exit /b 1
echo Q: Quick runtime and editor checks
echo F: Full editor test, including a four-hour soak
choice /C QF /N /M "Choose Q or F: "
if errorlevel 255 goto aborted
if not errorlevel 1 goto aborted
if errorlevel 2 (
  set "M8_MODE=full"
) else (
  set "M8_MODE=quick"
)

set "REPORT=m7-m8-validation.txt"
> "%REPORT%" echo Pragtical RT M7 runtime and M8 editor validation
>> "%REPORT%" ver
>> "%REPORT%" echo Processor: %PROCESSOR_ARCHITECTURE%
>> "%REPORT%" echo Mode: %M8_MODE%
pragtical.com --version >> "%REPORT%" 2>&1
if exist "evidence\m8-editor-results.txt" del /q "evidence\m8-editor-results.txt"

echo Checking the M7 Rust runtime...
m7-rust-smoke.exe >> "%REPORT%" 2>&1
set "M7_EXIT=%ERRORLEVEL%"
>> "%REPORT%" echo M7 RUNTIME EXIT %M7_EXIT%

echo Running the M8 editor checks. Keep the device awake.
m8-observer.exe %M8_MODE% >> "%REPORT%" 2>&1
set "M8_EXIT=%ERRORLEVEL%"
if exist "evidence\m8-editor-results.txt" type "evidence\m8-editor-results.txt" >> "%REPORT%"
>> "%REPORT%" echo M8 OBSERVER EXIT %M8_EXIT%

echo Report: "%CD%\%REPORT%"
echo M7 runtime exit %M7_EXIT%, M8 observer exit %M8_EXIT%.
pause
popd
if not "%M7_EXIT%"=="0" exit /b %M7_EXIT%
exit /b %M8_EXIT%

:aborted
popd
exit /b 2
