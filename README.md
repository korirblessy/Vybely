# Vybely

Vybely is a static, browser-based social discovery app. Members create profiles,
discover people, like or pass, match when interest is mutual, and message their
matches. Supabase provides authentication, PostgreSQL, row-level security, and
profile-photo storage.

## Get started

1. Follow [the deployment guide](docs/DEPLOYMENT.md) to configure Supabase and
   publish the site with GitHub Pages.
2. To run locally, start a static HTTP server from the repository root:

   ```sh
   python3 -m http.server 8000
   ```

3. Open <http://localhost:8000/hme.html>.

Do not open the HTML files using `file://`; Supabase Auth needs an HTTP(S)
origin.

## Documentation

- [Architecture and data model](docs/ARCHITECTURE.md)
- [Deployment and Supabase setup](docs/DEPLOYMENT.md)
- [Operations, security, and troubleshooting](docs/OPERATIONS.md)
- [Supabase SQL migration](supabase.sql)

## Project files

| File | Purpose |
| --- | --- |
| `hme.html` | Landing page, sign-in, registration, and password recovery |
| `swipe.html` | Profile discovery and swipe actions |
| `my-profile.html` | Create and edit the signed-in member's profile |
| `profile.html` | View a member profile |
| `inbox.html` | Matches, conversations, and notifications |
| `auth.js` | Supabase Auth flows and signed-in navigation |
| `backend.js` | Supabase data access, RPC calls, and profile-photo storage |
| `supabase-config.js` | Browser-safe Supabase project URL and publishable key |
| `supabase.sql` | Database schema, RLS policies, functions, triggers, and storage |
| `.github/workflows/deploy.yml` | GitHub Pages build and deployment |

## Security

`supabase-config.js` contains a Supabase publishable key. Publishable keys are
designed to be used in browser code; they do not replace database security.
The SQL migration enables row-level security and defines access policies.
Never add a Supabase `service_role` key, secret key, SMTP password, OAuth client
secret, or other credentials to this public repository.

See [operations and security](docs/OPERATIONS.md) before changing database
policies or handling a reported security issue.
