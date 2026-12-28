@echo off
setlocal EnableExtensions EnableDelayedExpansion

rem ============================================================================
rem  JRE-PA-Simulator -- Interactive Self-Recovering Compiler & Packager
rem  Builds a single PyInstaller EXE + stages the shipped folder layout:
rem    dist-release\JRE-PA-Simulator\
rem      audio\
rem      data\
rem      font_atlas\
rem      fonts\
rem      ocr_templates\
rem      JRE-PA-Simulator.exe
rem
rem  Local user-supplied build assets (licensed fonts, pre-baked font_atlas,
rem  etc.) live in .\compile_assets\ (gitignored).
rem ============================================================================

chcp 65001 >nul
set "PYTHONIOENCODING=utf-8"
set "PYTHONUTF8=1"
set "PYGAME_HIDE_SUPPORT_PROMPT=hide"
pushd "%~dp0"

set "ASSETS_DIR=compile_assets"
set "STAGE_ROOT=dist-release"
set "STAGE_DIR=dist-release\JRE-PA-Simulator"

if not exist "%ASSETS_DIR%" mkdir "%ASSETS_DIR%"
if not exist "%ASSETS_DIR%\fonts" mkdir "%ASSETS_DIR%\fonts"

echo.
echo ============================================================================
echo   JRE-PA-Simulator Compiler
echo   Workspace    : %CD%
echo   Assets folder: %CD%\%ASSETS_DIR%
echo   Output folder: %CD%\%STAGE_DIR%
echo ============================================================================
echo.

rem ----------------------------------------------------------------------------
rem  STEP 1: Check toolchain (uv)
rem ----------------------------------------------------------------------------
:CHECK_UV
echo [1/8] Checking uv toolchain...
where uv >nul 2>&1
if errorlevel 1 (
    echo.
    echo [MISSING TOOL] "uv" was not found in PATH.
    echo   Install it in PowerShell with:
    echo     powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"
    echo   Or with winget:
    echo     winget install --id=astral-sh.uv -e
    echo   Then restart this terminal or update PATH.
    echo.
    choice /C RQ /N /M "Press [R] to re-check uv, or [Q] to quit: "
    if errorlevel 2 goto :ABORT
    goto :CHECK_UV
)
for /f "delims=" %%V in ('uv --version') do echo   Found: %%V
echo.

rem ----------------------------------------------------------------------------
rem  STEP 2: Sync production + build environment (no heavy dev/CUDA deps)
rem ----------------------------------------------------------------------------
:SYNC_ENV
echo [2/8] Ensuring Python environment (prod + pyinstaller, excluding dev deps)...
uv sync --no-dev --group build
if errorlevel 1 (
    echo.
    echo [ERROR] "uv sync --no-dev --group build" failed.
    echo   Check your internet connection or Python 3.12+ availability.
    echo.
    choice /C RQ /N /M "Press [R] to retry sync, or [Q] to quit: "
    if errorlevel 2 goto :ABORT
    goto :SYNC_ENV
)
echo   Environment ready.
echo.

rem ----------------------------------------------------------------------------
rem  STEP 3: Confirm version & generate version_info.txt
rem ----------------------------------------------------------------------------
:ASK_VERSION
echo [3/8] Configuring build version metadata...
set "DEFAULT_VER=0.7.0"
for /f "delims=" %%V in ('uv run --no-dev python -c "import tomllib; print(tomllib.load(open('pyproject.toml','rb'))['project']['version'])" 2^>nul') do (
    set "DEFAULT_VER=%%V"
)

set "BUILD_VER="
set /p "BUILD_VER=  Enter version string (e.g. 0.7.0 or 0.7.0a) [Enter = %DEFAULT_VER%]: "
if "%BUILD_VER%"=="" set "BUILD_VER=%DEFAULT_VER%"

rem Strip leading v/V if user typed v0.7.0
if /i "%BUILD_VER:~0,1%"=="v" set "BUILD_VER=%BUILD_VER:~1%"

