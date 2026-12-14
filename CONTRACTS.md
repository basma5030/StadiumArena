# Stadium Arena – Team Technical Contracts



**Project:** Stadium Arena Match Booking System

**Purpose:** Define shared data structures, service APIs, responsibilities, and integration rules for all team members.



---



## 1. Project Structure



The project contains three main Flutter packages:



- `customer_app`: Customer-facing application.

- `vendor_app`: Vendor-facing application.

- `stadium_shared`: Shared Firestore models, constants, and services.



Both applications use the local `stadium_shared` package.



## 2. Firestore Database Structure



### Collections



| Collection | Purpose |

|---|---|

| `shows` | Matches and events |

| `users` | Customer profiles |

| `bookings` | Customer reservations |

| `vendorNotificationEvents` | Idempotency records for Vendor booking pushes (trusted backend only) |\n| `backendNotificationEvents` | Idempotency and retry state for customer show/slot notifications |\n| `backendNotificationState` | Durable listener baselines and pending transitions |\n| `vendorPushRegistration` | Write-only registration for the single Vendor phone (`primary`) |

| `users/{uid}/notifications` | Persistent Customer notification inbox |



### Subcollections



- `shows/{showId}/slots/{slotId}`
- `users/{uid}/devices/{token}` — Customer FCM token registrations
- `users/{uid}/notifications/{notificationId}` — Customer inbox items



## 3. Shared Constants and Limits



- Total seats per slot: **47**

- Valid seat numbers: **1–47**

- Maximum slots per show: **5**



### Show Status Values



- `active`

- `cancelled`

- `completed`



### Slot Status Values



- `available`

- `full`

- `cancelled`



### Booking Status Values



- `confirmed` (the only status: customers cannot cancel a booking in this design)



### Notification Types



- `show_updated`

- `show_cancelled`

- `show_deleted`



## 4. Data Models



### 4.1 Show

Firestore path: `shows/{showId}`

| Field | Type | Requirement |
|---|---|---|
| `title` | String | Required, 1–100 chars (trimmed) |
| `description` | String | Required, 1–2000 chars (trimmed) |
| `imageBase64` | String | Required on create. Compressed JPEG as Base64 (no `data:` prefix), max 700 KB (716,800 chars) |
| `showDate` | Timestamp | Required. Start of the show's day (local midnight) |
| `status` | String | Required: `active` / `cancelled` / `completed` |
| `createdAt` | Timestamp | Required. Set by server on create, never changes |
| `updatedAt` | Timestamp | Optional. Server time of the last vendor edit |
| `titleLowercase` | String | Required. `title.trim().toLowerCase()` (search) |
| `slotCount` | Number | Number of slot documents (0–5). Maintained by `ShowService` in the same transaction as slot create/delete so rules can enforce the 5-slot limit |

Notes:

- Images are **not** stored in Firebase Storage (no Blaze plan). The vendor app compresses the picked image (Gallery or Camera) until the Base64 string is at most 700 KB, and `ShowService` also checks that the whole document stays below the 1 MiB Firestore limit.
- `imageUrl` and `imageStoragePath` are **legacy** fields. They are still accepted by the rules for old demo documents, and `ShowService.updateShow` removes them on the next edit. Do not write them in new code.
- The whole document must stay under 1 MiB (`FirestoreDocumentSize.estimate`).

Current shared model: `ShowModel` (`imageBase64`, `slotCount`, `updatedAt`, `copyWith`).

### 4.2 Slot

Firestore path: `shows/{showId}/slots/{slotId}`

| Field | Type | Requirement |
|---|---|---|
| `label` | String | Required, 1–60 chars |
| `startAt` | Timestamp | Required. Must be on the same day as the show: `showDate <= startAt < showDate + 1 day` |
| `totalSeats` | Number | Always 47 (cannot be changed) |
| `bookedSeats` | Array of integers | Required. Empty on create |
| `totalBooked` | Number | Required. 0 on create, always `bookedSeats.length` |
| `status` | String | `available` / `full` / `cancelled` |
| `updatedAt` | Timestamp | Optional. Server time of the last update |
| `lastBookingId` | String | Optional. Set by the booking transaction to the new booking's ID so rules can match the slot update with its booking |

Rules:

