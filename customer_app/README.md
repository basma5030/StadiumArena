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

**Server-triggered push notifications are currently disabled.** The trusted
Firebase Cloud Functions source exists in the repository but has not been
deployed to Firebase Live. The project is on the Firebase Spark plan, and no
billing upgrade has been enabled.

The Notifications screen therefore displays an availability notice. It may
show previously saved inbox records, but new vendor edits, cancellations, or
deletions will not create customer inbox entries or push notifications until
the backend functions are deployed and push is enabled in the app build.

After the trusted backend is deployed, opt in to FCM for a build with:

```bash
flutter run --dart-define=ENABLE_FCM_PUSH=true
```

Do not use this flag as evidence that server notifications are live before the
Functions deployment is complete.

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
