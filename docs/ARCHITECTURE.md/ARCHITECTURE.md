# Architecture and data model

## Runtime

Vybely is a static multi-page application. The HTML pages load
`@supabase/supabase-js` v2 from jsDelivr, followed by `supabase-config.js` and
`backend.js`. The authentication page also loads `auth.js`. There is no
application server: the browser talks directly to Supabase using the public
publishable key and the signed-in member's access token.

Shared appearance and theme behavior live in `theme.css` and `theme.js`.
`index.html` redirects the site root to `hme.html`.

## Main flows

- Registration uses Supabase email/password Auth. The database trigger creates
  an incomplete profile as soon as the Auth user is inserted.
- Members confirm their email when required, sign in, and complete an adult
  profile before discovery is enabled.
- Photos upload to the public `profile-photos` bucket under a folder named for
  the signed-in member's UUID. Uploads are limited to three JPEG, PNG, WebP, or
  AVIF images of up to 5 MB each.
- `get_discovery_profiles()` returns active, eligible profiles while excluding
  the current member, prior swipes, matches, and either-direction blocks.
- `submit_swipe()` validates and records a like or pass. A database trigger
  creates a match and notifications only when both members like each other.
- Matches can message each other. A trigger creates a notification for the
  recipient when a message is sent.
- Blocking a member removes the pair's match, swipes, and related
  notifications and prevents discovery or further messaging.
- Password recovery returns to `hme.html?reset=1` and uses Supabase's
  `PASSWORD_RECOVERY` auth event to show the password update form.

## Database objects

The migration in `supabase.sql` creates or updates six application tables:

| Table | Contents and access |
| --- | --- |
| `profiles` | Member details, profile state, interests, and photo URLs/paths. Active profiles are visible to signed-in members; each member can update their own record. |
| `swipes` | Private like/pass actions. Members can read their own swipe rows; writes happen through the `submit_swipe()` RPC. |
| `matches` | A sorted, unique pair created for mutual likes. Only unblocked participants can read a match. |
| `messages` | Conversation messages associated with a match. Only unblocked participants can read or send messages. |
| `notifications` | Match and message notifications. Recipients can read and mark their own notifications as read. |
| `blocks` | Member block relationships. Members can manage their own block list. |

All six tables have row-level security enabled. The migration grants only the
table and column privileges needed by the browser client; policies provide
row-level access checks.

## Database functions and triggers

The migration defines eight functions:

- `touch_updated_at()` maintains profile update timestamps.
- `create_profile_for_new_user()` creates a profile after an Auth user is
  inserted.
- `is_blocked_between()` checks block state for a participant pair.
- `create_match_for_mutual_likes()` creates a match and notifications after a
  mutual like.
- `notify_match_message()` creates a notification after a message.
- `remove_relationships_on_block()` cleans up relationships after a block.
- `get_discovery_profiles()` returns eligible discovery profiles.
- `submit_swipe()` validates and records a swipe and reports match state.

The Auth-user trigger creates profiles for new users. The SQL script also
backfills incomplete profile records for existing Auth users.

## Storage

The `profile-photos` bucket is public-read so photos can appear on profile and
discovery cards. Upload, update, and delete policies require the first path
segment to match the authenticated user's UUID. Bucket limits are 5 MB and
JPEG, PNG, WebP, or AVIF only.

## Browser API modules

`backend.js` wraps Supabase access for Auth user lookup, profile reads and
updates, discovery, swipes, matches, messages, notifications, blocks, and
storage. Supabase errors are thrown to the calling page to display; the module
does not contain a service-role key or other server-side credential.
