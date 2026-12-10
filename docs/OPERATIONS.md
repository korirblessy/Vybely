# Operations, security, and troubleshooting

## Before launch

Use two test accounts and verify the full experience: register and confirm
email, complete profiles, upload and remove photos, discover members, like
each other, message, mark notifications read, block/unblock as expected, and
complete password recovery. Confirm behavior in a private browser session as
well as a signed-in session.

Keep a backup/export of production data before applying schema changes. The
current migration is idempotent for its app objects, but changes to existing
constraints, rows, or storage settings still affect the live project. Review
each SQL change before running it.

## Keys and public source

- A Supabase publishable key is expected in `supabase-config.js` and in browser
  network requests. Protect data with RLS and narrowly scoped grants.
- Never commit Supabase `service_role` or secret keys, database passwords,
  SMTP credentials, OAuth client secrets, access tokens, or member data.
- Configure mail and OAuth credentials directly in the relevant provider
  dashboards. Do not put credentials in Actions variables unless a future
  deployment step genuinely requires them.
- Do not disable RLS to fix a client permissions error. Inspect the failed
  operation, table grants, policy predicates, and authenticated session instead.
- Profile photos are publicly readable. Do not upload sensitive images. Upload
  and deletion are limited by Storage policies to the owning member's folder.
- Do not commit generated user uploads or production data.

## Authentication and providers

Email confirmation is required. If a link returns to the wrong page, compare
the exact callback URL with **Authentication → URL Configuration** and ensure
the production host has working HTTPS. Password recovery returns to
`hme.html?reset=1`.

Supabase's built-in email sender has restrictive limits and is not suitable for
reliable public production use. Configure and test a trusted SMTP provider
before launch. Google and Apple buttons require their providers to be enabled
and configured in Supabase; they remain unavailable until those provider
credentials are set up.

## Data access checks

The browser uses the Supabase REST, Auth, and Storage APIs. When a request fails:

1. Check the browser console and the displayed error message.
2. Confirm the user has an active session and the page is served over HTTP(S).
3. Check **Logs → Auth** for sign-in and confirmation issues.
4. Check the Supabase API/database logs for SQL, grant, or RLS errors.
5. Test only with test accounts; don't loosen RLS or grants as a diagnostic
   shortcut.

The `get_discovery_profiles()` and `submit_swipe()` functions require an
authenticated member with an active profile. Matches and messages are hidden
after a block. A profile becomes discoverable only when required profile
fields, adult age, interests, and a valid photo are present.

## GitHub Pages

Every push to `main` and manual workflow dispatch deploys the repository to
GitHub Pages. Review the workflow run under **Actions**. A workflow failure is
not evidence that the Supabase database or Auth is unavailable: diagnose the
Pages job separately.

To roll back the website, revert the offending Git commit and push to `main`.
Database changes are not automatically rolled back with website deployments;
use an explicit, reviewed migration and a database backup.

## Incident response

For a suspected exposed secret, revoke/rotate it with the issuing provider
immediately, review recent access, then remove it from the current source.
Deleting a value in a later commit does not erase it from Git history.
Publishable Supabase keys are not secrets; a service-role key, database
password, SMTP password, and OAuth client secret are.

For account abuse, inspect Supabase Auth logs, disable affected Auth accounts
through the dashboard, and review the relevant data-access policies. Preserve
necessary logs and backups while investigating.
