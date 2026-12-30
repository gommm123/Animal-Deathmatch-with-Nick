@echo off
call "C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat" > nul
cd /d "%~dp0"
cl /nologo /O2 /EHsc /D_CRT_SECURE_NO_WARNINGS fix_skin.cpp /Fe:fix_skin.exe /Fo:%TEMP%\fix_skin.obj
