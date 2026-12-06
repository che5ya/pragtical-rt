@echo off
setlocal
pushd "%~dp0" || exit /b 1
set "M5_REPORT=m5-validation.txt"
> "%M5_REPORT%" echo Pragtical RT M5 ChatGPT plan validation
>> "%M5_REPORT%" ver
pragtical.com --version >> "%M5_REPORT%" 2>&1
pragtical.com test "evidence\m5" >> "%M5_REPORT%" 2>&1
set "M5_EXIT=%ERRORLEVEL%"
>> "%M5_REPORT%" echo AUTOMATED TEST EXIT %M5_EXIT%
if not "%M5_EXIT%"=="0" goto done
echo In the editor use Ctrl+Shift+P, then ChatGPT Plan: Continue with ChatGPT.
echo Approve in the system browser, choose a model, and send a short message.
echo Use ChatGPT Plan: Sign Out to test revocation after the reply.
set "PRAGTICAL_RT_M5_VALIDATION=1"
start "" /wait "%CD%\pragtical.exe" smoke-project
>> "%M5_REPORT%" echo GUI EXIT %ERRORLEVEL%
:done
echo Share this report if you want the results reviewed:
echo "%CD%\%M5_REPORT%"
pause
popd
exit /b %M5_EXIT%
