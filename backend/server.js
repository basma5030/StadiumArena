const http = require("node:http");
const { initializeApp, cert } = require("firebase-admin/app");
const { getFirestore, Timestamp, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");

const PORT = Number(process.env.PORT || 8080);
const VENDOR_FCM_TOKEN_OVERRIDE = (process.env.VENDOR_FCM_TOKEN || "").trim();
let vendorFcmToken = VENDOR_FCM_TOKEN_OVERRIDE;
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

// Dry-run mode is deliberately restricted to the Firestore Emulator.
// It records outbound FCM payloads in the emulator instead of contacting FCM.
const FCM_DRY_RUN = process.env.FCM_DRY_RUN === "true";
if (FCM_DRY_RUN && !process.env.FIRESTORE_EMULATOR_HOST) {
  throw new Error("FCM_DRY_RUN=true requires FIRESTORE_EMULATOR_HOST; refusing real Firebase access.");
}
const app = FCM_DRY_RUN
  ? initializeApp({ projectId: process.env.GCLOUD_PROJECT || "demo-stadium-arena" }, "stadium-arena-backend-test")
  : initializeApp({ credential: cert(serviceAccountFromEnvironment()) });
const db = getFirestore(app);
const messaging = FCM_DRY_RUN
  ? {
      async send(message) {
        const ref = await db.collection("testFcmMessages").add({
          message,
          recordedAt: Timestamp.now(),
        });
        return "dry-run:" + ref.id;
      },
    }
  : getMessaging(app);

let polling = false;
let shuttingDown = false;
const listenerUnsubscribers = new Map();
const retryTimers = new Map();
const retryAttempts = new Map();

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
  const [showSnapshot, slotSnapshot, bookingsSnapshot] = await Promise.all([
    showRef.get(),
    showRef.collection("slots").doc(String(booking.slotId)).get(),
    db.collection("bookings")
      .where("showId", "==", booking.showId)
      .where("slotId", "==", booking.slotId)
      .get(),
  ]);

  const showTitle = showSnapshot.exists ? showSnapshot.get("title") || "A show" : "A show";
  const slotLabel = slotSnapshot.exists
    ? slotSnapshot.get("label") || String(booking.slotId)
    : String(booking.slotId);
  const totalBooked = bookingsSnapshot.docs.reduce((sum, document) => {
    const data = document.data();
    return sum + (data.status === "confirmed" ? bookedSeats(data) : 0);
  }, 0);
  const totalSeats = slotSnapshot.exists &&
    Number.isInteger(slotSnapshot.get("totalSeats")) &&
    slotSnapshot.get("totalSeats") > 0
    ? slotSnapshot.get("totalSeats")
    : SEATS_PER_SLOT;
  const newSeats = bookedSeats(booking);
  const body = showTitle + " · " + slotLabel + ": " + newSeats +
    " new seat" + (newSeats === 1 ? "" : "s") +
    " booked. Total booked: " + totalBooked + "/" + totalSeats + ".";

  return {
    token: vendorFcmToken,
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
  if (booking.status !== "confirmed" || !booking.showId || !booking.slotId || bookedSeats(booking) <= 0) return;
  if (!vendorFcmToken || vendorFcmToken.length < 20) {
    console.warn("Vendor FCM token is not registered yet; booking delivery will be retried.");
    scheduleRetry("booking-" + document.id, () => deliverBooking(document));
    return;
  }

  const eventRef = db.collection("vendorNotificationEvents")
    .doc(safeId("booking_" + document.id));
  if (!await claimNotification(eventRef)) {
    const existing = await eventRef.get();
    if (!existing.exists || existing.get("status") !== "sent") {
      scheduleRetry("booking-" + document.id, () => deliverBooking(document));
    }
    return;
  }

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
    scheduleRetry("booking-" + document.id, () => deliverBooking(document));
  }
}


async function getVendorBookingBaseline() {
  const baselineRef = db.collection("backendNotificationState")
    .doc("vendor_booking_poll_baseline");

  return db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(baselineRef);
    const existingBaseline = snapshot.exists ? snapshot.get("initializedAt") : null;
    if (existingBaseline && typeof existingBaseline.toMillis === "function") {
      return existingBaseline;
    }

    // The first successful poll establishes a cutoff. Existing bookings,
    // including legacy documents without createdAt, must never trigger a
    // Vendor push merely because this worker was started for the first time.
    transaction.set(baselineRef, {
      kind: "vendor_booking_poll_baseline",
      initializedAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
    return null;
  }).then(async (baseline) => {
    if (baseline) return baseline;
    // Read the resolved server timestamp after commit; never compare a
    // Firestore serverTimestamp booking against the worker host's local clock.
    const snapshot = await baselineRef.get();
    const initializedAt = snapshot.get("initializedAt");
    if (!initializedAt || typeof initializedAt.toMillis !== "function") {
      throw new Error("Could not establish the Vendor booking notification baseline.");
    }
    return initializedAt;
  });
}

