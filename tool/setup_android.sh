#!/usr/bin/env bash
# Genere le dossier android/ (non versionne) puis applique nos reglages.
set -euo pipefail
if [ ! -d android ]; then
  flutter create --project-name lumio --org com.lumio.app --platforms=android .
fi
rm -rf test
python3 tool/patch_manifest.py
python3 tool/patch_gradle.py
