# Tayfa — GitHub'a gönder
# Kullanım:  powershell -ExecutionPolicy Bypass -File scripts\push-github.ps1
# Uzak depo: https://github.com/hakyurek933-bot/Tayfa.git

$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host "git bulunamadi. Kur: https://git-scm.com/download/win" -ForegroundColor Red
    exit 1
}

$remote = "https://github.com/hakyurek933-bot/Tayfa.git"

if (-not (Test-Path ".git")) {
    git init
    git branch -M main
}

git add .
git commit -m "Tayfa: Flutter app, Cloud Functions, Firestore kurallari, web sitesi"

$existing = git remote get-url origin 2>$null
if ($LASTEXITCODE -eq 0) {
    git remote set-url origin $remote
} else {
    git remote add origin $remote
}

git branch -M main
git push -u origin main

Write-Host "Tamam: $remote" -ForegroundColor Green
