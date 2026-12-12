function asString(value) {
  return value == null ? "" : String(value);
}

function safeId(value) {
  return String(value).replaceAll("/", "_").slice(0, 1400);
}

async function sendCustomerPushToDevices({
  tokenDocuments,
  notification,
  data,
  inboxRef,
  messaging,
  FieldValue,
  logger,
}) {
  const validDocs = tokenDocuments.filter((doc) => {
    const token = doc.get("token");
    return typeof token === "string" && token.length > 20;
  });

  let sentCount = 0;
  let invalidCount = 0;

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
      sentCount++;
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
        invalidCount++;
        return;
      }
      logger.error("Push delivery failed for a customer device", {
        deviceId: deviceDoc.id,
        error,
      });
      throw error;
    }
  }));

  return {
    attemptedCount: validDocs.length,
    sentCount,
    invalidCount,
  };
}

async function sendVendorPush({ eventRef, payload, messaging, FieldValue }) {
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
    await messaging.send(payload);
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

function buildCustomerRegistrationNotification(uid) {
  return {
    notificationId: safeId(`customer_registered_${uid}`),
    title: "New customer registered",
    body: "A new customer has created a Stadium Arena account.",
    type: "customer_registered",
  };
}

function buildVendorBookingNotification({
  showTitle,
  slotLabel,
  seats,
  totalBooked,
  totalSeats = 47,
}) {
  const addedCount = Array.isArray(seats) ? seats.length : 0;
  const bookedCount = Number.isInteger(totalBooked) && totalBooked >= 0
    ? totalBooked
    : addedCount;
  const addedLabel = addedCount === 1 ? "seat" : "seats";

  return {
    title: "New seat booking",
    body: `${showTitle || "A show"} · ${slotLabel || "Session"}: ${addedCount} new ${addedLabel} booked. Total booked: ${bookedCount}/${totalSeats}.`,
  };
}

function shouldSuppressSlotNotification(showSnapshot) {
  return showSnapshot.exists && showSnapshot.get("status") === "cancelled";
}

module.exports = {
  sendCustomerPushToDevices,
  sendVendorPush,
  buildCustomerRegistrationNotification,
  buildVendorBookingNotification,
  shouldSuppressSlotNotification,
};
