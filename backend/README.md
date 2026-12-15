# Standalone FCM notification backend

This Node.js worker sends notifications to the Vendor only, for newly confirmed bookings, without deploying Firebase Cloud Functions. It uses Firebase Admin on a trusted server;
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
- `VENDOR_FCM_TOKEN` (optional): private override for the trusted Vendor phone token. Normally the worker reads the token from `vendorPushRegistration/primary`.

## Run locally

Keep the service-account JSON outside the repository. In PowerShell:

```powershell
$env:FIREBASE_SERVICE_ACCOUNT_JSON = Get-Content "C:\secure\stadium-service-account.json" -Raw
npm install
npm start
```

The process exposes only `GET /health`; it does not expose a public send
endpoint. Booking delivery is driven by Firestore listeners. The Vendor app
writes its token and platform to `vendorPushRegistration/primary` at startup
and whenever Firebase rotates the token. The raw token is never logged. The
Customer app does not register FCM tokens and does not receive push or inbox notifications.
`VENDOR_FCM_TOKEN` can be used as an optional private override.

## Deploy without Firebase Blaze

Deploy this directory as a Node web service on an external host (for example,
Render). Set the JSON value in the host's private environment settings. Do
not commit or upload the key file. This uses no Cloud Functions deployment
and therefore does not require enabling Blaze for Cloud Functions.

A sleeping/free host cannot guarantee immediate delivery: notifications are
sent only while the worker is awake and its Firestore listeners are connected.
An always-on host is required for near-real-time delivery. FCM delivery also depends on device connectivity and
notification permissions.

## Delivery behavior

- Firestore `onSnapshot` listeners watch confirmed bookings and the Vendor registration document. Booking events created after the persisted startup cutoff are sent once to the registered Vendor phone.
- Counts confirmed seats across every slot in the show.
- Calculates capacity as the actual number of slot documents multiplied by 47.
- No notifications are generated for Customer show/slot changes, cancellations, or deletions. Customer FCM token registration and Customer notification inbox delivery have been removed.
- Booking and Vendor-token changes are event-driven Firestore listeners; there is no periodic full-database polling. Firestore reconnects listeners after transient network loss.
- Uses a Firestore transaction and a short processing lease to prevent normal
  concurrent duplicate sends and to retry failed Vendor sends with bounded backoff.
- The Vendor Flutter app keeps its existing local notification inbox. The local booking watcher is opt-in and disabled by default to avoid duplicating backend booking pushes.

As with any external push service, a process crash after FCM accepts a message
but before the sent marker is committed can cause a rare duplicate on retry.
