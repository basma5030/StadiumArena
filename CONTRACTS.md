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

| `notifications` | Vendor booking notifications |

| `vendorDevices` | Vendor notification device records |



### Subcollections



- `shows/{showId}/slots/{slotId}`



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



- `confirmed`

- `cancelled`



### Notification Types



- `booking_created`

- `booking_cancelled`



## 4. Data Models



### 4.1 Show



Firestore path: `shows/{showId}`



| Field | Type | Requirement |

|---|---|---|

| `title` | String | Required |

| `description` | String | Required |

| `imageUrl` | String | Required |

| `showDate` | Timestamp | Required |

| `status` | String | Required |

| `createdAt` | Timestamp | Required for new shows |

| `titleLowercase` | String | Required for title search |

| `imageStoragePath` | String | Optional |



The `titleLowercase` value must equal the trimmed, lowercase show title.

`ShowModel` currently treats `createdAt` and `titleLowercase` as optional
when constructing or reading a model. However, new Firestore show documents
must include the fields required by the database schema and the actual queries.
`imageStoragePath` is optional.



The `createdAt` field is used to order shows by creation date.



Current shared model: `ShowModel`.



### 4.2 Slot



Firestore path: `shows/{showId}/slots/{slotId}`



| Field | Type | Requirement |

|---|---|---|

| `label` | String | Required |

| `startAt` | Timestamp | Required |

| `totalSeats` | Number | Required; must equal 47 |

| `bookedSeats` | Array of integers | Required |

| `totalBooked` | Number | Required |

| `status` | String | Required |



Rules:



- Seat numbers must be between 1 and 47.

- Duplicate seat numbers are not allowed.

- `totalBooked` must equal `bookedSeats.length`.

- A slot is `full` when all 47 seats are booked.

- Otherwise, a non-cancelled slot is `available`.

- A show can contain no more than five slots.



The parent `showId` is available from the Firestore document path; it is not currently stored as a SlotModel field.

`SlotModel.fromFirestore()` currently supplies defaults when some fields are
missing: `totalSeats` defaults to 47, `bookedSeats` to an empty list,
`totalBooked` to 0, and `status` to an empty string. These are model-reading
defaults only. They do not make missing or invalid stored values acceptable
under the database schema or security rules.



Current shared model: `SlotModel`.



### 4.3 User



Firestore path: `users/{uid}`



| Field | Type | Requirement |

|---|---|---|

| `uid` | String | Required |

| `name` | String | Required |

| `email` | String | Required |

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

| `userId` | String | Required |

| `showId` | String | Required |

| `slotId` | String | Required |

| `seats` | Array of integers | Required |

| `seatCount` | Number | Required |

| `status` | String | Required |



Rules:



- At least one seat must be booked.

- Seat numbers must be unique and between 1 and 47.

- `seatCount` must equal `seats.length`.

- Booking status must be `confirmed` or `cancelled`.



The final booking implementation and any additional fields must be coordinated with Member 5 before integration.



### 4.5 Notification



Firestore path: `notifications/{notificationId}`



Current validated fields:



| Field | Type | Requirement |

|---|---|---|

| `type` | String | Required |

| `title` | String | Required |

| `body` | String | Required |

| `showId` | String | Required |

| `slotId` | String | Required |

| `totalBooked` | Number | Required |

| `isRead` | Boolean | Required |



Allowed notification types: `booking_created`, `booking_cancelled`.



The notification recipient and trusted delivery mechanism must be finalized before implementation.



### 4.6 Vendor Device



Firestore path: `vendorDevices/{deviceId}`



Current validated fields:



| Field | Type | Requirement |

|---|---|---|

| `fcmToken` | String | Required |

| `platform` | String | Required |

| `enabled` | Boolean | Required |



Allowed platforms: `android`, `ios`.



Device registration and authorization are not enabled in the current security rules.



---



## 5. Shared Service APIs



### 5.1 ShowService



Location: `stadium_shared/lib/services/show_service.dart`



Currently implemented:



| Method | Return type | Purpose |

|---|---|---|

| `watchActiveShows()` | `Stream<List<ShowModel>>` | Listen to active shows ordered by creation date |

| `getShow(showId)` | `Future<ShowModel?>` | Retrieve one show |

| `watchSlots(showId)` | `Stream<List<SlotModel>>` | Listen to a show's slots ordered by start time |



The currently implemented method names above are the shared API names. Any additional methods must be coordinated with the team before implementation.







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

| Member 2 | Vendor show and slot management, including adding and deleting shows |

| Member 3 | Customer show browsing, search, show details, and vendor notification integration |

| Member 4 | SeatGrid widget and vendor booked-seat display |

| Member 5 | BookingService, booking transactions, and real-time slot updates |



Members should use the shared contracts and coordinate any proposed changes before modifying shared interfaces.



---



## 7. Security and Integration Rules



1\. Firebase Admin SDK credentials must never be included in Flutter applications or committed to Git.

2\. Customers may read active shows and their slots.

3\. Customers may access only their own user profile.

4\. Current Firestore rules block direct client writes to shows, slots, bookings, notifications, and vendor devices.

5\. Vendor show management and private notification delivery require a trusted backend.

6\. No public write permissions should be introduced to bypass authentication.

7\. No vendor login or device authorization mechanism is assumed by this contract.

8\. Firestore rules must not be deployed until the final booking and backend security design has been reviewed and tested.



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





- Confirm the final booking document fields with Member 5.

- Confirm the notification recipient and trusted delivery mechanism.

- Confirm the trusted backend approach for Vendor show management.

- Confirm image storage implementation without enabling paid Firebase services without approval.

- Confirm required Firestore indexes against the actual application queries.



---



**Document status:** Initial technical contract based on the currently inspected project files. Pending team review and integration approval.
