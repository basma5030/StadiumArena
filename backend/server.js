const http = require("node:http");
const { initializeApp, cert } = require("firebase-admin/app");
const { getFirestore, Timestamp } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");

const PORT = Number(process.env.PORT || 8080);
const POLL_INTERVAL_MS = Math.max(10000, Number(process.env.POLL_INTERVAL_MS || 30000));
const VENDOR_TOPIC = process.env.VENDOR_FCM_TOPIC || "vendor_all_devices";
const SEATS_PER_SLOT = 47;
const LOCK_TTL_MS = 2 * 60 * 1000;

function serviceAccountFromEnvironment() {
  const raw = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
  if (!raw) throw new Error("Set FIREBASE_SERVICE_ACCOUNT_JSON as a private host secret.");
  const credentials = JSON.parse(raw);
  for (const key of ["project_id", "client_email", "private_key"]) {
    if (!credentials[key]) throw new Error("Service account JSON is missing " + key + ".");
  }
  return credentials;
}

// Firebase Admin exchanges the service-account assertion for OAuth 2.0
// access tokens and refreshes them. Private keys never enter either Flutter app.
const app = initializeApp({ credential: cert(serviceAccountFromEnvironment()) });
const db = getFirestore(app);
const messaging = getMessaging(app);

let polling = false;
let shuttingDown = false;

function safeId(value) {
  return String(value).replaceAll("/", "_").slice(0, 1400);
}

function bookedSeats(booking) {
  if (Number.isInteger(booking.seatCount) && booking.seatCount > 0) {
    return booking.seatCount;
  }
  return Array.isArray(booking.seats) ? booking.seats.length : 0;
}

async function claimNotification(eventRef) {
  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(eventRef);
    if (snapshot.exists && snapshot.get("status") === "sent") return false;

    const lockedAt = snapshot.exists ? snapshot.get("lockedAt") : null;
    const lockIsActive = lockedAt &&
      typeof lockedAt.toMillis === "function" &&
      Date.now() - lockedAt.toMillis() < LOCK_TTL_MS;
    if (snapshot.exists && snapshot.get("status") === "processing" && lockIsActive) {
      return false;
    }

    transaction.set(eventRef, {
      status: "processing",
      lockedAt: Timestamp.now(),
      updatedAt: Timestamp.now(),
    }, { merge: true });
    return true;
  });
}

async function buildVendorPayload(bookingId, booking) {
  const showRef = db.collection("shows").doc(String(booking.showId));
  const [showSnapshot, slotSnapshot, slotsSnapshot, bookingsSnapshot] = await Promise.all([
    showRef.get(),
    showRef.collection("slots").doc(String(booking.slotId)).get(),
    showRef.collection("slots").get(),
    db.collection("bookings").where("showId", "==", booking.showId).get(),
  ]);

  const showTitle = showSnapshot.exists ? showSnapshot.get("title") || "A show" : "A show";
  const slotLabel = slotSnapshot.exists
    ? slotSnapshot.get("label") || String(booking.slotId)
    : String(booking.slotId);
  const totalBooked = bookingsSnapshot.docs.reduce((sum, document) => {
    const data = document.data();
    return sum + (data.status === "confirmed" ? bookedSeats(data) : 0);
  }, 0);
  const totalSeats = slotsSnapshot.size * SEATS_PER_SLOT;
  const newSeats = bookedSeats(booking);
  const body = showTitle + " · " + slotLabel + ": " + newSeats +
    " new seat" + (newSeats === 1 ? "" : "s") +
    " booked. Total booked: " + totalBooked + "/" + totalSeats + ".";

  return {
    topic: VENDOR_TOPIC,
    data: {
      type: "booking_created",
      route: "vendor_booking",
      notificationId: safeId("booking_" + bookingId),
      bookingId: String(bookingId),
      showId: String(booking.showId),
      showTitle: String(showTitle),
      slotId: String(booking.slotId),
      slotLabel: String(slotLabel),
      seats: JSON.stringify(Array.isArray(booking.seats) ? booking.seats : []),
      title: "New seat booking",
      body,
    },
    android: { priority: "high" },
    apns: {
      headers: { "apns-priority": "10" },
      payload: {
        aps: {
          alert: { title: "New seat booking", body },
          sound: "default",
        },
      },
    },
  };
}

async function deliverBooking(document) {
  const booking = document.data();
  if (booking.status !== "confirmed" || !booking.showId || !booking.slotId) return;

  const eventRef = db.collection("vendorNotificationEvents")
    .doc(safeId("booking_" + document.id));
  if (!await claimNotification(eventRef)) return;

  try {
    const payload = await buildVendorPayload(document.id, booking);
    await messaging.send(payload);
    await eventRef.set({
      status: "sent",
      sentAt: Timestamp.now(),
      lockedAt: null,
      lastError: null,
    }, { merge: true });
  } catch (error) {
    await eventRef.set({
      status: "pending",
      lockedAt: null,
      lastError: String(error && error.message ? error.message : error).slice(0, 500),
      updatedAt: Timestamp.now(),
    }, { merge: true });
    console.error("Vendor FCM delivery failed for booking " + document.id, error);
  }
}

async function pollBookings() {
  if (polling || shuttingDown) return;
  polling = true;
  try {
    // This query uses the existing status field only. It deliberately avoids
    // assuming a createdAt field name/format and catches up after host sleep.
    const snapshot = await db.collection("bookings")
      .where("status", "==", "confirmed")
      .get();
    for (const document of snapshot.docs) {
      if (shuttingDown) break;
      await deliverBooking(document);
    }
  } catch (error) {
    console.error("Booking poll failed", error);
  } finally {
    polling = false;
  }
}

const server = http.createServer((request, response) => {
  if (request.method === "GET" && (request.url === "/" || request.url === "/health")) {
    response.writeHead(200, { "content-type": "application/json" });
    response.end(JSON.stringify({
      status: "ok",
      service: "stadium-arena-notification-backend",
      pollIntervalMs: POLL_INTERVAL_MS,
    }));
    return;
  }
  response.writeHead(404, { "content-type": "application/json" });
  response.end(JSON.stringify({ error: "not_found" }));
});

server.listen(PORT, () => {
  console.log("Stadium Arena notification backend listening on " + PORT);
  void pollBookings();
  setInterval(() => void pollBookings(), POLL_INTERVAL_MS);
});

function shutdown() {
  shuttingDown = true;
  server.close(() => process.exit(0));
}
process.on("SIGTERM", shutdown);
process.on("SIGINT", shutdown);
