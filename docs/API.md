# Shared HTTP API

The development server listens on 127.0.0.1:3000 on the host PC. A physical phone needs a separately configured reachable API address. The voice tunnel serves webhook routes only.

| Method and path | Behavior |
| --- | --- |
| GET /api/health | Returns JSON with ok set to true |
| GET /api/countries | Returns pairs of country code and calling prefix |
| POST /api/call | Requests a real phone call. Requires JSON phone in E.164 format and consent set to true. Optional aadhaarLast4 is a four-digit string or empty. Returns HTTP 202 with sid and status on acceptance, or an error field on failure |
| POST /api/voice | Twilio form callback returning initial TwiML |
| POST /api/handle-keypress | Twilio form callback for conversation turns returning TwiML |

App clients should use the first three endpoints only. Never log webhook URLs with query parameters or caller data.

## Optional WhatsApp transport

POST /api/call accepts a separate boolean whatsappConsent, default false. The signed Twilio status callback POST /api/call/ended records completed calls. POST /api/openwa accepts signed raw OpenWA JSON and returns 202 after durable enqueue or deduplication, 204 for ignored events, 403 for invalid signatures and 503 on a storage failure. Both provider routes live on the webhook sub-app. See [OpenWA](OPENWA.md) for worker states and the reservation boundary.
