#!/usr/bin/env bash
# Vercel "Build Command": builds the console against the live Supabase project.
# Output: admin_console/build/web (Vercel's "Output Directory").
set -euo pipefail
export PATH="$PWD/.flutter-sdk/bin:$PATH"
cd admin_console
flutter build web --release
