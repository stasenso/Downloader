param(
    [string]$ProjectDir = "$env:USERPROFILE\yt_dlp_web",
    [int]$Port = 3003,
    [switch]$RunAfterInstall
)

$ErrorActionPreference = 'Stop'

function Write-Step([string]$Message) {
    Write-Host "`n==> $Message" -ForegroundColor Cyan
}

function Invoke-External {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Command,
        [string]$WorkingDirectory
    )

    $exe = $Command[0]
    $args = @()
    if ($Command.Count -gt 1) {
        $args = $Command[1..($Command.Count - 1)]
    }

    Write-Host ("   " + ($Command -join ' ')) -ForegroundColor DarkGray

    if ($WorkingDirectory) {
        Push-Location $WorkingDirectory
    }

    try {
        & $exe @args
        if ($LASTEXITCODE -ne 0) {
            throw "Command failed with exit code $LASTEXITCODE"
        }
    }
    finally {
        if ($WorkingDirectory) {
            Pop-Location
        }
    }
}

function Get-PythonCommand {
    $candidates = @(
        @('py', '-3'),
        @('python'),
        @('python3')
    )

    foreach ($candidate in $candidates) {
        $exe = $candidate[0]
        if (-not (Get-Command $exe -ErrorAction SilentlyContinue)) {
            continue
        }

        $args = @()
        if ($candidate.Count -gt 1) {
            $args = $candidate[1..($candidate.Count - 1)]
        }

        & $exe @args -c "import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)" | Out-Null
        if ($LASTEXITCODE -eq 0) {
            return $candidate
        }
    }

    throw "Python 3.9+ was not found in PATH. Install Python and run this script again."
}

function Get-GitCommand {
    $git = Get-Command git -ErrorAction SilentlyContinue
    if ($git) {
        return $git.Source
    }

    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if ($winget) {
        Write-Step "Git was not found; installing Git with winget"
        Invoke-External -Command @(
            $winget.Source,
            'install',
            '--id',
            'Git.Git',
            '-e',
            '--source',
            'winget',
            '--accept-package-agreements',
            '--accept-source-agreements'
        )

        $possibleGitPaths = @(
            "$env:ProgramFiles\Git\cmd\git.exe",
            "${env:ProgramFiles(x86)}\Git\cmd\git.exe",
            "$env:LOCALAPPDATA\Programs\Git\cmd\git.exe"
        )

        foreach ($path in $possibleGitPaths) {
            if (Test-Path $path) {
                $env:PATH = "$(Split-Path $path);$env:PATH"
                return $path
            }
        }

        $git = Get-Command git -ErrorAction SilentlyContinue
        if ($git) {
            return $git.Source
        }
    }

    throw "Git was not found and could not be installed automatically. Install Git or winget and run this script again."
}

function Sync-GitRepository {
    param(
        [Parameter(Mandatory = $true)]
        [string]$GitExe,
        [Parameter(Mandatory = $true)]
        [string]$RepoUrl,
        [Parameter(Mandatory = $true)]
        [string]$TargetDir
    )

    $parentDir = Split-Path -Parent $TargetDir
    New-Item -ItemType Directory -Force -Path $parentDir | Out-Null

    if (Test-Path $TargetDir) {
        $gitDir = Join-Path $TargetDir '.git'
        if (-not (Test-Path $gitDir)) {
            throw "$TargetDir already exists but is not a git repository. Move it aside or choose another ProjectDir."
        }

        Write-Step "Updating yt-dlp git checkout"
        Invoke-External -Command @($GitExe, '-C', $TargetDir, 'pull', '--ff-only')
    }
    else {
        Write-Step "Cloning yt-dlp into project directory"
        Invoke-External -Command @($GitExe, 'clone', '--depth', '1', $RepoUrl, $TargetDir)
    }
}

function ConvertTo-PowerShellDoubleQuotedLiteral([string]$Value) {
    return $Value.Replace('`', '``').Replace('"', '`"').Replace('$', '`$')
}

$pythonCmd = @(Get-PythonCommand)
$gitExe = Get-GitCommand

Write-Step "Checking Python"
Invoke-External -Command (@($pythonCmd) + @('--version'))

Write-Step "Checking Git"
Invoke-External -Command @($gitExe, '--version')

