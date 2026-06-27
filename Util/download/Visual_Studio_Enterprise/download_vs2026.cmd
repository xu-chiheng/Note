@echo off

@set PATH="%CYGWIN_DIR%\bin";%PATH%

@REM Visual Studio 2026 Enterprise
@REM https://learn.microsoft.com/en-us/visualstudio/releases/2026/release-history
@REM Stable	18.7.2	June 23, 2026
@start mintty.exe --exec bash -i -c ^
'time_command windows_download_executable_from_url_and_execute vs2026_enterprise.exe ^
https://download.visualstudio.microsoft.com/download/pr/4c1645e2-fb0d-4889-a6b9-3fb6fd3a782f/a3e67e8b44848042bf6c82130772e2089f3aa18dc3257de97ed6a9e2b69d3916/vs_Enterprise.exe ^
--layout vs2026 --all --arch all --lang en-US; read;'
