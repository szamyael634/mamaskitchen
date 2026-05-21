# Supabase Runbook (Mama's Kitchen)

This runbook documents how to run migrations, deploy Edge Functions, and set up CI for Supabase in this project.

Prerequisites
- Install `supabase` CLI: https://supabase.com/docs/guides/cli
- Have a Supabase project and a service role key stored in your CI secrets.

Run migrations locally
```bash
supabase login
supabase link --project-ref your-project-ref
supabase db push
```

Deploy Edge Functions (example)
```bash
supabase functions deploy apply_discount --project-ref your-project-ref
```

CI setup (GitHub Actions)
- Add the following secrets to the repository: `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF`.
- The workflow `.github/workflows/flutter-ci.yml` installs the supabase CLI and runs `supabase db push` during CI.

Security notes
- Do not store the `service_role` key in client builds. Use Edge Functions or RPCs called from server-side trusted contexts.