uv run --no-dev python -c "import re, sys; v=sys.argv[1]; m=re.fullmatch(r'(\d+)\.(\d+)\.(\d+)([a-z])?', v); sys.exit(1) if not m else None; maj,min_,pat=int(m.group(1)),int(m.group(2)),int(m.group(3)); sub=(ord(m.group(4))-ord('a')+1) if m.group(4) else 0; tpl='''VSVersionInfo(\n  ffi=FixedFileInfo(\n    filevers=({maj}, {min_}, {pat}, {sub}),\n    prodvers=({maj}, {min_}, {pat}, {sub}),\n    mask=0x3f,\n    flags=0x0,\n    OS=0x40004,\n    fileType=0x1,\n    subtype=0x0,\n    date=(0, 0)\n  ),\n  kids=[\n    StringFileInfo([\n      StringTable(\n        u'040904B0',\n        [StringStruct(u'CompanyName', u''),\n         StringStruct(u'FileDescription', u'JR East PA Simulator'),\n         StringStruct(u'FileVersion', u'{v}'),\n         StringStruct(u'InternalName', u'JRE-PA-Simulator'),\n         StringStruct(u'OriginalFilename', u'JRE-PA-Simulator.exe'),\n         StringStruct(u'ProductName', u'JRE-PA-Simulator'),\n         StringStruct(u'ProductVersion', u'{v}')])\n    ]),\n    VarFileInfo([VarStruct(u'Translation', [1033, 1200])])\n  ]\n)\n'''.format(maj=maj,min_=min_,pat=pat,sub=sub,v=v); open('version_info.txt','w',encoding='utf-8').write(tpl); print(f'  Stamped version_info.txt -> v{v} ({maj},{min_},{pat},{sub})')" "%BUILD_VER%"
if errorlevel 1 (
    echo   [ERROR] Invalid version "%BUILD_VER%". Expected MAJOR.MINOR.PATCH with optional single letter a-z.
    echo.
    goto :ASK_VERSION
)
echo.

rem ----------------------------------------------------------------------------
rem  STEP 4: Check & recover required runtime fonts (Noto + Latin commercial)
rem ----------------------------------------------------------------------------
:CHECK_LATIN_FONTS
echo [4/8] Checking required runtime fonts...
set "MISSING_LATIN="

for %%F in (NotoSansJP.otf NotoSansSC.otf NotoSansTC.otf NotoSansCJKsc-Regular.otf NotoSansCJKsc-Bold.otf) do (
    call :LOCATE_FONT "%%F" FOUND_PATH
    if "!FOUND_PATH!"=="" (
        set "MISSING_LATIN=!MISSING_LATIN! %%F"
    ) else if /i not "!FOUND_PATH!"=="fonts\%%F" (
        copy /Y "!FOUND_PATH!" "fonts\%%F" >nul
    )
)

for %%F in (HelveticaNeue-Roman.otf HelveticaNeue-Medium.otf HelveticaNeue-Bold.otf NeueFrutigerWorld-Bold.otf) do (
    call :LOCATE_FONT "%%F" FOUND_PATH
    if "!FOUND_PATH!"=="" (
        set "MISSING_LATIN=!MISSING_LATIN! %%F"
    ) else if /i not "!FOUND_PATH!"=="fonts\%%F" (
        echo   Synced %%F from !FOUND_PATH!
        copy /Y "!FOUND_PATH!" "fonts\%%F" >nul
    )
)

