@echo off
rem Strata Terminal: all its config, engine and logs stay in the strata\ folder next to this script
set "STRATA_DATA_DIR=%~dp0strata"
set "LOCALAPPDATA=%~dp0strata\appdata"
set "APPDATA=%~dp0strata\roaming"
"%~dp0strata\terminal\current\bin\strata.cmd" %*
