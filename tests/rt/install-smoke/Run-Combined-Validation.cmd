@echo off
setlocal DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
set "RT_VALIDATION_REPORT=%CD%\winrt-install-validation.txt"
> "%RT_VALIDATION_REPORT%" echo Pragtical Windows RT ARM32 combined validation
if errorlevel 1 goto report_failed
set "RESULT=0"

call :run LuaJIT --no-pause LuaJIT
call :run Lua54 --automatic "Lua 5.4"
>> "%RT_VALIDATION_REPORT%" echo Combined exit: %RESULT%
echo Report: "%RT_VALIDATION_REPORT%"
if /i not "%~1"=="--no-pause" pause
popd
exit /b %RESULT%

:run
echo Running %~3 validation...
>> "%RT_VALIDATION_REPORT%" echo [%~3]
call "%~1\Run-Install-Validation.cmd" %~2
set "EDITION_EXIT=%ERRORLEVEL%"
>> "%RT_VALIDATION_REPORT%" echo %~3 exit: %EDITION_EXIT%
echo %~3 exit: %EDITION_EXIT%
if not "%EDITION_EXIT%"=="0" set "RESULT=1"
exit /b 0

:report_failed
echo Could not write "%RT_VALIDATION_REPORT%".
if /i not "%~1"=="--no-pause" pause
popd
exit /b 1
