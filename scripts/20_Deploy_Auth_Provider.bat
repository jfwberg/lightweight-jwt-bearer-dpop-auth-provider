@echo off
setlocal
REM Resolve the project from this file so callers can run from any folder.
cd /d "%~dp0.."
if errorlevel 1 exit /b 1
REM Run after 01_package_dependencies.bat.
if "%~1"=="" (
    echo Usage: %~nx0 TARGET_ORG
    exit /b 2
)
call sf project deploy start --source-dir force-app/package --test-level RunSpecifiedTests --tests JwtBearerDPoPAuthProviderTest --wait 10 --target-org "%~1"
if errorlevel 1 exit /b 1
call sf org assign permset --name "Lightweight_JWT_Bearer_DPoP_Auth_Provider" --target-org "%~1"
if errorlevel 1 exit /b 1
