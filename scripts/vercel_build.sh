#!/usr/bin/env bash
# Builds Flutter web and stages artifacts into ./web for Vercel.
# Vercel project Output Directory must be "web" (and build/ is gitignored,
# so we cannot publish build/web directly).
set -euo pipefail

echo "==> flutter build web"
_flutter/bin/flutter build web --release --no-wasm-dry-run

if [[ ! -d build/web ]]; then
  echo "error: build/web was not produced" >&2
  exit 1
fi

echo "==> staging build/web -> web/"
# Overwrite in place. Do NOT delete the web/ directory itself - Vercel may
# treat it as the configured output directory and fail if it disappears.
cp -a build/web/. web/

if [[ ! -f web/flutter_bootstrap.js ]]; then
  echo "error: web/flutter_bootstrap.js missing after staging" >&2
  ls -la web >&2 || true
  exit 1
fi

echo "==> staged web/ contents"
ls -la web
