# vendor_app — Stadium Arena Vendor

Vendor app for managing shows and their time slots (Member 2).
There is **no vendor login**: the app opens directly on the list of shows.

## Features

- Shows list with loading / empty / error + retry states.
- Add show: title, description, date, image from **Gallery or Camera**.
- Edit show (title, description, date, image). `createdAt` never changes.
  Changing the date moves all slots to the new day; refused once seats are booked.
- Delete show:
  - no booked seats → the show and all its slots are deleted;
  - booked seats → **soft delete**: show and slots become `cancelled`,
    hidden from customers, bookings are kept.
- Slots: add (label + start time on the show day), edit, delete, cancel.
  - max **5 slots per show** (in total, not per day);
  - **47 seats** per slot, fixed;
  - the time of a slot with booked seats cannot change (label only);
  - a slot with booked seats cannot be deleted — it can be cancelled.
- State management: Provider (`ShowsController`, `SlotsController`).
  Widgets never call Firestore directly; all writes go through `ShowService`
  in `stadium_shared`.

## Booking notifications

The Spark-compatible local `BookingWatcher` monitors slot documents while
Android allows its foreground service to run. It shows local notifications
when booked-seat totals increase. This is **not FCM push** and is not a
guaranteed background delivery mechanism: Android Force Stop or a phone
restart stops monitoring until the app is opened again.

The Vendor FCM integration remains in source for future use, but is disabled
by default because the trusted Cloud Functions have not been deployed on the
current Firebase Spark project. No billing upgrade or Functions deployment
has been performed. To opt in after the backend is deployed, build with:

```bash
flutter run --dart-define=ENABLE_FCM_PUSH=true
```

When server-side booking notifications are live, set
`--dart-define=ENABLE_LOCAL_BOOKING_WATCHER=false` to avoid duplicate local
and FCM booking alerts. Android notification permission for the local watcher
is still requested where required.

## Images

Firebase Storage is not used (no Blaze plan). The picked image is resized by
`image_picker` (max 1280 px, quality 75) and, if needed, re-compressed with
the `image` package until the Base64 string is **≤ 700 KB**. It is stored in
the show document as `imageBase64`. `ShowService` also checks that the whole
show document stays below Firestore's **1 MiB** limit.

## Run

```bash
cd vendor_app
flutter pub get
flutter run
flutter run --dart-define=USE_FIRESTORE_EMULATOR=true
```

Start the emulator from the repository root (port **8085**, see `firebase.json`):

```bash
firebase emulators:start --only firestore --project stadium-arena-2026
```

## Tests

```bash
cd stadium_shared && flutter test
cd vendor_app && flutter test
cd database_setup && npm install && npm test
```

## Security note

Vendor writes on `shows` / `slots` are allowed **without Authentication**
(project decision). The Firestore rules only check the shape and limits of
the data. They cannot prove that a request comes from this app — anyone with
the project config could write well-formed data. This is a documented
trade-off for the course project, **not** a production-ready design. The
vendor never reads `bookings`.
