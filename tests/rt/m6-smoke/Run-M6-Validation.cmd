@echo off
setlocal
pushd "%~dp0" || exit /b 1
set "M6_REPORT=m6-validation.txt"
> "%M6_REPORT%" echo Pragtical RT M6 Cursor Cloud Agents validation
>> "%M6_REPORT%" ver
pragtical.com --version >> "%M6_REPORT%" 2>&1
pragtical.com test "evidence\m6" >> "%M6_REPORT%" 2>&1
set "M6_EXIT=%ERRORLEVEL%"
>> "%M6_REPORT%" echo AUTOMATED TEST EXIT %M6_EXIT%
if not "%M6_EXIT%"=="0" goto done
echo Open Tools - Assistant - Cursor Cloud Workspace.
echo Follow the steps in README-M6.txt. Close the editor to test job recovery.
set "PRAGTICAL_RT_M6_VALIDATION=1"
start "" /wait "%CD%\pragtical.exe" smoke-project
set "M6_EXIT=%ERRORLEVEL%"
>> "%M6_REPORT%" echo GUI EXIT %M6_EXIT%
if not "%M6_EXIT%"=="0" goto done
choice /C YN /N /M "Reopen to validate the saved job? (Y/N) "
if not "%ERRORLEVEL%"=="1" goto done
echo Re-enter the key, then use Refresh Job and Review Result.
set "PRAGTICAL_RT_M6_VALIDATION=2"
start "" /wait "%CD%\pragtical.exe" smoke-project
set "M6_EXIT=%ERRORLEVEL%"
>> "%M6_REPORT%" echo RECOVERY GUI EXIT %M6_EXIT%
:done
echo Send the single report:
echo "%CD%\%M6_REPORT%"
pause
popd
exit /b %M6_EXIT%
