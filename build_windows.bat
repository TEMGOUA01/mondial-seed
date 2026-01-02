@echo off
setlocal

REM Ajouter MinGW au PATH
set PATH=C:\mingw64\bin;%PATH%

REM Configurer les variables d'environnement pour MinGW
set CC=gcc
set CXX=g++

REM Créer le dossier build s'il n'existe pas
if not exist "build\windows" mkdir build\windows

REM Aller dans le dossier build
cd build\windows

REM Configurer avec CMake en utilisant MinGW Makefiles (pointe vers le dossier windows)
cmake -G "MinGW Makefiles" ..\..\windows

REM Construire
make -j4

REM Retourner au dossier racine
cd ..\..

echo Construction terminée !
pause
