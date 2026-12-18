@echo off
cd /d "%~dp0"
rem Godot 4.7.2 실행 파일 경로. 다른 곳에 있으면 환경 변수 GODOT 에 적는다.
if "%GODOT%"=="" set GODOT=godot
start "" "%GODOT%" --path . res://scenes/world.tscn