- Seat numbers must be between 1 and 47, no duplicates.
- `totalBooked` must equal `bookedSeats.length`.
- A slot is `full` when all 47 seats are booked, otherwise `available` (unless `cancelled`).
- **A show can contain no more than five slots in total** (not per day).
- The vendor may change `label` at any time, `startAt` only while no seat is booked, and `status` only to `cancelled`. The vendor never writes `bookedSeats`, `totalBooked` or `totalSeats`.
- `bookedSeats` / `totalBooked` / `available↔full` are written only by the booking transaction (Member 5).
- A `cancelled` slot is not bookable and must not be offered to customers.

The parent `showId` comes from the document path. `SlotModel.newEmpty(...)` creates a valid new slot; `hasBookings`, `isCancelled`, `isFull` are helpers.

Current shared model: `SlotModel`.

### 4.3 User



Firestore path: `users/{uid}`



| Field | Type | Requirement |

|---|---|---|

| `uid` | String | Required |

| `name` | String | Required |

| `email` | String | Required; trimmed and normalized to lowercase |

| `createdAt` | Timestamp | Required |

| `updatedAt` | Timestamp | Required |



Customers can access only their own profile according to the current Firestore rules.

`UserModel` currently allows `createdAt` to be absent when constructing or
reading a model. Its `toFirestore()` method writes `uid`, `name`, `email`,
`createdAt`, and `updatedAt`. The current Firestore create rules require
both timestamp fields to be present and equal to the server request time.



Current shared model: `UserModel`.



### 4.4 Booking

Firestore path: `bookings/{bookingId}`

| Field | Type | Requirement |
|---|---|---|
| `userId` | String | Required. Must equal `request.auth.uid` |
| `showId` | String | Required |
| `slotId` | String | Required |
| `seats` | Array of integers | Required. Non-empty, unique, each 1–47, sorted |
| `seatCount` | Number | Required. Equals `seats.length` |
| `status` | String | Always `confirmed` (no cancellation in this design) |
| `createdAt` | Timestamp | Server time of the booking |

The document ID is the booking ID. It is generated once per "Confirm" press and reused on retries (idempotency): a retry with the same ID returns the existing booking instead of booking twice.

Rules:

- A booking is created **only** inside `BookingService.bookSeats`, in the same transaction that adds its seats to the slot (`bookedSeats`, `totalBooked`, `status`, `lastBookingId`, `updatedAt`).
- Customers can read only their own bookings. No update or delete.
- The vendor never reads `bookings`; booked seats come from the slot document.

Shared model: `BookingModel` (`fromFirestore`, `toFirestore`, `validateSeats`, `isValid`).

### 4.5 Customer Notification

Firestore path: `users/{uid}/notifications/{notificationId}`

The standalone trusted Node backend creates one inbox item per affected customer for show/slot changes. The notification ID is derived from the triggering event so retries do not create duplicate inbox items.

Fields:
- `title`, `body`, `type`, `showId`, optional `showTitle` / `slotId`
- `route`, `createdAt`, `isRead`, `deliveryStatus`
- `pushSentAt` is written only after at least one device push succeeds.

Supported types: `show_updated`, `show_cancelled`, `show_deleted`.

### 4.6 Customer Device

Firestore path: `users/{uid}/devices/{token}`

Fields: `token`, `platform` (`android` / `ios`), `updatedAt`. Customers can write and delete only their own device records. The standalone Node backend reads these records to send Customer pushes.

### 4.7 Backend Notification Events and State

The standalone trusted Node backend stores idempotency and delivery state in
`vendorNotificationEvents` (Vendor booking pushes),
`backendNotificationEvents` (Customer show/slot pushes), and
`backendNotificationState` (listener baselines and pending transitions).
The worker uses Firestore `onSnapshot` listeners for bookings, shows, slots,
and Vendor token registration. Slot `available` / `full` transitions and
show image-only changes do not notify customers. A show cancellation produces
one show-level notification, not one notification per slot.

Pending transitions are durable in Firestore and replayed after a worker
restart. Delivery retries use a processing lease and bounded in-memory
backoff. A process crash after FCM accepts a message but before the sent marker
is committed can still cause a rare duplicate.

### 4.8 Vendor Push Registration

Firestore path: `vendorPushRegistration/primary`

