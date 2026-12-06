@echo off
setlocal
pushd "%~dp0" || exit /b 1
set "PRAGTICAL_RT_M4_VALIDATION="
set "M4_REPORT=m4-validation.txt"

> "%M4_REPORT%" echo Pragtical RT M4 validation
>> "%M4_REPORT%" ver
pragtical.com --version >> "%M4_REPORT%" 2>&1
echo Running the automatic tests. The GUI opens after they finish.
pragtical.com test "evidence\m4" >> "%M4_REPORT%" 2>&1
set "M4_AUTO_EXIT=%ERRORLEVEL%"
>> "%M4_REPORT%" echo AUTOMATED TEST EXIT %M4_AUTO_EXIT%
echo Automatic test exit code %M4_AUTO_EXIT%. Details are in %M4_REPORT%.
echo.
echo In Pragtical, enter the session API key, start an Assistant conversation,
echo and select gpt-5.6-luna with API default reasoning. Send this prompt:
echo.
echo Use edit_rt_smoke_pair with state reviewed. Afterward, explain the result in eight short Korean sentences.
echo.
echo Review the two-file diff and choose Allow. Try typing in an untitled
echo editor tab while the response is streaming. Close Pragtical when done.

set "PRAGTICAL_RT_M4_VALIDATION=1"
start "" /wait "%CD%\pragtical.exe" smoke-project
>> "%M4_REPORT%" echo GUI EXIT %ERRORLEVEL%
findstr /B /C:"LIVE FIXTURE EDIT PASS" "%M4_REPORT%" >nul
if errorlevel 1 >> "%M4_REPORT%" echo LIVE FIXTURE EDIT NOT CONFIRMED

if not exist "%SystemRoot%\System32\choice.exe" goto ui_skipped
"%SystemRoot%\System32\choice.exe" /C YNS /N /M "Did typing respond while the reply was streaming? [Y/N/S=skipped] "
if errorlevel 3 goto ui_skipped
if errorlevel 2 goto ui_failed
if errorlevel 1 goto ui_passed
:ui_skipped
>> "%M4_REPORT%" echo LIVE UI DURING STREAM NOT OBSERVED
goto finish
:ui_failed
>> "%M4_REPORT%" echo LIVE UI DURING STREAM FAILED ^(user observation^)
goto finish
:ui_passed
>> "%M4_REPORT%" echo LIVE UI DURING STREAM PASS ^(user observation^)
:finish
echo.
echo Share only this report if you want the results reviewed:
echo "%CD%\%M4_REPORT%"
pause
popd
exit /b %M4_AUTO_EXIT%
