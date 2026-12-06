@echo off
setlocal
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0dev.ps1" check
set "check_result=%errorlevel%"
echo.
if not "%check_result%"=="0" (
    echo CHECK FAILED. See the diagnostic messages above.
) else (
    echo CHECK PASSED. To open the local classroom, run:
    echo powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0dev.ps1" serve
    echo Then open http://127.0.0.1:8000/ in your browser.
)
echo.
pause
exit /b %check_result%
