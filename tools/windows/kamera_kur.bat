@echo off
rem Webcam destegi icin bir kez calistirin. Python 3.12 gerekir: https://www.python.org/downloads/
cd /d "%~dp0"
py -3.12 -m venv python || (echo Python 3.12 bulunamadi. Kurup tekrar deneyin. & pause & exit /b 1)
python\Scripts\python.exe -m pip install --upgrade pip
python\Scripts\python.exe -m pip install "mediapipe==0.10.21" "numpy<2" opencv-python pygrabber comtypes
echo Tamam. Oyunu acip Ayarlar'dan kamerayi secin.
pause
