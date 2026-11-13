@echo off
REM SPDX-FileCopyrightText: 2023 sirinsidiator
REM
REM SPDX-License-Identifier: Artistic-2.0

setlocal EnableDelayedExpansion

set "ESOLUA_ARGS="
set "addonargs=%*"
set "rest=%*"

:parse
if "%rest%"=="" goto parsed
for /f "tokens=1* delims= " %%A in ("%rest%") do (
    set "curarg=%%A"
    set "rest=%%B"
)
if "!curarg!"=="--verbose" SET ESOLUA_ARGS=%ESOLUA_ARGS% -d
if "!curarg!"=="-v" SET ESOLUA_ARGS=%ESOLUA_ARGS% -d
if not "!curarg:~0,8!"=="--speed=" goto parse
set "timescale=!curarg:~8!"
goto parse
:parsed

REM tests run on a virtual clock by default; use --speed=<factor> to slow it down
if not defined timescale set "timescale=inf"
set "ESOLUA_ARGS=-t %timescale% %ESOLUA_ARGS%"

IF NOT "%ESOUI_HOME%"=="" (
    SET ESOLUA_ARGS=%ESOLUA_ARGS% -s %ESOUI_HOME%
)

esolua %ESOLUA_ARGS% -- %~dp0run.lua %addonargs%
