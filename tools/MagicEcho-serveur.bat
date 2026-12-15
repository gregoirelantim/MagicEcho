@echo off
title Magic Echo - serveur en ligne
rem Lance le serveur Magic Echo + tunnel Cloudflare dans WSL (Fedora).
wsl.exe -d Fedora -e bash -lc "cd ~/MagicEcho && ./tools/start_online.sh %*"
pause
