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

## Booking notifications (real time, also when the app is closed)

A background **foreground service** (`flutter_background_service`) runs
`BookingWatcher`, which listens to the slots of every active show. Each time
a slot's `totalBooked` increases, the vendor gets a **local notification**
("New booking: <show>" — "<slot>: N new seats booked. Total booked X/47").

- Started automatically by the Vendor app on Android. It can keep working
  after the vendor swipes the app away while Android keeps the foreground
  service alive. Android shows a permanent notification "Watching for new
  bookings…" while the service runs (Android requirement).
- This local watcher is the Spark/no-cost path. If a trusted Cloud Functions
  backend is ever deployed, build with
  `--dart-define=ENABLE_LOCAL_BOOKING_WATCHER=false` to avoid duplicate
  booking alerts from the local watcher and FCM.
- The last total per slot is saved (SharedPreferences). When the app starts
  after being stopped, bookings made meanwhile are notified once.
- No notification for a failed booking (nothing is written) or a slot edit.
- Reads slot documents only — never the `bookings` collection.
- **Bookings summary** notification every time the vendor opens the app
  (and when coming back after more than 30 s away): booked seats per slot
  and the total.
- Android 13+ asks for the notification permission the first time.
- **Limits:** after Force Stop or a phone restart nothing runs until the app
  is opened again (then missed bookings are notified). The Cloud Functions
  source is present but is NOT deployed on the current Spark plan; therefore
  FCM booking/customer-registration/show-update pushes are not live. iOS does
  not allow this kind of service; there it works while the app runs.

## Images

Firebase Storage is not used (no Blaze plan). The picked image is resized by
`image_picker` (max 1280 px, quality 75) and, if needed, re-compressed with the
`image` package until the Base64 string is **≤ 700 KB**. It is stored in the
show document as `imageBase64`. `ShowService` also checks that the whole show
document stays below Firestore's **1 MiB** limit.

## Run

```bash
cd vendor_app
flutter pub get
flutter run                                         # real Firebase project
flutter run --dart-define=USE_FIRESTORE_EMULATOR=true   # local emulator
# real phone + emulator on your PC:
flutter run --dart-define=USE_FIRESTORE_EMULATOR=true \
            --dart-define=FIRESTORE_EMULATOR_HOST=<your-PC-LAN-IP>
```

Start the emulator from the repository root (port **8085**, see `firebase.json`):

```bash
firebase emulators:start --only firestore --project stadium-arena-2026
```

## Tests

```bash
cd stadium_shared && flutter test     # ShowService CRUD / limits / search
cd vendor_app && flutter test         # app smoke tests + image compression
cd database_setup && npm install && npm test   # rules tests (emulator must be running)
```

## Security note (read before the discussion)

Vendor writes on `shows` / `slots` are allowed **without Authentication**
(project decision). The Firestore rules only check the *shape and limits* of
the data (field types, 47 seats, max 5 slots, slot inside the show day, image
size, booking fields untouched, booked slots never deleted). They **cannot**
prove that a request comes from this app — anyone with the project config
could write well-formed data. This is a documented trade-off for the course
project, **not** a production-ready design. The vendor never reads `bookings`.
