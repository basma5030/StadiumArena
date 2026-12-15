const { after, beforeEach, test } = require("node:test");
const assert = require("node:assert/strict");

process.env.FIRESTORE_EMULATOR_HOST ||= "127.0.0.1:8085";
process.env.GCLOUD_PROJECT = "demo-stadium-arena";
process.env.FCM_DRY_RUN = "true";
process.env.VENDOR_FCM_TOKEN = "trusted-vendor-device-token-for-emulator";

const { FieldValue } = require("firebase-admin/firestore");
const { db, pollBookings } = require("./server");

async function clearDatabase() {
  const collections = await db.listCollections();
  for (const collection of collections) {
    await db.recursiveDelete(collection);
  }
}

async function recordedMessages() {
  const snapshot = await db.collection("testFcmMessages").get();
  return snapshot.docs.map((document) => document.get("message"));
}

beforeEach(async () => clearDatabase());
after(async () => {
  await clearDatabase();
});

test("first poll ignores legacy bookings and later notifies each new booking once", async () => {
  await db.collection("shows").doc("show-1").set({ title: "Final Match" });
  await db.collection("shows").doc("show-1").collection("slots").doc("slot-1")
    .set({ label: "6 PM", totalSeats: 47 });
  await db.collection("shows").doc("show-1").collection("slots").doc("slot-2")
    .set({ label: "8 PM", totalSeats: 47 });

  // A booking in another slot must not inflate this session's total.
  await db.collection("bookings").doc("other-slot-booking").set({
    status: "confirmed", showId: "show-1", slotId: "slot-2",
    seats: [4, 5, 6, 7, 8], seatCount: 5, userId: "other-customer",
  });

  // Existing/legacy bookings must not cause a notification on worker startup.
  await db.collection("bookings").doc("legacy-booking").set({
    status: "confirmed", showId: "show-1", slotId: "slot-1",
    seats: [9], seatCount: 1, userId: "old-customer",
  });
  await pollBookings();
  assert.equal((await recordedMessages()).length, 0);

  // Simulate a booking created after the first-poll baseline.
  await new Promise((resolve) => setTimeout(resolve, 5));
  await db.collection("bookings").doc("booking-1").set({
    status: "confirmed",
    showId: "show-1",
    slotId: "slot-1",
    seats: [1, 2, 3],
    seatCount: 3,
    userId: "customer-1",
    createdAt: FieldValue.serverTimestamp(),
  });

  await pollBookings();
  await pollBookings();

  const messages = await recordedMessages();
  const vendorMessages = messages.filter((message) => message.token === process.env.VENDOR_FCM_TOKEN);
  assert.equal(vendorMessages.length, 1);
  assert.equal(vendorMessages[0].topic, undefined);
  assert.equal(vendorMessages[0].data.type, "booking_created");
  assert.match(vendorMessages[0].data.body, /3 new seats booked/);
  assert.match(vendorMessages[0].data.body, /4\/47/);
  assert.equal((await db.collection("vendorNotificationEvents").get()).size, 1);
});

test("confirmed booking with no seats does not notify the Vendor", async () => {
  await db.collection("shows").doc("show-empty-booking").set({ title: "Empty Match" });
  await db.collection("shows").doc("show-empty-booking").collection("slots").doc("slot-1").set({ label: "6 PM" });
  await db.collection("bookings").doc("booking-empty").set({
    status: "confirmed", showId: "show-empty-booking", slotId: "slot-1",
    seats: [], seatCount: 0, userId: "customer-empty",
  });
  await pollBookings();
  // The booking guard runs before notification claiming or FCM delivery.
  assert.equal(
    (await db.collection("vendorNotificationEvents").doc("booking_booking-empty").get()).exists,
    false,
  );
});
