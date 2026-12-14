const http = require("node:http");
const crypto = require("node:crypto");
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
let scanRunning = false;
let scanRequested = false;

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


function stableHash(value) {
  return crypto.createHash("sha256").update(JSON.stringify(value)).digest("hex").slice(0, 32);
}

async function notifyConfirmedCustomers({ eventId, showId, slotId = "", showTitle, title, body, type }) {
  // Query only by showId to avoid requiring a composite Firestore index.
  // Booking status and slot filtering are applied to the returned documents.
  const bookings = await db.collection("bookings")
    .where("showId", "==", showId)
    .get();
  const userIds = [...new Set(bookings.docs
    .filter((document) => document.get("status") === "confirmed")
    .filter((document) => !slotId || document.get("slotId") === slotId)
    .map((document) => document.get("userId"))
    .filter((uid) => typeof uid === "string" && uid.length > 0))];

  await Promise.all(userIds.map(async (uid) => {
    const userRef = db.collection("users").doc(uid);
    const inboxRef = userRef.collection("notifications").doc(eventId);
    const inboxSnapshot = await inboxRef.get();
    if (!inboxSnapshot.exists) {
      await inboxRef.create({
        title, body, type, showId, showTitle, slotId,
        route: type === "show_deleted" || type === "show_cancelled"
          ? "notification_details" : "show_details",
        createdAt: Timestamp.now(), isRead: false, deliveryStatus: "pending",
      });
    }

    const devices = await userRef.collection("devices").get();
    let sentCount = 0;
    for (const device of devices.docs) {
      const token = device.get("token");
      if (typeof token !== "string" || token.length < 20) continue;
      const deliveryRef = inboxRef.collection("_deliveries").doc(stableHash(device.id));
      const deliverySnapshot = await deliveryRef.get();
      if (deliverySnapshot.exists &&
          ["sent", "invalid"].includes(deliverySnapshot.get("status"))) continue;
      try {
        await messaging.send({
          token,
          notification: { title, body },
          data: {
            type, route: type === "show_deleted" || type === "show_cancelled"
              ? "notification_details" : "show_details",
            notificationId: eventId, showId, slotId, title, body, showTitle,
          },
          android: { priority: "high", notification: { channelId: "stadium_alerts", sound: "default" } },
          apns: { payload: { aps: { sound: "default" } } },
        });
        await deliveryRef.set({ status: "sent", sentAt: Timestamp.now() }, { merge: true });
        sentCount++;
      } catch (error) {
        if (["messaging/registration-token-not-registered", "messaging/invalid-registration-token"].includes(error.code)) {
          await Promise.all([
            device.ref.delete(),
            deliveryRef.set({ status: "invalid", updatedAt: Timestamp.now() }, { merge: true }),
          ]);
        } else {
          console.error("Customer notification delivery failed", { uid, deviceId: device.id, error });
          throw error;
        }
      }
    }
    await inboxRef.set({
      deliveryStatus: devices.empty ? "no_devices" : (sentCount > 0 ? "sent" : "pending"),
      ...(sentCount > 0 ? { pushSentAt: Timestamp.now() } : {}),
      updatedAt: Timestamp.now(),
    }, { merge: true });
  }));
}

