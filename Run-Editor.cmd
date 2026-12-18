@echo off
rem 편집기 실행: Run-Editor.cmd [hub|scenario|world|map|unit|skill|rules] [-- 추가 인자]
set G=%GODOT%
if "%G%"=="" set G=godot
set S=%1
if "%S%"=="" set S=hub
if "%S%"=="hub" (set SC=res://scenes/editor/editor_hub.tscn) else if "%S%"=="map" (set SC=res://scenes/editor/map_editor.tscn) else (set SC=res://scenes/editor/%S%_editor.tscn)
start "" "%G%" --path "%~dp0" --resolution 1600x900 %SC% %2 %3 %4 %5
