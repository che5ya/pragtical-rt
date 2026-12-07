@echo off
setlocal DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
set "REPORT=%CD%\winrt-luajit-validation.txt"
set "LUA_PATH=.\?.lua;.\?\init.lua"
set "RESULT=0"
> "%REPORT%" echo Windows RT ARM32 LuaJIT validation
>> "%REPORT%" ver

luajit.exe -v >> "%REPORT%" 2>&1
if errorlevel 1 set "RESULT=1"
call :check VM vm.lua
call :check FFI ffi.lua ".\ffi-fixture.dll"
call :check JIT trace.lua
>> "%REPORT%" echo LuaJIT validation exit: %RESULT%
if /i not "%~1"=="--no-pause" (
  type "%REPORT%"
  pause
)
popd
exit /b %RESULT%

:check
echo Checking LuaJIT %~1...
luajit.exe "%~2" %3 >> "%REPORT%" 2>&1
set "CODE=%ERRORLEVEL%"
>> "%REPORT%" echo %~1 exit: %CODE%
if not "%CODE%"=="0" set "RESULT=1"
exit /b 0
