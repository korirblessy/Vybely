# Vybely Supabase setup

For the complete architecture, GitHub Pages deployment, security, and
operations instructions, see [the project documentation](docs/DEPLOYMENT.md),
[architecture](docs/ARCHITECTURE.md), and
[operations guide](docs/OPERATIONS.md).

## 1. Apply the database schema

In the Supabase dashboard, open **SQL Editor**, paste the contents of `supabase.sql`, and run it. The script creates the profile, swipe, match, message, notification, and block tables, enables row-level security, and adds the database functions and triggers used by the app. It also creates the public `profile-photos` Storage bucket with owner-only upload/delete policies.

Run this before creating or registering member accounts. The migration also creates incomplete profile records for existing Auth users. If you already ran an earlier version of this SQL, run the updated script again to add the photo columns and Storage bucket policies. Existing profile photos are backfilled into each member’s gallery. Members can upload up to 3 JPEG, PNG, WebP, or AVIF photos, up to 5 MB each. Photos are publicly readable so they can be shown on member cards; only the signed-in owner can upload or delete files in their own folder.

## 2. Configure Auth redirects

In **Authentication → URL Configuration**, set the Site URL to
`https://app.vybely.com` and add these app URLs to the Redirect URLs allowlist:

- `https://app.vybely.com/hme.html`
- `https://app.vybely.com/hme.html?reset=1`
- `http://localhost:8000/hme.html`
- `http://localhost:8000/hme.html?reset=1` for local development

Email confirmation is enabled. Configure a trusted SMTP provider before
launching publicly because Supabase's default email sender has strict limits.
Google and Apple buttons only work after their providers are enabled in
Supabase Auth. Supabase Auth logs are available in the project dashboard under
**Logs → Auth**.

## 3. Serve the app over HTTP(S)

Do not open the HTML files with `file://`; Supabase Auth requires a web origin. For local testing, from the Desktop folder run:

```sh
python3 -m http.server 8000
```

Then open `http://localhost:8000/hme.html`. The GitHub Actions workflow deploys
the static files to GitHub Pages when commits are pushed to `main`.

## 4. Public client key

`supabase-config.js` contains the project URL and browser-safe publishable key. Publishable keys are intended to be visible in browser code; the database relies on row-level security for access control. Never put a `service_role` or secret key in this project.

New members must confirm their email if required, sign in, and complete an adult profile before they appear in discovery. Profile photos upload directly to Supabase Storage; the first photo is used on discovery cards and all uploaded photos appear on the member profile. Recommendations prioritize shared interests and the same drink. A match is created only after both members like each other. Swipe actions are recorded in the private `swipes` table. Blocks remove the match and its conversation and prevent rediscovery in either direction.
