# Shared backend

From this folder run `npm.cmd ci` on a fresh checkout, `npm.cmd test` for local tests and `npm.cmd start` to serve the website and API.

Copy .env.example to .env only if .env is missing. Use the matching Twilio account SID, auth token, caller ID and verified destination. Keep trial mode unless the account is upgraded. SARVAM_API_KEY enables response interpretation.

The website uses PORT (default 3000). Forward only WEBHOOK_PORT (default 3001) through the public HTTPS tunnel. Set PUBLIC_BASE_URL to the tunnel origin without a path. Restart Node after changing .env or when the tunnel address changes.

Registration and booking data use Supabase. Configure SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY in backend/.env. See [OpenWA development setup](../docs/OPENWA.md) for optional WhatsApp and the local queue tests.