Write-Step "Creating project directory: $ProjectDir"
New-Item -ItemType Directory -Force -Path $ProjectDir | Out-Null

$venvDir = Join-Path $ProjectDir '.venv'
$venvPython = Join-Path $venvDir 'Scripts\python.exe'
$appPath = Join-Path $ProjectDir 'app.py'
$startScriptPath = Join-Path $ProjectDir 'start_server.ps1'
$requirementsPath = Join-Path $ProjectDir 'requirements.txt'
$sourceDir = Join-Path $ProjectDir 'src'
$ytDlpSourceDir = Join-Path $sourceDir 'yt-dlp'
$ffmpegDir = Join-Path $ProjectDir 'tools\ffmpeg'
$ffmpegExeName = if ($env:OS -eq 'Windows_NT') { 'ffmpeg.exe' } else { 'ffmpeg' }
$ffmpegExe = Join-Path $ffmpegDir $ffmpegExeName

Write-Step "Creating virtual environment"
Invoke-External -Command (@($pythonCmd) + @('-m', 'venv', $venvDir))

if (-not (Test-Path $venvPython)) {
    throw "Virtual environment Python was not found: $venvPython"
}

Write-Step "Upgrading pip"
Invoke-External -Command @($venvPython, '-m', 'pip', 'install', '--upgrade', 'pip', 'setuptools', 'wheel')

Write-Step "Writing requirements.txt"
$requirements = @'
Flask>=3.0,<4
imageio-ffmpeg>=0.5,<1
'@
Set-Content -Path $requirementsPath -Value $requirements -Encoding UTF8

Write-Step "Installing Python dependencies"
Invoke-External -Command @($venvPython, '-m', 'pip', 'install', '-r', $requirementsPath)

Sync-GitRepository -GitExe $gitExe -RepoUrl 'https://github.com/yt-dlp/yt-dlp.git' -TargetDir $ytDlpSourceDir

Write-Step "Installing yt-dlp from local git checkout"
Invoke-External -Command @($venvPython, '-m', 'pip', 'install', '--upgrade', '-e', $ytDlpSourceDir)

Write-Step "Installing local ffmpeg binary"
New-Item -ItemType Directory -Force -Path $ffmpegDir | Out-Null
$copyFfmpegScript = @'
import os
import pathlib
import shutil
import sys

import imageio_ffmpeg

src = pathlib.Path(imageio_ffmpeg.get_ffmpeg_exe())
dst_dir = pathlib.Path(sys.argv[1])
dst_dir.mkdir(parents=True, exist_ok=True)
dst_name = 'ffmpeg.exe' if os.name == 'nt' else 'ffmpeg'
dst = dst_dir / dst_name
shutil.copy2(src, dst)
try:
    os.chmod(dst, 0o755)
except OSError:
    pass
print(dst)
'@
Invoke-External -Command @($venvPython, '-c', $copyFfmpegScript, $ffmpegDir)

if (-not (Test-Path $ffmpegExe)) {
    throw "ffmpeg was not installed into project tools directory: $ffmpegExe"
}
Invoke-External -Command @($ffmpegExe, '-version')

Write-Step "Writing app.py"
$appPy = @'
from flask import Flask, Response, request, send_file
import os
import re
import shutil
import subprocess
import sys
import time
import uuid
from urllib.parse import urlparse

app = Flask(__name__)
PORT = __PORT__
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DOWNLOAD_DIR = os.path.join(BASE_DIR, "downloads")
WORK_DIR = os.path.join(BASE_DIR, "work")
FFMPEG_DIR = os.path.join(BASE_DIR, "tools", "ffmpeg")
DOWNLOAD_TIMEOUT_SECONDS = 60 * 60 * 2
OLD_FILE_MAX_AGE_SECONDS = 60 * 60 * 24

