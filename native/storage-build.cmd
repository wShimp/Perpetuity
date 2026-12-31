@echo off
setlocal
pushd "%~dp0" || exit /b 1
if not defined VSCMD_VER (
  call "%ProgramFiles(x86)%\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"
  if errorlevel 1 goto failed
)
if not exist "..\build" mkdir "..\build"
if not exist "..\release\plugins" mkdir "..\release\plugins"
set "OPTS=/nologo /std:c++20 /O2 /MT /EHsc /permissive- /W4 /WX /GS /utf-8 /Iinclude /Fo..\build\"
cl %OPTS% /DNDEBUG /LD PerpetuityStorage.cpp /link /DYNAMICBASE /NXCOMPAT /INCREMENTAL:NO /OPT:REF /OPT:ICF /Brepro /OUT:..\release\plugins\PerpetuityStorage.asi /IMPLIB:..\build\PerpetuityStorage.lib
if errorlevel 1 goto failed
cl %OPTS% storage-tests.cpp /Fe..\build\storage-tests.exe /link /INCREMENTAL:NO /Brepro
if errorlevel 1 goto failed
"..\build\storage-tests.exe"
if errorlevel 1 goto failed
popd
exit /b 0
:failed
popd
exit /b 1
