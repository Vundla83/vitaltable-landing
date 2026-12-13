# VitalTable admin console

- `admin_console/`: the Flutter web admin console (see `admin_console/README.md`).
- `packages/vt_design/`: the shared design package it uses.

## Deploy on Vercel

Import this repository as a new Vercel project and keep the defaults:
Root Directory is the repository root and Framework Preset is "Other".
`vercel.json` sets everything else:

- Install: `scripts/vercel-install.sh` fetches Flutter 3.41.2 and the packages.
- Build: `scripts/vercel-build.sh` runs `flutter build web --release`.
- Output: `admin_console/build/web`.
- Rewrites and security headers: a copy of `admin_console/web/vercel.json`.
  If you change one, change the other.

The first build takes a few minutes while Flutter downloads.

After the first deploy, in Supabase:

1. Set the Edge Function secret `ADMIN_CONSOLE_URL` to the new address
   (for example `https://your-project.vercel.app`). `admin-api` only answers
   that one address.
2. Under Authentication, URL Configuration, add `<address>/set-password` and
   `<address>/welcome` to the redirect URLs.
