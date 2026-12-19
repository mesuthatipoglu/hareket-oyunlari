@echo off
rem Hareket Oyunlari - GitHub'dan son hali indirir / gunceller.
rem Ilk calistirmada klonlar, sonra her seferinde "git pull" yapar.
rem Gerekli: Git for Windows (https://git-scm.com/download/win). Ilk seferde GitHub girisi istenir.
setlocal
set REPO=https://github.com/mesuthatipoglu/hareket-oyunlari.git
set HEDEF=%USERPROFILE%\Documents\hareket-oyunlari

where git >nul 2>nul
if errorlevel 1 (
  echo Git bulunamadi. Once Git for Windows kurun: https://git-scm.com/download/win
  pause
  exit /b 1
)

if exist "%HEDEF%\.git" (
  echo Guncelleniyor: %HEDEF%
  git -C "%HEDEF%" pull --ff-only
) else (
  echo Ilk indirme: %HEDEF%
  git clone %REPO% "%HEDEF%"
)
if errorlevel 1 (
  echo Bir hata oldu. Yukaridaki mesaji kontrol edin.
  pause
  exit /b 1
)
echo.
echo Tamam. Klasor: %HEDEF%
echo Antigravity'de bu klasoru acip ajana "HANDOFF.md'yi oku ve kalan isleri tamamla" deyin.
pause
