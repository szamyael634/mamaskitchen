# mamaskitchen

A new Flutter project.

## Supabase configuration

Set your Supabase project URL and publishable key at run/build time:

```powershell
flutter run -d chrome `
	--dart-define=SUPABASE_URL=https://your-project-ref.supabase.co `
	--dart-define=SUPABASE_PUBLISHABLE_KEY=your_publishable_key
```

```powershell
flutter run -d <your-phone-device-id> `
	--dart-define=SUPABASE_URL=https://your-project-ref.supabase.co `
	--dart-define=SUPABASE_PUBLISHABLE_KEY=your_publishable_key
```

Notes:
- `SUPABASE_PUBLISHABLE_KEY` is preferred. `SUPABASE_ANON_KEY` is also supported as a fallback.
- `SUPABASE_PROJECT_URL` is supported as an alias for `SUPABASE_URL`.