TEXT = {
    "heading": "\u0421\u043a\u0430\u0447\u0430\u0442\u044c \u0447\u0435\u0440\u0435\u0437 yt-dlp",
    "url": "\u0421\u0441\u044b\u043b\u043a\u0430:",
    "mode": "\u0420\u0435\u0436\u0438\u043c:",
    "best": "\u041b\u0443\u0447\u0448\u0435\u0435 \u0432\u0438\u0434\u0435\u043e/\u0430\u0443\u0434\u0438\u043e",
    "audio": "\u0422\u043e\u043b\u044c\u043a\u043e \u0430\u0443\u0434\u0438\u043e (mp3)",
    "worst": "\u041c\u0438\u043d\u0438\u043c\u0430\u043b\u044c\u043d\u043e\u0435 \u043a\u0430\u0447\u0435\u0441\u0442\u0432\u043e",
    "download": "\u0421\u043a\u0430\u0447\u0430\u0442\u044c",
}


def ensure_dirs() -> None:
    os.makedirs(DOWNLOAD_DIR, exist_ok=True)
    os.makedirs(WORK_DIR, exist_ok=True)


def safe_name(name: str) -> str:
    name = re.sub(r'[<>:"/\\|?*\x00-\x1f]+', "_", name)
    return name.strip().strip(".") or "download"


def remove_quietly(path: str) -> None:
    try:
        if os.path.isfile(path):
            os.remove(path)
    except OSError:
        pass


def cleanup_old_downloads() -> None:
    ensure_dirs()
    now = time.time()
    for name in os.listdir(DOWNLOAD_DIR):
        path = os.path.join(DOWNLOAD_DIR, name)
        try:
            if os.path.isfile(path) and now - os.path.getmtime(path) > OLD_FILE_MAX_AGE_SECONDS:
                os.remove(path)
        except OSError:
            pass


def ffmpeg_location():
    exe_name = "ffmpeg.exe" if os.name == "nt" else "ffmpeg"
    local_exe = os.path.join(FFMPEG_DIR, exe_name)
    if os.path.isfile(local_exe):
        return FFMPEG_DIR

    found = shutil.which("ffmpeg")
    if found:
        return os.path.dirname(found)

    return None


def valid_url(url: str) -> bool:
    parsed = urlparse(url)
    return parsed.scheme in {"http", "https"} and bool(parsed.netloc)


@app.route("/", methods=["GET"])
def index():
    cleanup_old_downloads()
    return f"""
<!doctype html>
<html lang="ru">
<head>
    <meta charset="utf-8">
    <title>yt-dlp web</title>
    <style>
        body {{ font-family: system-ui, -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif; max-width: 760px; margin: 40px auto; padding: 0 20px; }}
        label {{ font-weight: 600; }}
        input, select, button {{ font: inherit; }}
        input, select {{ width: 100%; box-sizing: border-box; padding: 8px; margin-top: 6px; }}
        button {{ padding: 9px 16px; cursor: pointer; }}
    </style>
</head>
<body>
    <h2>{TEXT["heading"]}</h2>
    <form method="post" action="/download">
        <p>
            <label>{TEXT["url"]}</label><br>
            <input type="url" name="url" required>
        </p>
        <p>
            <label>{TEXT["mode"]}</label><br>
            <select name="mode">
                <option value="best">{TEXT["best"]}</option>
                <option value="audio">{TEXT["audio"]}</option>
                <option value="worst">{TEXT["worst"]}</option>
            </select>
        </p>
        <button type="submit">{TEXT["download"]}</button>
    </form>
</body>
</html>
"""


