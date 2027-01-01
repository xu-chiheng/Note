@echo off

@set PATH="%CYGWIN_DIR%\bin";%PATH%

@REM Visual Studio 2026 Enterprise
@REM https://learn.microsoft.com/en-us/visualstudio/releases/2026/release-history
@REM Stable	18.13.2	December 16, 2026	
@start mintty.exe --exec bash -i -c ^
'time_command windows_download_executable_from_url_and_execute vs2026_enterprise.exe ^
https://download.visualstudio.microsoft.com/download/pr/9c7f87fc-cb71-46b9-8031-d25fdb20ff5a/664800fba6dedc9621e2598bbf9896f23743070060ee1e54f48be71fd6fada7d/vs_Enterprise.exe ^
--layout vs2026 --all --arch all --lang en-US; read;'
