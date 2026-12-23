@echo off
chcp 65001 >nul
set JAVA_HOME=E:\DevTools\jdk-21
set ANDROID_HOME=E:\DevTools\Android\Sdk
set GRADLE_USER_HOME=E:\DevTools\gradle-home
set PUB_CACHE=E:\DevTools\pub-cache
set FLUTTER_STORAGE_BASE_URL=https://mirrors.nju.edu.cn/flutter
set PUB_HOSTED_URL=https://mirrors.tuna.tsinghua.edu.cn/dart-pub
set PATH=E:\DevTools\jdk-21\bin;E:\DevTools\flutter\bin;E:\DevTools\Git\cmd;E:\DevTools\Android\Sdk\platform-tools;%PATH%
cd /d "%~dp0"
echo 正在编译打包 Memora V3.0.0 Release APK...
flutter build apk --release
if %errorlevel% equ 0 (
    copy /Y "build\app\outputs\flutter-apk\app-release.apk" "E:\软件安装\Memora-v3.0.0.apk" >nul
    echo.
    echo 打包成功！APK 已输出至：
    echo   1. %cd%\build\app\outputs\flutter-apk\app-release.apk
    echo   2. E:\软件安装\Memora-v3.0.0.apk
)
pause
