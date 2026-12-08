const { initializeApp } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");
const {
  onDocumentCreated,
  onDocumentUpdated,
  onDocumentDeleted,
} = require("firebase-functions/v2/firestore");
const { setGlobalOptions } = require("firebase-functions/v2");
const logger = require("firebase-functions/logger");

initializeApp();
setGlobalOptions({ region: "europe-west1", maxInstances: 10 });

const db = getFirestore();
const messaging = getMessaging();

function safeId(value) {
  return String(value).replaceAll("/", "_").slice(0, 1400);
}
function asString(value) {
  return value == null ? "" : String(value);
}
function sameValue(left, right) {
  if (left?.toMillis && right?.toMillis) {
    return left.toMillis() === right.toMillis();
  }
  return left === right;
}

async function sendToTokens(tokenDocuments, notification, data, inboxRef) {
  const validDocs = tokenDocuments.filter((doc) => {
    const token = doc.get("token");
    return typeof token === "string" && token.length > 20;
  });

  await Promise.all(validDocs.map(async (deviceDoc) => {
    const deliveryRef = inboxRef.collection("_deliveries").doc(safeId(deviceDoc.id));
    const existingDelivery = await deliveryRef.get();
    if (existingDelivery.exists &&
        ["sent", "invalid"].includes(existingDelivery.get("status"))) {
      return;
    }

    const token = deviceDoc.get("token");
    try {
      await messaging.send({
        token,
        notification,
        data: Object.fromEntries(
          Object.entries(data).map(([key, value]) => [key, asString(value)]),
        ),
        android: {
          priority: "high",
          notification: {
            channelId: "stadium_alerts",
            sound: "default",
            clickAction: "FLUTTER_NOTIFICATION_CLICK",
          },
        },
        apns: {
          payload: { aps: { sound: "default" } },
        },
      });
      await deliveryRef.set({
        status: "sent",
        sentAt: FieldValue.serverTimestamp(),
      }, { merge: true });
    } catch (error) {
      if ([
        "messaging/registration-token-not-registered",
        "messaging/invalid-registration-token",
      ].includes(error.code)) {
        await Promise.all([
          deviceDoc.ref.delete(),
          deliveryRef.set({
            status: "invalid",
            updatedAt: FieldValue.serverTimestamp(),
          }, { merge: true }),
        ]);
        return;
      }
      logger.error("Push delivery failed for a customer device", {
        deviceId: deviceDoc.id,
        error,
      });
      throw error;
    }
  }));
}