Fields: `token`, `platform` (`android` / `ios`), and `updatedAt`.
The Vendor app writes the document at startup and when the FCM token rotates.
Client reads and deletes are denied; the backend reads it using Firebase Admin.
`VENDOR_FCM_TOKEN` is an optional private backend override.

**Security limitation:** because the Vendor app currently has no login, the
registration write is unauthenticated and shape-validated only. Another client
with the Firebase project configuration could overwrite the token. This is a
course-project trade-off, not production device authentication. Do not deploy
this design as production-secure without App Check/device enrollment or Vendor
authentication.

Cloud Functions are not used. The Node worker runs outside Firebase and uses
Firebase Admin credentials stored only as a private host secret.


## 5. Shared Service APIs



### 5.1 ShowService

Location: `stadium_shared/lib/services/show_service.dart`

| Method | Return type | Used by | Notes |
|---|---|---|---|
| `watchActiveShows()` | `Stream<List<ShowModel>>` | both | `status == active`, newest `createdAt` first. Invalid documents are skipped, not fatal |
| `searchShows(query, {limit = 20})` | `Future<List<ShowModel>>` | customer | Prefix search on `titleLowercase` (`trim().toLowerCase()`), active shows only. Empty query → `[]` |
| `getShow(showId)` | `Future<ShowModel?>` | both | |
| `watchSlots(showId)` | `Stream<List<SlotModel>>` | both | Ordered by `startAt`. Invalid documents are skipped |
| `newShowId()` / `newSlotId(showId)` | `String` | vendor | Random Firestore IDs |
| `createShow({show, slots = const []})` | `Future<void>` | vendor | Transaction. Rejects an existing ID (never overwrites). 0–5 slots, image required |
| `updateShow(show)` | `Future<void>` | vendor | Title, description, image, date. Keeps `createdAt`/`status`/`slotCount`. A date change moves all slots to the new day; refused if any seat is booked |
| `deleteShow(showId)` | `Future<ShowDeletionResult>` | vendor | `deleted` (no booked seats: show + slots removed) or `cancelled` (soft delete: show + slots → `cancelled`, bookings kept) |
| `addSlot({showId, slot})` | `Future<void>` | vendor | Transaction. Max 5 per show, ID must be new, `startAt` on show day, slot must start empty with 47 seats |
| `updateSlot({showId, slot})` | `Future<void>` | vendor | Writes only `label` and (if nothing booked) `startAt` |
| `deleteSlot({showId, slotId})` | `Future<void>` | vendor | Only when no seat is booked |
| `cancelSlot({showId, slotId})` | `Future<void>` | vendor | Status → `cancelled`, keeps seats & bookings |

Errors: business-rule violations throw `ShowServiceException(code, message)` with `code` from `ShowServiceError` (`notFound`, `alreadyExists`, `invalidData`, `showNotActive`, `slotLimitReached`, `slotOutsideShowDate`, `slotHasBookings`, `slotCancelled`, `imageRequired`, `imageTooLarge`, `documentTooLarge`, `tooManyWrites`). `message` is user-readable. Firestore errors (`FirebaseException`) are passed through.

The vendor side never reads the `bookings` collection; deletion decisions use `bookedSeats` / `totalBooked` on the slot documents.

### 5.1b BookingService

Location: `stadium_shared/lib/services/booking_service.dart`

| Method | Return type | Notes |
|---|---|---|
| `newBookingId()` | `String` | Generate once per Confirm press |
| `bookSeats({showId, slotId, userId, seats, bookingId})` | `Future<BookingModel>` | One `runTransaction`: reads booking/show/slot, checks seats, creates the booking and updates the slot together |
| `watchSlot(showId, slotId)` | `Stream<SlotModel>` | Live seats for `SeatGrid`. Missing slot → `BookingException(slotNotFound)` error |

Errors (nothing is written in any of them):

- `SeatsTakenException(takenSeats)` — a requested seat is already booked (e.g. lost a concurrent race).
- `BookingException(code, message)` — `invalidSeats`, `notSignedIn`, `showNotActive`, `slotNotFound`, `slotCancelled`, `slotFull`, `bookingIdConflict`.

There is no `watchBookings` for the vendor.

### 5.1c SeatGrid

Location: `stadium_shared/lib/widgets/seat_grid.dart` (owner: Member 4; basic version added with booking)