async function processTrackedChange({ stateId, kind, currentValue, showId, slotId = "", showTitle, title, body, type }) {
  const stateRef = db.collection("backendNotificationState").doc(stateId);
  const nextHash = stableHash(currentValue);

  // Reserve a durable transition before sending. Retries reuse the same
  // pending event ID, while a later return to an earlier value gets a new ID.
  const pending = await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(stateRef);
    if (!snapshot.exists) {
      transaction.create(stateRef, {
        hash: nextHash,
        transitionSequence: 0,
        hashVersion: 3,
        pending: null,
        kind,
        showId,
        showTitle,
        initializedAt: Timestamp.now(),
      });
      return null;
    }

    const existingPending = snapshot.get("pending");
    if (existingPending && existingPending.eventId) return existingPending;

    // Re-baseline once because older hashes included image bytes.
    if (snapshot.get("hashVersion") !== 3) {
      transaction.set(stateRef, {
        hash: nextHash, hashVersion: 3, pending: null, kind, showId, showTitle,
        updatedAt: Timestamp.now(),
      }, { merge: true });
      return null;
    }

    if (snapshot.get("hash") === nextHash) {
      if (snapshot.get("kind") !== kind || snapshot.get("showId") !== showId ||
          snapshot.get("showTitle") !== showTitle) {
        transaction.set(stateRef, { kind, showId, showTitle }, { merge: true });
      }
      return null;
    }

    const sequence = Number(snapshot.get("transitionSequence") || 0) + 1;
    const eventId = safeId("change_" + stateId + "_" + sequence + "_" + nextHash);
    const reservation = {
      eventId, hash: nextHash, sequence, kind, showId, slotId,
      showTitle, title, body, type,
    };
    transaction.set(stateRef, { pending: reservation, kind, showId, showTitle }, { merge: true });
    return reservation;
  });

  if (!pending) return;

  const eventRef = db.collection("backendNotificationEvents").doc(pending.eventId);
  const claimed = await claimNotification(eventRef);
  if (!claimed) {
    const completedEvent = await eventRef.get();
    if (completedEvent.exists && completedEvent.get("status") === "sent") {
      await finalizeTrackedChange(stateRef, pending);
    } else {
      scheduleRetry("tracked-" + pending.eventId, () =>
        processTrackedChange({ stateId, kind, currentValue, showId, slotId, showTitle, title, body, type })
      );
    }
    return;
  }

  try {
    await notifyConfirmedCustomers({
      eventId: pending.eventId,
      showId: pending.showId,
      slotId: pending.slotId || "",
      showTitle: pending.showTitle,
      title: pending.title,
      body: pending.body,
      type: pending.type,
    });
    await eventRef.set({
      status: "sent", sentAt: Timestamp.now(), lockedAt: null, lastError: null,
    }, { merge: true });
    await finalizeTrackedChange(stateRef, pending);
  } catch (error) {
    await eventRef.set({
      status: "pending",
      lockedAt: null,
      lastError: String(error && error.message ? error.message : error).slice(0, 500),
      updatedAt: Timestamp.now(),
    }, { merge: true });
    throw error;
  }
}

async function finalizeTrackedChange(stateRef, pending) {
  await db.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(stateRef);
    if (!snapshot.exists) return;
    const currentPending = snapshot.get("pending");
    if (!currentPending || currentPending.eventId !== pending.eventId) return;
    transaction.set(stateRef, {
      hash: pending.hash,
      hashVersion: 3,
      transitionSequence: pending.sequence,
      pending: null,
      kind: pending.kind,
      showId: pending.showId,
      showTitle: pending.showTitle,
      updatedAt: Timestamp.now(),
    }, { merge: true });
  });
}

