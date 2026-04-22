# yt-dlp web downloader

Небольшой локальный веб-сервер для скачивания видео и аудио через `yt-dlp`.
После установки вы открываете в браузере страницу `http://127.0.0.1:3003`,
вставляете ссылку, выбираете режим скачивания и получаете готовый файл.

Сервер работает только на вашем компьютере, на адресе `127.0.0.1`. Это значит,
что он не публикует интерфейс в интернет и по умолчанию доступен только локально.

## Что умеет

- Скачать видео в лучшем доступном качестве.
- Скачать только аудио в `mp3`.
- Скачать минимальное качество, если нужен маленький файл.
- Самостоятельно создать Python-окружение.
- Установить `yt-dlp` из GitHub-репозитория через `git`.
- Установить локальный `ffmpeg`, нужный для склейки видео/аудио и конвертации в `mp3`.
- Создать отдельный стартовый скрипт для последующих запусков.

## Что понадобится

Нужен компьютер с Windows 10 или Windows 11 и доступом в интернет.

Также нужен Python 3.9 или новее. Проверить можно в PowerShell:

```powershell
python --version
```

Если команда показывает версию вроде `Python 3.13.12`, всё хорошо.

Если Python не найден, установите его одним из способов:

1. С сайта Python: https://www.python.org/downloads/windows/
2. Через Microsoft Store, если Windows сама предлагает установить Python.

Во время установки с сайта Python желательно включить галочку `Add python.exe to PATH`.

Git тоже нужен, но скрипт умеет попытаться установить его сам через `winget`.
Если автоустановка не сработает, установите Git вручную:

https://git-scm.com/download/win

## Как скачать этот проект

Откройте PowerShell и перейдите в папку, где хотите хранить исходный скрипт.
Например:

```powershell
cd $env:USERPROFILE\repo
```

Склонируйте репозиторий:

```powershell
git clone https://github.com/stasenso/Downloader.git
cd Downloader
```

Если `git` ещё не установлен, можно скачать проект ZIP-архивом с GitHub,
распаковать его и открыть PowerShell в распакованной папке.

## Первый запуск и развёртывание

В папке проекта выполните:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\deploy_yt_dlp_web_v2.ps1
```

По умолчанию проект будет развёрнут в папку:

```text
C:\Users\<ваш-пользователь>\yt_dlp_web
```

Скрипт создаст там:

- `.venv` - отдельное Python-окружение;
- `app.py` - веб-приложение;
- `start_server.ps1` - скрипт запуска сервера;
- `requirements.txt` - Python-зависимости;
- `src\yt-dlp` - локальная git-копия `yt-dlp`;
- `tools\ffmpeg` - локальный `ffmpeg`;
- `downloads` и `work` - рабочие папки для скачивания.

Если хотите сразу запустить сервер после установки, используйте:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\deploy_yt_dlp_web_v2.ps1 -RunAfterInstall
```

Если нужен другой порт:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\deploy_yt_dlp_web_v2.ps1 -Port 3010
```

Если нужна другая папка развёртывания:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\deploy_yt_dlp_web_v2.ps1 -ProjectDir "D:\yt_dlp_web"
```

## Как запускать сервер после установки

После первого развёртывания повторно запускать `deploy_yt_dlp_web_v2.ps1` каждый раз не нужно.
Для обычного запуска используйте созданный файл:

```powershell
powershell.exe -ExecutionPolicy Bypass -File "$env:USERPROFILE\yt_dlp_web\start_server.ps1"
```

Если вы указывали свой `ProjectDir`, путь будет другим. Например:

```powershell
powershell.exe -ExecutionPolicy Bypass -File "D:\yt_dlp_web\start_server.ps1"
```

После запуска откройте в браузере:

```text
http://127.0.0.1:3003
```

Не закрывайте окно PowerShell, пока пользуетесь сервером. Если закрыть окно,
сервер остановится.

## Как пользоваться

1. Откройте `http://127.0.0.1:3003`.
2. Вставьте ссылку на видео или аудио.
3. Выберите режим:
   - `Лучшее видео/аудио` - обычный режим для максимального качества;
   - `Только аудио (mp3)` - скачать звук и сконвертировать в MP3;
   - `Минимальное качество` - скачать самый лёгкий вариант.
4. Нажмите `Скачать`.
5. Дождитесь завершения. Для длинных видео это может занять несколько минут.

## Добавление в автозагрузку

Лучше добавлять запуск через Планировщик заданий Windows. Так сервер будет
стартовать при входе пользователя в систему.

Откройте PowerShell и выполните:

```powershell
$ProjectDir = "$env:USERPROFILE\yt_dlp_web"

$Action = New-ScheduledTaskAction `
  -Execute "powershell.exe" `
  -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$ProjectDir\start_server.ps1`"" `
  -WorkingDirectory $ProjectDir

$Trigger = New-ScheduledTaskTrigger -AtLogOn

Register-ScheduledTask `
  -TaskName "yt-dlp web server" `
  -Action $Action `
  -Trigger $Trigger `
  -Description "Start yt-dlp web server at logon" `
  -Force
```

Если вы разворачивали проект в другую папку, замените первую строку. Например:

```powershell
$ProjectDir = "D:\yt_dlp_web"
```

Проверить запуск вручную можно так:

```powershell
Start-ScheduledTask -TaskName "yt-dlp web server"
```

После этого откройте:

```text
http://127.0.0.1:3003
```

## Как убрать из автозагрузки

Если автозапуск больше не нужен:

```powershell
Unregister-ScheduledTask -TaskName "yt-dlp web server" -Confirm:$false
```

## Как обновить yt-dlp и файлы приложения

Запустите deploy-скрипт ещё раз:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\deploy_yt_dlp_web_v2.ps1
```

Если папка `src\yt-dlp` уже существует, скрипт выполнит `git pull --ff-only`
и обновит локальную копию `yt-dlp`, затем переустановит её в виртуальное окружение.

## Частые проблемы

### PowerShell пишет, что запуск скриптов запрещён

Используйте запуск с параметром `-ExecutionPolicy Bypass`, как в примерах:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\deploy_yt_dlp_web_v2.ps1
```

### Python не найден

Установите Python 3.9 или новее и проверьте:

```powershell
python --version
```

Если Python установлен, но команда не работает, перезапустите PowerShell.

### Git не найден

Скрипт попробует поставить Git через `winget`. Если не получилось, установите Git вручную:

https://git-scm.com/download/win

После установки перезапустите PowerShell и снова запустите deploy-скрипт.

### Порт уже занят

По умолчанию используется порт `3003`. Если он занят, разверните проект с другим портом:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\deploy_yt_dlp_web_v2.ps1 -Port 3010
```

После этого открывайте:

```text
http://127.0.0.1:3010
```

### Скачивание долго не завершается

Длинные видео и высокое качество могут скачиваться долго. Оставьте окно PowerShell
открытым и дождитесь ответа браузера. Если сайт требует авторизацию, возрастное
подтверждение или имеет ограничения, `yt-dlp` может вернуть ошибку.

### MP3 не скачивается

Для MP3 нужен `ffmpeg`. Скрипт устанавливает локальный `ffmpeg` в папку
`tools\ffmpeg`. Если установка была прервана, запустите deploy-скрипт заново.

## Где лежит установленный сервер

Стандартная папка:

```text
C:\Users\<ваш-пользователь>\yt_dlp_web
```

Главный файл запуска:

```text
C:\Users\<ваш-пользователь>\yt_dlp_web\start_server.ps1
```

В автозагрузку нужно добавлять именно `start_server.ps1`, а не
`deploy_yt_dlp_web_v2.ps1`.