@app.route("/download", methods=["POST"])
def download():
    cleanup_old_downloads()

    url = request.form.get("url", "").strip()
    mode = request.form.get("mode", "best").strip()

    if not valid_url(url):
        return Response("A valid http:// or https:// URL is required.", status=400)

    ensure_dirs()
    workdir = os.path.join(WORK_DIR, uuid.uuid4().hex)
    os.makedirs(workdir, exist_ok=False)
    final_path = None

    try:
        template = os.path.join(workdir, "%(title).200s [%(id)s].%(ext)s")
        cmd = [sys.executable, "-m", "yt_dlp", "--no-playlist", "-o", template]
        ffmpeg_dir = ffmpeg_location()

        if ffmpeg_dir:
            cmd += ["--ffmpeg-location", ffmpeg_dir]

        if mode == "audio":
            if not ffmpeg_dir:
                return Response("ffmpeg is required for mp3 conversion but was not found.", status=500)
            cmd += ["-x", "--audio-format", "mp3", "--audio-quality", "0"]
        elif mode == "worst":
            cmd += ["-f", "worst"]
        else:
            if ffmpeg_dir:
                cmd += ["-f", "bv*+ba/b", "--merge-output-format", "mp4"]
            else:
                cmd += ["-f", "b"]

        cmd.append(url)

        env = os.environ.copy()
        if ffmpeg_dir:
            env["PATH"] = ffmpeg_dir + os.pathsep + env.get("PATH", "")

        try:
            result = subprocess.run(
                cmd,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
                timeout=DOWNLOAD_TIMEOUT_SECONDS,
                env=env,
            )
        except subprocess.TimeoutExpired:
            return Response("Download timed out.", status=504)

        if result.returncode != 0:
            err = result.stderr[-4000:] if result.stderr else "Unknown yt-dlp error"
            return Response(f"Download error:\n\n{err}", status=500, mimetype="text/plain; charset=utf-8")

        files = []
        for name in os.listdir(workdir):
            path = os.path.join(workdir, name)
            if os.path.isfile(path) and not name.endswith((".part", ".ytdl")):
                files.append(path)

        if not files:
            return Response("yt-dlp finished successfully, but no output file was found.", status=500)

        files.sort(key=lambda p: os.path.getmtime(p), reverse=True)
        selected = files[0]
        download_name = safe_name(os.path.basename(selected))
        final_path = os.path.join(DOWNLOAD_DIR, f"{uuid.uuid4().hex}_{download_name}")
        shutil.move(selected, final_path)
    finally:
        shutil.rmtree(workdir, ignore_errors=True)

    response = send_file(final_path, as_attachment=True, download_name=download_name)
    response.call_on_close(lambda: remove_quietly(final_path))
    return response


if __name__ == "__main__":
    ensure_dirs()
    app.run(host="127.0.0.1", port=PORT, debug=False)
'@
$appPy = $appPy.Replace('__PORT__', [string]$Port)
Set-Content -Path $appPath -Value $appPy -Encoding UTF8

Write-Step "Writing start_server.ps1"
$projectDirLiteral = ConvertTo-PowerShellDoubleQuotedLiteral $ProjectDir
$startScript = @'
param(
    [string]$ProjectDir = "__PROJECT_DIR__"
)

$ErrorActionPreference = 'Stop'

$venvPython = Join-Path $ProjectDir '.venv\Scripts\python.exe'
$appPath = Join-Path $ProjectDir 'app.py'
$ffmpegDir = Join-Path $ProjectDir 'tools\ffmpeg'

if (-not (Test-Path $venvPython)) {
    throw "Virtual environment Python was not found: $venvPython"
}

if (-not (Test-Path $appPath)) {
    throw "Application file was not found: $appPath"
}

if (Test-Path $ffmpegDir) {
    $env:PATH = "$ffmpegDir;$env:PATH"
    $env:FFMPEG_LOCATION = $ffmpegDir
}

Write-Host "Starting server: http://127.0.0.1:__PORT__" -ForegroundColor Green
& $venvPython $appPath
'@
$startScript = $startScript.Replace('__PROJECT_DIR__', $projectDirLiteral).Replace('__PORT__', [string]$Port)
Set-Content -Path $startScriptPath -Value $startScript -Encoding UTF8

Write-Step "Checking generated files"
if (-not (Test-Path $appPath)) {
    throw "Could not write $appPath"
}
if (-not (Test-Path $startScriptPath)) {
    throw "Could not write $startScriptPath"
}

Invoke-External -Command @($venvPython, '-m', 'py_compile', $appPath)

Write-Step "Done"
Write-Host "Project directory: $ProjectDir" -ForegroundColor Green
Write-Host "Application file: $appPath" -ForegroundColor Green
Write-Host "Start script: $startScriptPath" -ForegroundColor Green
Write-Host "yt-dlp git checkout: $ytDlpSourceDir" -ForegroundColor Green
Write-Host "Local ffmpeg: $ffmpegExe" -ForegroundColor Green
Write-Host "Open in browser: http://127.0.0.1:$Port" -ForegroundColor Green

Write-Host "`nTo start later, run:" -ForegroundColor Yellow
Write-Host "& `"$startScriptPath`"" -ForegroundColor Yellow

if ($RunAfterInstall) {
    Write-Step "Starting server"
    & $venvPython $appPath
}
