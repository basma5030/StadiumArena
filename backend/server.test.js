const { after, beforeEach, test } = require("node:test");
const assert = require("node:assert/strict");

process.env.FIRESTORE_EMULATOR_HOST ||= "127.0.0.1:8085";
process.env.GCLOUD_PROJECT = "demo-stadium-arena";
process.env.FCM_DRY_RUN = "true";
process.env.VENDOR_FCM_TOKEN = "trusted-vendor-device-token-for-emulator";

const { FieldValue } = require("firebase-admin/firestore");
const { db, pollBookings, pollShowAndSlotChanges } = require("./server");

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

test("show update creates customer inbox entry and sends a device push", async () => {
  await db.collection("shows").doc("show-2").set({ title: "Opening Match", description: "Original" });
  await db.collection("bookings").doc("booking-2").set({
    status: "confirmed",
    showId: "show-2",
    slotId: "slot-2",
    seats: [7],
    userId: "customer-2",
  });
  await db.collection("users").doc("customer-2").collection("devices").doc("device-1")
    .set({ token: "test-device-token-that-is-long-enough" });

  await pollShowAndSlotChanges();
  await db.collection("shows").doc("show-2").update({ description: "Updated details", lastEditReason: "Venue access changed" });
  await pollShowAndSlotChanges();

  const inbox = await db.collection("users").doc("customer-2")
    .collection("notifications").get();
  assert.equal(inbox.size, 1);
  assert.equal(inbox.docs[0].get("type"), "show_updated");

  const messages = await recordedMessages();
  const customerMessages = messages.filter((message) => message.token === "test-device-token-that-is-long-enough");
  assert.equal(customerMessages.length, 1);
  assert.equal(customerMessages[0].data.type, "show_updated");
  assert.equal(customerMessages[0].notification.title, "Show updated");
  assert.match(customerMessages[0].notification.body, /Reason: Venue access changed/);
});

test("changing only a show's image does not notify customers", async () => {
  const showRef = db.collection("shows").doc("show-image-only");
  await showRef.set({ title: "Image Match", description: "Same details", imageBase64: "original-image" });
  await db.collection("bookings").doc("booking-image-only").set({
    status: "confirmed", showId: "show-image-only", slotId: "slot-1",
    seats: [1], userId: "customer-image-only",
  });
  await db.collection("users").doc("customer-image-only").collection("devices").doc("device")
    .set({ token: "image-only-test-device-token-long-enough" });
  await pollShowAndSlotChanges();
  await showRef.update({ imageBase64: "replacement-image" });
  await pollShowAndSlotChanges();
  const inbox = await db.collection("users").doc("customer-image-only").collection("notifications").get();
  const pushes = (await recordedMessages()).filter(m => m.token === "image-only-test-device-token-long-enough");
  assert.equal(inbox.size, 0);
  assert.equal(pushes.length, 0);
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

test("cancelled slot notifies only customers with a confirmed booking in that slot", async () => {
  await db.collection("shows").doc("show-3").set({ title: "Semi Final" });
  await db.collection("shows").doc("show-3").collection("slots").doc("slot-a")
    .set({ label: "Morning", status: "active" });
  await db.collection("shows").doc("show-3").collection("slots").doc("slot-b")
    .set({ label: "Evening", status: "active" });
  for (const [id, slotId] of [["booking-a", "slot-a"], ["booking-b", "slot-b"]]) {
    await db.collection("bookings").doc(id).set({
      status: "confirmed", showId: "show-3", slotId, userId: id,
    });
    await db.collection("users").doc(id).collection("devices").doc("device")
      .set({ token: "test-token-for-" + id + "-long-enough" });
  }

  await pollShowAndSlotChanges();
  await db.collection("shows").doc("show-3").collection("slots").doc("slot-a")
    .update({ status: "cancelled" });
  await pollShowAndSlotChanges();

  const userAInbox = await db.collection("users").doc("booking-a").collection("notifications").get();
  const userBInbox = await db.collection("users").doc("booking-b").collection("notifications").get();
  assert.equal(userAInbox.size, 1);
  assert.equal(userBInbox.size, 0);
  assert.equal(userAInbox.docs[0].get("type"), "show_cancelled");
});

test("repeated show and slot transitions each create a fresh notification exactly once", async () => {
  await db.collection("shows").doc("show-cycle").set({ title: "Cycle Match", description: "A" });
  const slotRef = db.collection("shows").doc("show-cycle").collection("slots").doc("slot-cycle");
  await slotRef.set({ label: "Morning", status: "active" });
  await db.collection("bookings").doc("booking-cycle").set({
    status: "confirmed", showId: "show-cycle", slotId: "slot-cycle",
    seats: [12], userId: "customer-cycle",
  });
  await db.collection("users").doc("customer-cycle").collection("devices").doc("device-cycle")
    .set({ token: "cycle-test-device-token-long-enough" });

  await pollShowAndSlotChanges();

  // Show A -> B -> A -> B: all three real transitions must be delivered.
  await db.collection("shows").doc("show-cycle").update({ description: "B" });
  await pollShowAndSlotChanges();
  await db.collection("shows").doc("show-cycle").update({ description: "A" });
  await pollShowAndSlotChanges();
  await db.collection("shows").doc("show-cycle").update({ description: "B" });
  await pollShowAndSlotChanges();

  // Slot Morning -> Evening -> Morning -> Evening: same guarantee.
  await slotRef.update({ label: "Evening" });
  await pollShowAndSlotChanges();
  await slotRef.update({ label: "Morning" });
  await pollShowAndSlotChanges();
  await slotRef.update({ label: "Evening" });
  await pollShowAndSlotChanges();

  await pollShowAndSlotChanges();
  const inbox = await db.collection("users").doc("customer-cycle").collection("notifications").get();
  const pushes = (await recordedMessages()).filter(
    (message) => message.token === "cycle-test-device-token-long-enough",
  );
  const cycleEvents = (await db.collection("backendNotificationEvents").get()).docs.filter(
    (document) => document.id.startsWith("change_show_show-cycle_") ||
      document.id.startsWith("change_slot_show-cycle_slot-cycle_"),
  );
  assert.equal(inbox.size, 6);
  assert.equal(pushes.length, 6);
  assert.equal(cycleEvents.length, 6);
});
