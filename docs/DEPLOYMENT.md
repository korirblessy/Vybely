# Deployment

This project is deployed as a static site using GitHub Pages and Supabase.
Production authentication URLs are configured for `https://app.vybely.com`;
local development uses `http://localhost:8000`.

## 1. Configure Supabase

Open the project's Supabase dashboard and use **SQL Editor** to run
[`supabase.sql`](../supabase.sql). The migration creates the tables, indexes,
row-level-security policies, functions, triggers, `profile-photos` bucket, and
storage policies used by the app. It also creates incomplete profiles for
existing Auth users.

The migration is designed to be rerun when updating this schema. It replaces
the app's named triggers and policies and updates the storage bucket settings.
Review SQL changes before applying any future migration to a project containing
production data.

## 2. Configure Supabase Auth

In **Authentication → URL Configuration**, set the Site URL to:

```text
https://app.vybely.com
```

Allow these Redirect URLs:

```text
https://app.vybely.com/hme.html
https://app.vybely.com/hme.html?reset=1
http://localhost:8000/hme.html
http://localhost:8000/hme.html?reset=1
```

Email/password Auth is enabled and email confirmation is required. Supabase's
default email sender has low production limits; configure a trusted custom SMTP
provider in **Authentication → Emails → SMTP Settings** before opening
registration publicly. Store SMTP credentials in the Supabase dashboard, never
in GitHub or browser code.

Google and Apple sign-in are optional. The providers are currently disabled;
enable them in **Authentication → Sign In / Providers** only after supplying
credentials from the corresponding provider consoles. Never commit OAuth client
secrets.

## 3. Create and publish the GitHub repository

The public source repository is intended to be `korirblessy/Vybely`. On its
`main` branch, GitHub Actions deploys the static files when a commit is pushed.
The workflow is in `.github/workflows/deploy.yml`.

In **Repository Settings → Pages**, choose **GitHub Actions** as the build and
deployment source. The workflow needs these repository permissions:

- **Settings → Actions → General → Workflow permissions:** allow workflows to
  read and write repository contents if required by the Pages deployment
  environment.
- **Settings → Environments:** GitHub Actions creates/uses the `github-pages`
  environment for the deployment.

The workflow grants the Pages deployment job only the `pages: write` and
`id-token: write` permissions it needs. Review Actions logs after the first
push; a successful deployment is available from the Pages settings.

## 4. Connect the custom domain

The repository includes a `CNAME` file for `app.vybely.com`. At the DNS
provider for `vybely.com`, create a CNAME record:

| Type | Host | Value |
| --- | --- | --- |
| CNAME | `app` | `korirblessy.github.io` |

Do not create a CNAME for `app` if there is already an A/AAAA/CNAME record at
that host. Remove conflicting records first. Wait for DNS and HTTPS
provisioning, then verify `https://app.vybely.com` loads and that GitHub Pages
reports the domain as verified. DNS configuration is performed at the domain
provider; it cannot be committed to this repository.

## 5. Run locally

From the repository root:

```sh
python3 -m http.server 8000
```

Open <http://localhost:8000/hme.html>. Supabase allows this local redirect
because it is listed above. Do not use `file://`.

## 6. Supabase client configuration

`supabase-config.js` contains the Supabase project URL and browser-safe
publishable key. The key is intentionally exposed to browsers. Database access
must remain protected by the migration's row-level-security policies.

If moving to another Supabase project, replace both public values in
`supabase-config.js`, run the migration on that project, and configure its Auth
redirects and storage. Never put a `service_role` key or secret key in this
file. See [operations and security](OPERATIONS.md).

## Deployment checklist

- [ ] `supabase.sql` completed successfully in the intended Supabase project.
- [ ] Six application tables, policies, functions, Auth trigger, and photo
      bucket are present.
- [ ] Site URL and production/local Auth redirect URLs are configured.
- [ ] Production SMTP is configured and a confirmation email is tested.
- [ ] GitHub Pages is enabled with the Actions workflow.
- [ ] DNS points `app.vybely.com` to GitHub Pages and HTTPS works.
- [ ] Registration, email confirmation, profile creation, photo upload,
      discovery, mutual matching, messaging, blocking, and password recovery
      are tested with two test accounts.