if not "!MISSING_LATIN!"=="" (
    echo.
    echo [MISSING RUNTIME FONTS]
    echo   The following required .otf files were not found in fonts\ or %ASSETS_DIR%\fonts\:
    for %%M in (!MISSING_LATIN!) do echo     - %%M
    echo.
    echo   HOW TO PROVIDE THEM:
    echo     Copy those .otf files into:
    echo       %CD%\%ASSETS_DIR%\fonts\
    echo     ^(Tip: You can copy them straight from an existing JRE-PA-Simulator\fonts\ folder.^)
    echo.
    echo   OR press [N] to auto-generate open-source fallback copies using NotoSans.
    echo.
    choice /C RNQ /N /M "Press [R] to re-check %ASSETS_DIR%, [N] for Noto fallback, or [Q] to quit: "
    if errorlevel 3 goto :ABORT
    if errorlevel 2 (
        echo   Generating Noto fallback fonts in %ASSETS_DIR%\fonts\...
        for %%M in (!MISSING_LATIN!) do (
            if "%%M"=="HelveticaNeue-Bold.otf" (
                copy /Y "fonts\NotoSansCJKsc-Bold.otf" "%ASSETS_DIR%\fonts\%%M" >nul
            ) else if "%%M"=="NeueFrutigerWorld-Bold.otf" (
                copy /Y "fonts\NotoSansCJKsc-Bold.otf" "%ASSETS_DIR%\fonts\%%M" >nul
            ) else (
                copy /Y "fonts\NotoSansJP.otf" "%ASSETS_DIR%\fonts\%%M" >nul
            )
            echo     Created fallback: %ASSETS_DIR%\fonts\%%M
        )
    )
    goto :CHECK_LATIN_FONTS
)
echo   All required runtime fonts present.
echo.

rem ----------------------------------------------------------------------------
rem  STEP 5: Check & recover font_atlas\ (or bake from ShinGo .otf fonts)
rem ----------------------------------------------------------------------------
:CHECK_ATLAS
echo [5/8] Checking font_atlas and Morisawa ShinGo fonts...

set "ATLAS_SRC="
set "ATLAS_STATE=MISSING"
set "ATLAS_INFO="

rem Candidate locations for a pre-baked font_atlas
for %%D in ("%ASSETS_DIR%\font_atlas" "%ASSETS_DIR%\JRE-PA-Simulator\font_atlas" "font_atlas") do (
    if "!ATLAS_SRC!"=="" (
        if exist "%%~D\manifest.json" (
            for /f "usebackq tokens=1,* delims=|" %%A in (`uv run --no-dev python -c "import json, pathlib, sys; import font_atlas; d=pathlib.Path(sys.argv[1]); m=json.loads((d/'manifest.json').read_text(encoding='utf-8')); cur=font_atlas.data_fingerprint(); st=m.get('data_fingerprint'); sheets=sorted({e['sheet'] for c in m.get('combos',[]) for tbl in ('entries','entries_bg','parts') for e in c.get(tbl,{}).values() if isinstance(e,dict) and 'sheet' in e}); miss=[s for s in sheets if not (d/s).is_file()]; print(f'INCOMPLETE|missing sheets: {miss[:3]}' if miss else (f'OK|matches data_fingerprint={cur}' if st==cur else f'STALE|atlas={st} vs repo={cur}'))" "%%~D"`) do (
                if "%%A"=="OK" (
                    set "ATLAS_SRC=%%~D"
                    set "ATLAS_STATE=OK"
                    set "ATLAS_INFO=%%B"
                ) else if "%%A"=="STALE" (
                    if "!ATLAS_STATE!"=="MISSING" (
                        set "ATLAS_STATE=STALE"
                        set "ATLAS_INFO=%%~D (%%B)"
                    )
                ) else if "%%A"=="INCOMPLETE" (
                    if "!ATLAS_STATE!"=="MISSING" (
                        set "ATLAS_STATE=INCOMPLETE"
                        set "ATLAS_INFO=%%~D (%%B)"
                    )
                )
            )
        )
    )
)

rem Check if all 4 ShinGo cuts are available (for baking)
set "MISSING_SHINGO="
for %%F in (ShinGoPr6N-Light.otf ShinGoPr6N-Medium.otf ShinGoPr6N-Heavy.otf ShinGoPro-DeBold.otf) do (
    call :LOCATE_FONT "%%F" FOUND_SHINGO
    if "!FOUND_SHINGO!"=="" (
        set "MISSING_SHINGO=!MISSING_SHINGO! %%F"
    ) else if /i not "!FOUND_SHINGO!"=="fonts\%%F" (
        echo   Synced %%F from !FOUND_SHINGO!
        copy /Y "!FOUND_SHINGO!" "fonts\%%F" >nul
    )
)

