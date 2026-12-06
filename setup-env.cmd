@echo off
setlocal
cd /d "%~dp0" || exit /b 1
if not exist ".dev\tmp" mkdir ".dev\tmp"
if not exist ".dev\pip-cache" mkdir ".dev\pip-cache"
set "TMP=%CD%\.dev\tmp"
set "TEMP=%TMP%"
set "PIP_CACHE_DIR=%CD%\.dev\pip-cache"
set "PIP_USER=0"
set "PIP_DISABLE_PIP_VERSION_CHECK=1"
set "IMAGEIO_FFMPEG_EXE="
if not exist ".venv\Scripts\python.exe" (
    python -m venv .venv || exit /b 1
)
set "PY=.venv\Scripts\python.exe"
"%PY%" -c "import sys; sys.exit(0 if sys.version_info[:2] == (3,13) else 'Use Python 3.13 for the Windows development environment.')" || exit /b 1
"%PY%" -m pip install -r requirements-dev-win.lock || exit /b 1
"%PY%" -m pip check || exit /b 1
"%PY%" -c "import imageio_ffmpeg, pathlib, shutil, sys; shutil.copyfile(imageio_ffmpeg.get_ffmpeg_exe(), pathlib.Path(sys.executable).with_name('ffmpeg.exe'))" || exit /b 1
echo Teacher development environment ready.
