@echo off
setlocal
REM Install managed dependencies and deploy the renamed provider to the supplied new org.
if "%~1"=="" (
    echo Usage: %~nx0 TARGET_ORG [with-util]
    exit /b 2
)
call "%~dp001_package_dependencies.bat" %*
if errorlevel 1 exit /b 1
call "%~dp020_Deploy_Auth_Provider.bat" "%~1"
if errorlevel 1 exit /b 1