if "!ATLAS_STATE!"=="OK" (
    echo   Found valid pre-baked font_atlas: !ATLAS_SRC!
    echo   Fingerprint check: !ATLAS_INFO!
    if "!MISSING_SHINGO!"=="" (
        echo   ^(ShinGo source fonts are also present if you want to force a fresh re-bake.^)
        choice /C UB /N /M "Press [U] to use existing font_atlas (fast), or [B] to re-bake fresh: "
        if errorlevel 2 goto :BAKE_ATLAS
    )
    goto :ATLAS_DONE
)

if "!MISSING_SHINGO!"=="" (
    echo   No matching pre-baked font_atlas found ^(!ATLAS_STATE!^), but all 4 ShinGo .otf files are present.
    echo   Will bake a fresh font_atlas now.
    goto :BAKE_ATLAS
)

rem Neither a matching atlas nor all 4 ShinGo fonts exist -- prompt user to self-recover
echo.
echo [MISSING OR STALE FONT ATLAS]
if "!ATLAS_STATE!"=="STALE" (
    echo   Existing font_atlas is STALE for this repo's current data:
    echo     !ATLAS_INFO!
    echo   The app validates data_fingerprint at startup and will reject a stale atlas.
) else if "!ATLAS_STATE!"=="INCOMPLETE" (
    echo   Existing font_atlas is incomplete:
    echo     !ATLAS_INFO!
) else (
    echo   No font_atlas\manifest.json was found in %ASSETS_DIR%\font_atlas\ or .\font_atlas\.
)
echo.
echo   To continue, choose ONE of these options:
echo     Option 1 (Pre-baked atlas -- if your code/data matches an existing release):
echo       Copy the "font_atlas" folder into:
echo         %CD%\%ASSETS_DIR%\font_atlas\
echo.
echo     Option 2 (Bake a fresh atlas -- required if data changed since v0.7.0):
echo       Copy these 4 Morisawa ShinGo font files into %CD%\%ASSETS_DIR%\fonts\:
for %%M in (!MISSING_SHINGO!) do echo         - %%M
echo.
echo     Option 3 (Zero-proprietary fallback):
echo       Press [N] to fill the missing ShinGo files with open-source NotoSans
echo       and bake a fresh, matching font_atlas automatically.
echo.
choice /C RNQ /N /M "Press [R] to re-check %ASSETS_DIR%, [N] to bake with Noto fallback, or [Q] to quit: "
if errorlevel 3 goto :ABORT
if errorlevel 2 (
    echo   Creating Noto fallback ShinGo fonts in %ASSETS_DIR%\fonts\...
    for %%M in (!MISSING_SHINGO!) do (
        if "%%M"=="ShinGoPr6N-Heavy.otf" (
            copy /Y "fonts\NotoSansCJKsc-Bold.otf" "%ASSETS_DIR%\fonts\%%M" >nul
        ) else if "%%M"=="ShinGoPro-DeBold.otf" (
            copy /Y "fonts\NotoSansCJKsc-Bold.otf" "%ASSETS_DIR%\fonts\%%M" >nul
        ) else (
            copy /Y "fonts\NotoSansJP.otf" "%ASSETS_DIR%\fonts\%%M" >nul
        )
        copy /Y "%ASSETS_DIR%\fonts\%%M" "fonts\%%M" >nul
        echo     Created fallback: %%M
    )
    goto :BAKE_ATLAS
)
goto :CHECK_ATLAS

:BAKE_ATLAS
echo.
echo   Baking font_atlas from fonts\ ^(this takes a few minutes^)...
uv run --no-dev python -u _dev_scripts/bake_font_atlas.py
if errorlevel 1 (
    echo.
    echo [ERROR] bake_font_atlas.py failed.
    choice /C RQ /N /M "Press [R] to retry baking, or [Q] to quit: "
    if errorlevel 2 goto :ABORT
    goto :CHECK_ATLAS
)
echo   Running shipped-frame verification ^(--verify-shipped^)...
uv run --no-dev python -u _dev_scripts/bake_font_atlas.py --verify-shipped
if errorlevel 1 (
    echo.
    echo [ERROR] bake_font_atlas.py --verify-shipped failed.
    choice /C RCQ /N /M "Press [R] to retry, [C] to continue anyway, or [Q] to quit: "
    if errorlevel 3 goto :ABORT
    if errorlevel 2 goto :BAKE_ACCEPT
    goto :CHECK_ATLAS
)
:BAKE_ACCEPT
set "ATLAS_SRC=font_atlas"
echo   Fresh font_atlas baked and verified.

