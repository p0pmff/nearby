# Nearby

Live friend map with satellite view, usernames, friend requests, per friend privacy, driving detection, 5 day history, arrival alerts, Google sign in, bans and a GitHub release updater. It runs on Supabase (Auth, Postgres with row level security, Realtime). No Edge Functions or servers.

## Setup

1. Create a Supabase project.
2. Open SQL Editor and run each file in `supabase/migrations` in order: 0001, 0002, 0003, then 0004.
3. Google sign in: in Google Cloud create an OAuth client of type Web application. Add `https://<project-ref>.supabase.co/auth/v1/callback` as an authorized redirect URI. In Supabase go to Authentication, Providers, Google, paste the client ID and secret and enable it. No SHA-1 or google-services.json is needed any more.
4. Supabase, Authentication, URL Configuration: set Site URL to `https://yourname.github.io/<repo>/` and add these Redirect URLs: `https://yourname.github.io/<repo>/**` and `com.nearby.app://login-callback`. Turn off email sign ups (Providers, Email) so Google is the only way in.
5. Add the repo secrets listed below (update nearby-secrets/setup.sh to match).
6. Settings, Pages, Source: GitHub Actions. Push to main and Pages deploys.
7. Push a tag such as v2.0.0 to build and publish the signed APK and update bundle.

Repo secrets: `SUPABASE_CONFIG` (JSON like `{"url":"https://<ref>.supabase.co","anonKey":"<anon public key>"}`), plus the unchanged keystore secrets (`KEYSTORE_B64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD`). The anon key is public by design; the row level security policies in the SQL protect the data. Never put the service role key in the app.

Android sign in opens Google in a Chrome tab and returns through the `com.nearby.app://login-callback` link, which the APK workflow adds to the manifest.

## Notifications on the free plan

There is no server, so alerts are made on each phone. While the app is running (it keeps a location service alive in the background) it notices when a friend arrives at or leaves one of your places, starts moving, sends a request or when a broadcast is added in the dashboard, and shows a notification. If the app is fully closed or the phone kills it, no alerts arrive until it is opened. Real push when the app is closed needs a server (Cloud Functions on the Blaze plan).

## Free plan limits

Supabase has no per request read or write cap, but the free plan limits database size (500 MB), monthly active users, Realtime messages and concurrent Realtime connections, and pauses projects that are inactive for a week. The app writes your location when you move 20 m (at most every 10 seconds) or every 3 minutes, and each app reloads its lists once a minute as a safety net, so it suits a small group of friends.

## Managing users

There is no in-app admin. Use the Supabase dashboard: Authentication, Users to view or delete accounts (everything that belongs to an account is deleted too). To ban someone, add a row in Table Editor, bans (user_id, type "permanent" or "temporary", until as epoch milliseconds or empty). To send a notification to everyone, add a row in broadcasts (title, body). Dashboard edits bypass row level security.

## Updates

Every release (tag vX.Y.Z) publishes nearby.apk, a small bundle zip and a note with the minimum APK version. When the app opens it checks the latest release. If a newer one exists the app is locked until it updates. Normal updates download only the bundle zip. If a release changes plugins or Android settings (v2.0.0 does: sign in moved to Supabase), raise minApk in package.json: the app then downloads the APK into its private cache, opens the installer and deletes it afterwards. The web version is never locked.

## Android background location

The app runs a foreground service with a notification while sharing. Choose Allow all the time for location and turn off battery optimization for Nearby.

## History

Points are saved when you move about 50 m or every 10 minutes, and each app deletes its own points older than 5 days. Friends only see it if you turn on Share my 5 day history.

## Local

npm install, npm run build, then serve www.

## Friend links, playback, battery alerts

My QR code (You, then QR) shows a code anyone can scan with a phone camera. It opens the website and adds you as a friend after they sign in. Open any History to play the route back, scrub it and change the speed. In Permissions, Low battery alert picks the level at which a friend's phone triggers a notification.

## Testing checklist (two accounts)

1. Sign in with two Google accounts and add each other by code, then by username and request.
2. Open the map on both: each sees the other and moves live.
3. Pause sharing on one: the other stops seeing it. Resume: it returns.
4. Turn on history sharing and play back a route.
5. Scan the QR code from a phone camera and check the friend is added.
6. Add a place on one phone, walk in and out, and check the other gets an arrival alert.
7. Set a low battery level and check the alert when the other phone falls below it.
8. Add a row in the bans table and check the banned screen appears. Delete the row and tap Try again.
9. Crash reports appear in Table Editor, client_errors.