`SeatGrid({required bookedSeats, selectedSeats, onSeatTap, readOnly = false, enabled = true})` — 47 seats, white = available, grey = booked, green = selected. Booked seats and `readOnly` grids ignore taps. Never reads Firestore. `SeatLegend` shows the colour key.

### 5.1d BookingScreen (customer app)

`BookingScreen({required showId, required slotId, showTitle, slotLabel})` in `customer_app/lib/booking/booking_screen.dart`. Member 3 opens it from Show Details after the customer picks a slot. Uses the signed-in Firebase user.

### 5.2 AuthService



Location: `customer_app/lib/services/auth_service.dart`



Currently implemented:



| Method / Property | Return type | Purpose |

|---|---|---|

| `register()` | `Future<UserCredential>` | Register a customer and create their Firestore profile |

| `signIn()` | `Future<UserCredential>` | Sign in using email and password |

| `signOut()` | `Future<void>` | Sign out |

| `currentUser` | `User?` | Current Firebase user |

| `authStateChanges` | `Stream<User?>` | Listen to authentication changes |



The currently implemented method and property names above are the shared authentication API names. Any additional methods or properties must be coordinated with the team before implementation.



---



## 6. Team Responsibilities



| Member | Responsibility |

|---|---|

| Member 1 | Firebase foundation, Firestore schema, shared models and services, Customer authentication, security rules, and final integration |

| Member 2 | Vendor app: show and slot CRUD (add/edit/delete), images (Gallery/Camera → Base64), ShowService CRUD/search, shows/slots security rules |

| Member 3 | Customer show browsing, search, show details, and vendor notification integration |

| Member 4 | SeatGrid widget and vendor booked-seat display |

| Member 5 | BookingService, booking transactions, and real-time slot updates |



Members should use the shared contracts and coordinate any proposed changes before modifying shared interfaces.



---



## 7. Security and Integration Rules

1\. Firebase Admin SDK credentials must never be included in Flutter applications or committed to Git.

2\. Customers may read active shows and the slots of active shows.

3\. Customers may access only their own user profile.

4\. **Vendor writes on `shows` and `slots` are allowed without Authentication** (project decision: no vendor login). The rules validate field names, types, limits (47 seats, max 5 slots via `slotCount`, slot inside the show day, image ≤ 700 KB, immutable `createdAt`, no vendor changes to booking fields, no deletion of a slot with booked seats).

5\. **Known risk:** Security Rules cannot know a request comes from the Vendor app. Anyone with the project configuration could write *well-formed* show/slot data. This is a documented trade-off for the course project, not a production design; the README must not describe it as secure.

6\. The vendor has no read access to `bookings`.

7\. Bookings: a signed-in customer can create a booking only together with the matching slot update in one transaction. Rules check each side against the other (`getAfter`): the booking's seats must be free before and exactly added to the slot after; the slot update must point (`lastBookingId`) to a new booking of the same user. Customers cannot remove seats, reduce `totalBooked`, or change `label`/`startAt`/`totalSeats`. Bookings cannot be updated or deleted.

8\. Rules must be tested on the Firestore Emulator (port 8085) and must not be deployed to production before Member 1 and the project owner approve.

---



## 8. Integration Guidelines



- Do not rename `customer_app`, `vendor_app`, or `stadium_shared`.

- Do not change shared model field names without informing the other members.

- Do not change collection or subcollection names without team agreement.

- Use Firestore `Timestamp` for stored date/time fields.

- Keep seat numbers within the range 1–47.

- Keep `bookedSeats` and `totalBooked` consistent.

- Coordinate changes to shared APIs before merging.

- Run relevant tests and Flutter analysis after shared-code changes.



---



## 9. Pending Decisions



The following items require coordination before final integration:





- ~~Confirm the final booking document fields with Member 5.~~ Done (section 4.4).

- Confirm the notification recipient and trusted delivery mechanism.

- ~~Confirm the trusted backend approach for Vendor show management.~~ Decided: vendor writes without Auth, shape-validated by rules (see section 7).

- ~~Confirm image storage implementation without enabling paid Firebase services without approval.~~ Decided: compressed Base64 in `imageBase64`, max 700 KB, no Storage.

- Confirm required Firestore indexes against the actual application queries.



---



**Document status:** Initial technical contract based on the currently inspected project files. Pending team review and integration approval.