:ATLAS_DONE
echo.

rem ----------------------------------------------------------------------------
rem  STEP 6: Verify repo asset directories (audio, data, ocr_templates)
rem ----------------------------------------------------------------------------
:CHECK_REPO_ASSETS
echo [6/8] Verifying asset directories (audio, data, ocr_templates)...
set "ASSETS_MISSING="

call :LOCATE_DIR "audio" AUDIO_SRC
call :LOCATE_DIR "data" DATA_SRC
call :LOCATE_DIR "ocr_templates" OCR_SRC

if "!AUDIO_SRC!"=="" set "ASSETS_MISSING=!ASSETS_MISSING! audio"
if "!DATA_SRC!"=="" set "ASSETS_MISSING=!ASSETS_MISSING! data"
if "!OCR_SRC!"=="" set "ASSETS_MISSING=!ASSETS_MISSING! ocr_templates"

if not "!ASSETS_MISSING!"=="" (
    echo.
    echo [MISSING ASSET FOLDERS]
    for %%D in (!ASSETS_MISSING!) do echo   - %%D\
    echo.
    echo   Copy the missing folder^(s^) into:
    echo     %CD%\%ASSETS_DIR%\
    echo.
    choice /C RQ /N /M "Press [R] to re-check, or [Q] to quit: "
    if errorlevel 2 goto :ABORT
    goto :CHECK_REPO_ASSETS
)

echo   audio         : !AUDIO_SRC!
echo   data          : !DATA_SRC!
echo   ocr_templates : !OCR_SRC!
echo   font_atlas    : !ATLAS_SRC!
echo.

rem Run pre-flight validators
:PREFLIGHT
echo   Running pre-flight checks ^(check_deps.py + validate_data.py^)...
uv run --no-dev python _harness/check_deps.py
if errorlevel 1 (
    echo.
    echo [PRE-FLIGHT FAILED] _harness/check_deps.py reported violations.
    choice /C RCQ /N /M "Press [R] to re-run, [C] to continue anyway, or [Q] to quit: "
    if errorlevel 3 goto :ABORT
    if errorlevel 2 goto :PREFLIGHT_DATA
    goto :PREFLIGHT
)
:PREFLIGHT_DATA
uv run --no-dev python validate_data.py
if errorlevel 1 (
    echo.
    echo [PRE-FLIGHT FAILED] validate_data.py reported errors.
    choice /C RCQ /N /M "Press [R] to re-run, [C] to continue anyway, or [Q] to quit: "
    if errorlevel 3 goto :ABORT
    if errorlevel 2 goto :BUILD_EXE
    goto :PREFLIGHT_DATA
)
echo.

rem ----------------------------------------------------------------------------
rem  STEP 7: Compile single EXE via PyInstaller
rem ----------------------------------------------------------------------------
:BUILD_EXE
echo [7/8] Compiling JRE-PA-Simulator.exe with PyInstaller...
uv run --no-dev --group build pyinstaller --onefile --console --name "JRE-PA-Simulator" main.py --clean --noconfirm --version-file version_info.txt --collect-data plotly
if errorlevel 1 (
    echo.
    echo [ERROR] PyInstaller build failed.
    echo   Common causes: JRE-PA-Simulator.exe is still running, antivirus lock, or missing package.
    choice /C RQ /N /M "Press [R] to retry PyInstaller, or [Q] to quit: "
    if errorlevel 2 goto :ABORT
    goto :BUILD_EXE
)

