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

module.exports = {
  sendVendorPush,
  buildVendorBookingNotification,
};
