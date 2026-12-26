# Shared backend

See [voice onboarding](ONBOARDING.md) for the optional Supabase registration flow, migration review, admin access, OpenWA setup and phone tests. The instructions below describe the existing SQLite default.

From this folder run `npm.cmd ci` on a fresh checkout, `npm.cmd test` for local tests and `npm.cmd start` to serve the website and API.

Copy .env.example to .env only if .env is missing. Use the matching Twilio account SID, auth token, caller ID and verified destination. Keep trial mode unless the account is upgraded. SARVAM_API_KEY enables response interpretation.

The website uses PORT (default 3000). Forward only WEBHOOK_PORT (default 3001) through the public HTTPS tunnel. Set PUBLIC_BASE_URL to the tunnel origin without a path. Restart Node after changing .env or when the tunnel address changes.

Completed registrations are stored in registrations.sqlite beside registrations.js. Keep this file private. Stop the server before moving it. Run `node registrations.js` only in a private terminal to view records.