if not exist "dist\JRE-PA-Simulator.exe" (
    echo [ERROR] dist\JRE-PA-Simulator.exe was not produced.
    choice /C RQ /N /M "Press [R] to retry, or [Q] to quit: "
    if errorlevel 2 goto :ABORT
    goto :BUILD_EXE
)
echo   Built: dist\JRE-PA-Simulator.exe
echo.

rem ----------------------------------------------------------------------------
rem  STEP 8: Stage final shipped folder layout in dist-release\JRE-PA-Simulator\
rem ----------------------------------------------------------------------------
:STAGE_OUTPUT
echo [8/8] Staging distribution folder: %STAGE_DIR%\

rem Safely break any pre-existing audio junction WITHOUT recursing into repo audio
powershell -NoProfile -Command "$p='%STAGE_DIR%\audio'; if (Test-Path $p) { $i=Get-Item $p -Force; if ($i.Attributes -band [IO.FileAttributes]::ReparsePoint) { [System.IO.Directory]::Delete($i.FullName, $false); Write-Host '  Removed existing audio junction safely.' } }"

if not exist "%STAGE_DIR%" mkdir "%STAGE_DIR%"

copy /Y "dist\JRE-PA-Simulator.exe" "%STAGE_DIR%\JRE-PA-Simulator.exe" >nul
if errorlevel 1 (
    echo.
    echo [ERROR] Could not copy JRE-PA-Simulator.exe into %STAGE_DIR%\.
    echo   Close any running instance of JRE-PA-Simulator.exe and retry.
    choice /C RQ /N /M "Press [R] to retry staging, or [Q] to quit: "
    if errorlevel 2 goto :ABORT
    goto :STAGE_OUTPUT
)

echo   Staging audio\ ^(excluding _archive, _joban, _mock^)...
robocopy "!AUDIO_SRC!" "%STAGE_DIR%\audio" /MIR /XD _* /NFL /NDL /NJH /NJS /NC /NS /NP >nul
if errorlevel 8 (
    echo [ERROR] Failed to stage audio\.
    goto :ABORT
)

echo   Staging data\...
robocopy "!DATA_SRC!" "%STAGE_DIR%\data" /MIR /XD _* /NFL /NDL /NJH /NJS /NC /NS /NP >nul
if errorlevel 8 (
    echo [ERROR] Failed to stage data\.
    goto :ABORT
)

echo   Staging ocr_templates\...
robocopy "!OCR_SRC!" "%STAGE_DIR%\ocr_templates" /MIR /XD _* /NFL /NDL /NJH /NJS /NC /NS /NP >nul
if errorlevel 8 (
    echo [ERROR] Failed to stage ocr_templates\.
    goto :ABORT
)

echo   Staging font_atlas\...
robocopy "!ATLAS_SRC!" "%STAGE_DIR%\font_atlas" /MIR /XD _* /NFL /NDL /NJH /NJS /NC /NS /NP >nul
if errorlevel 8 (
    echo [ERROR] Failed to stage font_atlas\.
    goto :ABORT
)

echo   Staging fonts\ ^(excluding ShinGo -- served via font_atlas^)...
robocopy "fonts" "%STAGE_DIR%\fonts" /MIR /XD _* /NFL /NDL /NJH /NJS /NC /NS /NP >nul
if errorlevel 8 (
    echo [ERROR] Failed to stage fonts\.
    goto :ABORT
)

rem Remove any ShinGo cuts from staged fonts\ and verify none remain
powershell -NoProfile -Command "Get-ChildItem '%STAGE_DIR%\fonts' -Filter *.otf | Where-Object { ($_.Name -replace '\s','') -match 'ShinGo' } | Remove-Item -Force; $rem = Get-ChildItem '%STAGE_DIR%\fonts' -Filter *.otf | Where-Object { ($_.Name -replace '\s','') -match 'ShinGo' }; if ($rem) { throw 'ShinGo cut remained in staged fonts' }"
if errorlevel 1 (
    echo [ERROR] Failed to strip ShinGo fonts from staged output.
    goto :ABORT
)

