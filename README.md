# Godview

School management for owners, staff and parents: students, fees, attendance,
results, homework, transport, notices and chats. Live at https://godview.in.

## Layout

```
frontend/            React 18 + Vite web app (also the Android and iOS apps)
  src/components/    screens and widgets
  src/data/          Supabase calls (api.js), caching, helpers
  src/pwa/           install, update and phone gestures
  android/, ios/     Capacitor shells
  studio/            icon studio (dev only)
supabase/
  migrations/        database schema, rules (RLS) and functions
  functions/         edge functions (AI, voice, push, parent login, delete account)
scripts/             one-off data import and check scripts
docs/                Play Store and release notes
```

## Run locally

```
cd frontend
cp .env.example .env   # fill in the Supabase URL and publishable key
npm install
npm run dev            # http://localhost:5173
```

## Deploy

- App: merging to `master` builds and deploys to Cloudflare Workers.
- Database: `npx supabase db push --remote` from the repo root.
- Android: see `docs/android-release.md` and `docs/play-store.md`.
