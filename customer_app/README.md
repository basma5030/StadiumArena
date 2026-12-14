# Customer App — Stadium Arena

The Customer app lets registered customers browse active shows, inspect time
slots, and book seats. Customers must sign in before confirming a booking.

## Current features

- Browse active shows and search by show title.
- View show details and the available time slots.
- Register, sign in, and sign out with Firebase Authentication.
- Book available seats. Each slot has 47 seats, and bookings are written
  transactionally so two customers cannot confirm the same seat.
- See live seat availability while other customers book.

## Notification status

Customer inbox entries and push notifications for show/slot updates are
created by the separately hosted trusted Node notification worker. It uses
Firebase Admin credentials stored only as a private backend-host secret; no
Cloud Functions deployment or Firebase Blaze upgrade is required.

The worker listens for show and slot changes, writes one persistent inbox
entry per affected customer with a confirmed booking, and sends to that
customer's registered device tokens. Image-only show edits and slot
`available` / `full` transitions do not generate notifications. A show
cancellation generates one show-level notification.

Customer FCM registration remains tied to the signed-in customer's own
`users/{uid}/devices/{deviceId}` document. Push delivery requires the worker
to be running and connected to Firestore, plus valid device tokens and
notification permissions. The in-app inbox remains the durable record.

## Run

```bash
cd customer_app
flutter pub get
flutter run
```

For local Firebase emulators:

```bash
firebase emulators:start --only auth,firestore --project stadium-arena-2026
flutter run --dart-define=USE_FIREBASE_EMULATORS=true
```
