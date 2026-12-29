@echo off
rem Compiles WindowCaptureTest.exe into the Executables folder.
rem Add the word test to also compile and run the automatic tests (about 2 minutes).
setlocal
set "HERE=%~dp0"
set "PB=C:\Program Files\PureBasic\Compilers\pbcompilerc.exe"
if not exist "%PB%" echo PureBasic wasn't found: "%PB%" & exit /b 1
if not exist "%HERE%Executables" mkdir "%HERE%Executables"
"%PB%" "%HERE%WindowCaptureTest.pb" /OPTIMIZER /THREAD /DPIAWARE /XP /OUTPUT "%HERE%Executables\WindowCaptureTest.exe"
if errorlevel 1 exit /b 1
if /i not "%~1"=="test" exit /b 0
"%PB%" "%HERE%Tests\TestWindowCapture.pb" /CONSOLE /OPTIMIZER /THREAD /DPIAWARE /OUTPUT "%HERE%Tests\TestWindowCapture.exe"
if errorlevel 1 exit /b 1
"%HERE%Tests\TestWindowCapture.exe"
exit /b %ERRORLEVEL%
