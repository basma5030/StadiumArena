# Standalone FCM notification backend

This Node.js worker sends Vendor booking notifications without deploying
Firebase Cloud Functions. It uses Firebase Admin on a trusted server;
Firebase Admin performs the Service Account + OAuth 2.0 exchange and refreshes
access tokens automatically.

## Security

- Never put the service-account JSON, private key, or OAuth access token in
  either Flutter app, Git, or a public build artifact.
- Configure `FIREBASE_SERVICE_ACCOUNT_JSON` only as a private environment
  secret on the backend host.
- Use a dedicated service account with the minimum required IAM permissions:
  Firestore read access and Firebase Cloud Messaging send permission.
- Vendor booking alerts are sent directly to the single provisioned Vendor phone using its FCM registration token. FCM topics are not used for private booking data.
- The Vendor app registers its current FCM token in the write-only `vendorPushRegistration/primary` document. `VENDOR_FCM_TOKEN` is an optional private override; never put a token in Git or log it.

## Environment

- `FIREBASE_SERVICE_ACCOUNT_JSON` (required): complete service-account JSON.
- `PORT` (optional, default 8080): health-check server port.
- `POLL_INTERVAL_MS` (optional, default 30000; minimum 10000): polling interval.
- `VENDOR_FCM_TOKEN` (required for Vendor booking pushes): current FCM registration token copied from the trusted Vendor phone. Update this host secret if Firebase rotates the token.

## Run locally

Keep the service-account JSON outside the repository. In PowerShell:

```powershell
$env:FIREBASE_SERVICE_ACCOUNT_JSON = Get-Content "C:\secure\stadium-service-account.json" -Raw
npm install
npm start
```

The process exposes only `GET /health`; it does not expose a public send
endpoint. Booking delivery is driven by Firestore records. The Vendor app prints
its current FCM registration token during initialization and whenever it rotates;
copy it from the trusted device logs into the private `VENDOR_FCM_TOKEN` host
secret. Treat the token as confidential and never paste it into source control.

## Deploy without Firebase Blaze

Deploy this directory as a Node web service on an external host (for example,
Render). Set the JSON value in the host's private environment settings. Do
not commit or upload the key file. This uses no Cloud Functions deployment
and therefore does not require enabling Blaze for Cloud Functions.

A sleeping/free host cannot guarantee immediate delivery: notifications are
sent when the worker is awake and polling. An always-on host is required for
near-real-time delivery. FCM delivery also depends on device connectivity and
notification permissions.

## Delivery behavior

- Firestore `onSnapshot` listeners watch confirmed bookings, shows, slots, and the Vendor registration document. Booking events created after the persisted startup cutoff are sent once to the registered Vendor phone.
- Counts confirmed seats across every slot in the show.
- Calculates capacity as the actual number of slot documents multiplied by 47.
- Show/slot listeners detect meaningful changes (show title, description, date, status; slot label, start time, cancellation). Image-only edits do not notify. Slot `available`/`full` transitions are normalized and do not notify.
- For each detected change, writes an inbox item under every customer with a confirmed booking for that show (or slot) and sends to that customer's registered device tokens.
- Persists per-device delivery markers so a later poll retries failed sends without resending to devices already marked sent.
- The first poll establishes a baseline for existing shows and slots; it does not send retroactive update alerts for changes made before the worker first observed them.

Show, slot, booking, and Vendor-token changes are event-driven Firestore listeners; there is no periodic full-database polling. Firestore reconnects listeners after transient network loss.
- Reserves each Show/Slot transition in Firestore with a monotonically increasing per-record sequence and a stable pending event ID. Retries reuse that ID, while a repeated state cycle receives a new ID.
- Uses a Firestore transaction and a short processing lease to prevent normal
  concurrent duplicate sends and to retry failed sends on a later poll.
- The Vendor Flutter app keeps its existing local notification inbox. The local booking watcher is opt-in and disabled by default to avoid duplicating backend booking pushes.

As with any external push service, a process crash after FCM accepts a message
but before the sent marker is committed can cause a rare duplicate on retry.