async function pollBookings() {
  if (polling || shuttingDown) return;
  polling = true;
  try {
    // Establish the baseline before reading bookings. Only bookings committed
    // after this timestamp are eligible for Vendor notifications. The client
    // writes createdAt with FieldValue.serverTimestamp() in its booking
    // transaction; legacy/missing timestamps fail closed and are ignored.
    const baseline = await getVendorBookingBaseline();
    const snapshot = await db.collection("bookings")
      .where("status", "==", "confirmed")
      .get();
    for (const document of snapshot.docs) {
      if (shuttingDown) break;
      const createdAt = document.get("createdAt");
      if (!createdAt || typeof createdAt.toMillis !== "function" ||
          createdAt.toMillis() <= baseline.toMillis()) continue;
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
      listenerMode: "firestore-onSnapshot-vendor-bookings",
    }));
    return;
  }
  response.writeHead(404, { "content-type": "application/json" });
  response.end(JSON.stringify({ error: "not_found" }));
});

function scheduleRetry(key, work) {
  if (shuttingDown || retryTimers.has(key)) return;
  const attempt = (retryAttempts.get(key) || 0) + 1;
  retryAttempts.set(key, attempt);
  const delay = Math.min(60000, 1000 * (2 ** Math.min(attempt - 1, 6)));
  const timer = setTimeout(async () => {
    retryTimers.delete(key);
    if (shuttingDown) return;
    try {
      await work();
      retryAttempts.delete(key);
    } catch (error) {
      console.error("Notification retry failed: " + key, error);
      scheduleRetry(key, work);
    }
  }, delay);
  retryTimers.set(key, timer);
}

function stopListeners() {
  for (const unsubscribe of listenerUnsubscribers.values()) {
    try { unsubscribe(); } catch (error) {
      console.error("Could not stop Firestore listener", error);
    }
  }
  listenerUnsubscribers.clear();
  for (const timer of retryTimers.values()) clearTimeout(timer);
  retryTimers.clear();
  retryAttempts.clear();
}

async function startListeners() {
  if (shuttingDown) return;
  if (listenerUnsubscribers.size > 0) return;

  const baseline = await getVendorBookingBaseline();

  // The persisted startup cutoff excludes historical bookings. Querying only
  // createdAt avoids requiring a composite index; status is checked locally.
  const bookingsUnsubscribe = db.collection("bookings")
    .where("createdAt", ">", baseline)
    .onSnapshot((snapshot) => {
      for (const change of snapshot.docChanges()) {
        const document = change.doc;
        if (document.get("status") !== "confirmed") continue;
        if (change.type !== "added" && change.type !== "modified") continue;
        void deliverBooking(document).catch((error) => {
          console.error("Vendor booking notification failed", error);
          scheduleRetry("booking-" + document.id, () => deliverBooking(document));
        });
      }
    }, (error) => {
      console.error("Bookings listener failed; Firestore will be reconnected", error);
      scheduleRetry("listeners-reconnect", async () => {
        stopListeners();
        await startListeners();
      });
    });
  listenerUnsubscribers.set("bookings", bookingsUnsubscribe);

  const tokenUnsubscribe = db.collection("vendorPushRegistration").doc("primary")
    .onSnapshot((snapshot) => {
      const registeredToken = snapshot.exists ? String(snapshot.get("token") || "").trim() : "";
      vendorFcmToken = VENDOR_FCM_TOKEN_OVERRIDE || registeredToken;
    }, (error) => {
      console.error("Vendor token listener failed", error);
      scheduleRetry("listeners-reconnect", async () => {
        stopListeners();
        await startListeners();
      });
    });
  listenerUnsubscribers.set("vendor-token", tokenUnsubscribe);

}

function start() {
  server.listen(PORT, () => {
    console.log("Stadium Arena notification backend listening on " + PORT);
    void startListeners().catch((error) => {
      console.error("Could not start Firestore listeners", error);
      scheduleRetry("listener-startup", startListeners);
    });
  });
}

function shutdown() {
  shuttingDown = true;
  stopListeners();
  server.close(() => process.exit(0));
}

if (require.main === module) {
  start();
  process.on("SIGTERM", shutdown);
  process.on("SIGINT", shutdown);
}

module.exports = {
  db, pollBookings, start, startListeners, stopListeners, scheduleRetry,
};