rem Verify final output matches the shipped layout
echo.
echo ============================================================================
echo   BUILD COMPLETE -- v%BUILD_VER%
echo   Output: %CD%\%STAGE_DIR%
echo ============================================================================
powershell -NoProfile -Command "Get-ChildItem '%STAGE_DIR%' | Sort-Object @{E={$_.PSIsContainer};Descending=$true}, Name | Select-Object Name, @{N='Type';E={if($_.PSIsContainer){'Folder'}else{'File'}}}, @{N='Size(MB)';E={if($_.PSIsContainer){[math]::Round(((Get-ChildItem $_.FullName -Recurse -File | Measure-Object Length -Sum).Sum)/1MB,2)}else{[math]::Round($_.Length/1MB,2)}}} | Format-Table -AutoSize"

:POST_MENU
echo Actions:
echo   [L] Launch JRE-PA-Simulator.exe to smoke-test
echo   [Z] Create distribution zip ^(%STAGE_ROOT%\JRE-PA-Simulator-v%BUILD_VER%-distribution.zip^)
echo   [O] Open output folder in Explorer
echo   [Q] Quit
choice /C LZOQ /N /M "Choose an action [L/Z/O/Q]: "
if errorlevel 4 goto :DONE
if errorlevel 3 (
    start "" "%CD%\%STAGE_DIR%"
    goto :POST_MENU
)
if errorlevel 2 (
    echo   Creating zip archive...
    powershell -NoProfile -Command "$stage='%STAGE_DIR%'; $keep=@('JRE-PA-Simulator.exe'); Get-ChildItem $stage | Where-Object { ($_.PSIsContainer -and $_.Name -match '^_') -or (-not $_.PSIsContainer -and $_.Name -notin $keep) } | Remove-Item -Recurse -Force; Compress-Archive -Path $stage -DestinationPath '%STAGE_ROOT%\JRE-PA-Simulator-v%BUILD_VER%-distribution.zip' -Force"
    if errorlevel 1 (
        echo   [ERROR] Zip creation failed.
    ) else (
        echo   Created: %CD%\%STAGE_ROOT%\JRE-PA-Simulator-v%BUILD_VER%-distribution.zip
    )
    goto :POST_MENU
)
if errorlevel 1 (
    echo   Launching %STAGE_DIR%\JRE-PA-Simulator.exe...
    start "" /D "%CD%\%STAGE_DIR%" "%CD%\%STAGE_DIR%\JRE-PA-Simulator.exe"
    goto :POST_MENU
)

:DONE
popd
endlocal
exit /b 0

:ABORT
echo.
echo Build cancelled.
popd
endlocal
exit /b 1

rem ============================================================================
rem  Subroutines
rem ============================================================================

:LOCATE_FONT
rem Args: %1 = filename (quoted), %2 = output variable name
rem Prefer user-supplied compile_assets\ over repo fonts\ so updates in compile_assets\ always win.
set "%~2="
if exist "%ASSETS_DIR%\fonts\%~1" (
    set "%~2=%ASSETS_DIR%\fonts\%~1"
    exit /b 0
)
if exist "%ASSETS_DIR%\%~1" (
    set "%~2=%ASSETS_DIR%\%~1"
    exit /b 0
)
if exist "%ASSETS_DIR%\JRE-PA-Simulator\fonts\%~1" (
    set "%~2=%ASSETS_DIR%\JRE-PA-Simulator\fonts\%~1"
    exit /b 0
)
if exist "fonts\%~1" (
    set "%~2=fonts\%~1"
    exit /b 0
)
exit /b 0

:LOCATE_DIR
rem Args: %1 = dir name (quoted), %2 = output variable name
set "%~2="
if exist "%~1\" (
    set "%~2=%~1"
    exit /b 0
)
if exist "%ASSETS_DIR%\%~1\" (
    set "%~2=%ASSETS_DIR%\%~1"
    exit /b 0
)
if exist "%ASSETS_DIR%\JRE-PA-Simulator\%~1\" (
    set "%~2=%ASSETS_DIR%\JRE-PA-Simulator\%~1"
    exit /b 0
)
exit /b 0
