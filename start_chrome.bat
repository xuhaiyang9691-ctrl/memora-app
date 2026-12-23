@echo off
chcp 65001 >nul
set PATH=E:\DevTools\flutter\bin;E:\DevTools\Git\cmd;%PATH%
set PUB_CACHE=E:\DevTools\pub-cache
set FLUTTER_STORAGE_BASE_URL=https://mirrors.nju.edu.cn/flutter
set PUB_HOSTED_URL=https://mirrors.tuna.tsinghua.edu.cn/dart-pub
cd /d "%~dp0"
echo 正在启动 Memora（Chrome 实时预览）...
flutter run -d chrome --web-port 8768 --no-web-resources-cdn
pause
