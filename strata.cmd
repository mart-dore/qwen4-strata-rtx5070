@echo off
rem Strata Terminal: toute sa config, son moteur et ses journaux restent dans le dossier strata\ a cote
set "STRATA_DATA_DIR=%~dp0strata"
set "LOCALAPPDATA=%~dp0strata\appdata"
set "APPDATA=%~dp0strata\roaming"
"%~dp0strata\terminal\current\bin\strata.cmd" %*