async function pollShowAndSlotChanges() {
  const shows = await db.collection("shows").get();
  const liveShowIds = new Set(shows.docs.map((document) => document.id));
  for (const showDoc of shows.docs) {
    const show = showDoc.data();
    const showId = showDoc.id;
    const showTitle = String(show.title || "A show");
    const showState = {
      title: show.title || "",
      description: show.description || "",
      showDate: show.showDate || null,
      status: show.status || "",
    };
    await processTrackedChange({
      stateId: "show_" + showId,
      kind: "show",
      currentValue: showState,
      showId,
      showTitle,
      title: showState.status === "cancelled" ? "Show cancelled" : "Show updated",
      body: showState.status === "cancelled"
        ? showTitle + " has been cancelled by the vendor."
        : showTitle + " has new details. Open the app to review the changes." +
          (typeof show.lastEditReason === "string" && show.lastEditReason.trim()
            ? " Reason: " + show.lastEditReason.trim()
            : ""),
      type: showState.status === "cancelled" ? "show_cancelled" : "show_updated",
    });

    const slots = await showDoc.ref.collection("slots").get();
    for (const slotDoc of slots.docs) {
      const slot = slotDoc.data();
      const slotId = slotDoc.id;
      const slotLabel = String(slot.label || slotId);
      const slotState = {
        label: slot.label || "",
        startAt: slot.startAt || null,
        status: slot.status === "cancelled" ? "cancelled" : "active",
      };
      if (show.status === "cancelled") continue;
      await processTrackedChange({
        stateId: "slot_" + showId + "_" + slotId,
        kind: "slot",
        currentValue: slotState,
        showId,
        slotId,
        showTitle,
        title: slotState.status === "cancelled" ? "Time slot cancelled" : "Time slot updated",
        body: slotState.status === "cancelled"
          ? showTitle + " · " + slotLabel + " has been cancelled."
          : showTitle + " · " + slotLabel + " has changed. Open the app for details.",
        type: slotState.status === "cancelled" ? "show_cancelled" : "show_updated",
      });
    }
  }

  // Hard-deleted shows disappear from /shows, so compare them with persisted
  // show-state records and notify confirmed customers exactly once.
  const trackedStates = await db.collection("backendNotificationState").get();
  for (const stateDoc of trackedStates.docs) {
    const state = stateDoc.data();
    const showId = state.showId || (stateDoc.id.startsWith("show_")
      ? stateDoc.id.slice("show_".length) : "");
    if (!showId || state.kind === "slot" || liveShowIds.has(showId) || state.deleted === true) continue;

    const eventId = safeId("show_deleted_" + showId);
    const eventRef = db.collection("backendNotificationEvents").doc(eventId);
    if (!await claimNotification(eventRef)) {
      const existing = await eventRef.get();
      if (existing.exists && existing.get("status") === "sent") {
        await stateDoc.ref.set({ deleted: true, deletedAt: Timestamp.now() }, { merge: true });
      } else {
        scheduleRetry("show-deleted-" + showId, pollShowAndSlotChanges);
      }
      continue;
    }
    try {
      await notifyConfirmedCustomers({
        eventId,
        showId,
        showTitle: state.showTitle || "A show",
        title: "Show deleted",
        body: (state.showTitle || "A show") + " has been removed by the vendor.",
        type: "show_deleted",
      });
      await eventRef.set({ status: "sent", sentAt: Timestamp.now(), lockedAt: null }, { merge: true });
      await stateDoc.ref.set({ deleted: true, deletedAt: Timestamp.now() }, { merge: true });
    } catch (error) {
      await eventRef.set({
        status: "pending",
        lockedAt: null,
        lastError: String(error && error.message ? error.message : error).slice(0, 500),
        updatedAt: Timestamp.now(),
      }, { merge: true });
      throw error;
    }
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
    if (!shuttingDown) await pollShowAndSlotChanges();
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
      listenerMode: "firestore-onSnapshot",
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

function requestShowScan() {
  scanRequested = true;
  if (scanRunning || shuttingDown) return;
  scanRunning = true;
  void (async () => {
    try {
      while (scanRequested && !shuttingDown) {
        scanRequested = false;
        await pollShowAndSlotChanges();
      }
    } catch (error) {
      console.error("Show/slot listener processing failed", error);
      scheduleRetry("show-slot-scan", pollShowAndSlotChanges);
    } finally {
      scanRunning = false;
      if (scanRequested && !shuttingDown) requestShowScan();
    }
  })();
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
  scanRequested = false;
}

async function startListeners() {
  if (shuttingDown) return;
  if (listenerUnsubscribers.size > 0) return;

  const baseline = await getVendorBookingBaseline();

  const showsUnsubscribe = db.collection("shows").onSnapshot(
    () => requestShowScan(),
    (error) => {
      console.error("Shows listener failed; Firestore will be reconnected", error);
      scheduleRetry("listeners-reconnect", async () => {
        stopListeners();
        await startListeners();
      });
    },
  );
  listenerUnsubscribers.set("shows", showsUnsubscribe);

  const slotsUnsubscribe = db.collectionGroup("slots").onSnapshot(
    () => requestShowScan(),
    (error) => {
      console.error("Slots listener failed; Firestore will be reconnected", error);
      scheduleRetry("listeners-reconnect", async () => {
        stopListeners();
        await startListeners();
      });
    },
  );
  listenerUnsubscribers.set("slots", slotsUnsubscribe);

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

  // Revisit durable pending state after a worker restart. The listeners' first
  // snapshots establish baselines for current shows/slots and replay bookings
  // created after the persisted booking cutoff.
  requestShowScan();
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
  db, pollBookings, pollShowAndSlotChanges, notifyConfirmedCustomers,
  start, startListeners, stopListeners, scheduleRetry,
};