async function notifyVendor({ notificationId, title, body, type, showId, slotId, bookingId, seats }) {
  const eventRef = db.collection("vendorNotificationEvents").doc(notificationId);
  const existingEvent = await eventRef.get();
  if (existingEvent.exists && existingEvent.get("sentAt")) return;

  if (!existingEvent.exists) {
    try {
      await eventRef.create({
        createdAt: FieldValue.serverTimestamp(),
        status: "pending",
      });
    } catch (error) {
      if (error.code !== 6 && error.code !== "already-exists") throw error;
    }
  }

  try {
    // Keep an unsent marker so a retried invocation can resume after a crash.
    // Data-only on Android lets the background handler persist the inbox item
    // and display a local notification on each installation.
    await messaging.send({
      topic: "vendor_all_devices",
      data: Object.fromEntries(
        Object.entries({
          type,
          route: "vendor_booking",
          notificationId,
          showId,
          slotId: slotId || "",
          bookingId: bookingId || "",
          seats: JSON.stringify(seats || []),
          title,
          body,
        }).map(([key, value]) => [key, asString(value)]),
      ),
      android: { priority: "high" },
      apns: {
        headers: { "apns-priority": "10" },
        payload: {
          aps: {
            "content-available": 1,
            alert: { title, body },
            sound: "default",
          },
        },
      },
    });
    await eventRef.set({
      status: "sent",
      sentAt: FieldValue.serverTimestamp(),
    }, { merge: true });
  } catch (error) {
    await eventRef.set({
      status: "pending",
      lastError: String(error?.message || error).slice(0, 500),
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
    throw error;
  }
}
async function notifyCustomersForShow({ eventId, title, body, type, showId, showTitle, slotId }) {
  let query = db.collection("bookings").where("showId", "==", showId);
  if (slotId) query = query.where("slotId", "==", slotId);
  const bookings = await query.get();
  const userIds = [...new Set(bookings.docs
    .filter((doc) => doc.get("status") === "confirmed")
    .map((doc) => doc.get("userId"))
    .filter((uid) => typeof uid === "string" && uid.length > 0))];

  const notificationId = safeId(eventId);
  await Promise.all(userIds.map(async (uid) => {
    const userRef = db.collection("users").doc(uid);
    const inboxRef = userRef.collection("notifications").doc(notificationId);
    const existingNotification = await inboxRef.get();

    if (existingNotification.exists && existingNotification.get("pushSentAt")) {
      return;
    }

    if (!existingNotification.exists) {
      try {
        await inboxRef.create({
          title, body, type, showId, showTitle, slotId: slotId || "",
          route: type === "show_deleted" || type === "show_cancelled"
            ? "notification_details" : "show_details",
          createdAt: FieldValue.serverTimestamp(), isRead: false,
          deliveryStatus: "pending",
        });
      } catch (error) {
        if (error.code !== 6 && error.code !== "already-exists") throw error;
      }
    }

    // Do not delete the inbox item on send failure. The retry can resume from
    // this pending record instead of losing the customer's notification.
    const devices = await userRef.collection("devices").get();
    await sendToTokens(devices.docs, { title, body }, {
      type,
      route: type === "show_deleted" || type === "show_cancelled"
        ? "notification_details" : "show_details",
      notificationId, showId, slotId: slotId || "", title, body, showTitle,
    }, inboxRef);
    await inboxRef.set({
      deliveryStatus: "sent",
      pushSentAt: FieldValue.serverTimestamp(),
    }, { merge: true });
  }));
}

exports.onBookingCreated = onDocumentCreated({ document: "bookings/{bookingId}", retry: true }, async (event) => {
  const booking = event.data?.data();
  if (!booking || booking.status !== "confirmed") return;
  const [showSnapshot, slotSnapshot] = await Promise.all([
    db.collection("shows").doc(booking.showId).get(),
    db.collection("shows").doc(booking.showId)
      .collection("slots").doc(booking.slotId).get(),
  ]);
  const showTitle = showSnapshot.exists ? showSnapshot.get("title") : "A show";
  const slotLabel = slotSnapshot.exists ? slotSnapshot.get("label") : booking.slotId;
  await notifyVendor({
    notificationId: safeId(`booking_${event.params.bookingId}`),
    title: "New seat booking",
    body: `${showTitle} · ${slotLabel}: seats ${(booking.seats || []).join(", ")} booked.`,
    type: "booking_created", showId: booking.showId, slotId: booking.slotId,
    bookingId: event.params.bookingId, seats: booking.seats || [],
  });
});

exports.onShowUpdated = onDocumentUpdated({ document: "shows/{showId}", retry: true }, async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!before || !after) return;
  const fields = ["title", "description", "showDate", "imageBase64", "status"];
  if (!fields.some((field) => !sameValue(before[field], after[field]))) return;

  const cancelled = after.status === "cancelled" && before.status !== "cancelled";
  const showTitle = after.title || before.title || "A show";
  await notifyCustomersForShow({
    eventId: `show_${event.id}`,
    title: cancelled ? "Show cancelled" : "Show updated",
    body: cancelled
      ? `${showTitle} has been cancelled by the vendor.`
      : `${showTitle} has new details. Open the app to review the changes.`,
    type: cancelled ? "show_cancelled" : "show_updated",
    showId: event.params.showId, showTitle,
  });
});

exports.onShowDeleted = onDocumentDeleted({ document: "shows/{showId}", retry: true }, async (event) => {
  const before = event.data?.data();
  if (!before) return;
  const showTitle = before.title || "A show";
  await notifyCustomersForShow({
    eventId: `show_deleted_${event.id}`,
    title: "Show deleted",
    body: `${showTitle} has been removed by the vendor.`,
    type: "show_deleted", showId: event.params.showId, showTitle,
  });
});

exports.onSlotUpdated = onDocumentUpdated({ document: "shows/{showId}/slots/{slotId}", retry: true }, async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!before || !after) return;
  const fields = ["label", "startAt", "status"];
  if (!fields.some((field) => !sameValue(before[field], after[field]))) return;
  const cancelled = after.status === "cancelled" && before.status !== "cancelled";
  const show = await db.collection("shows").doc(event.params.showId).get();
  // A show-level cancellation already notifies every confirmed booking.
  // Suppress the slot-level events produced by the same cancellation batch.
  if (show.exists && show.get("status") === "cancelled") return;
  const showTitle = show.exists ? show.get("title") : "A show";
  const slotLabel = after.label || before.label || event.params.slotId;
  await notifyCustomersForShow({
    eventId: `slot_${event.id}`,
    title: cancelled ? "Time slot cancelled" : "Time slot updated",
    body: cancelled
      ? `${showTitle} · ${slotLabel} has been cancelled.`
      : `${showTitle} · ${slotLabel} has changed. Open the app for details.`,
    type: cancelled ? "show_cancelled" : "show_updated",
    showId: event.params.showId, showTitle, slotId: event.params.slotId,
  });
});
