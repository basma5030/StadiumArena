const { after, before, test } = require("node:test");
const assert = require("node:assert/strict");

process.env.FIRESTORE_EMULATOR_HOST ||= "127.0.0.1:8085";
process.env.GCLOUD_PROJECT = "demo-stadium-arena";
process.env.FCM_DRY_RUN = "true";

const { db, pollBookings, pollShowAndSlotChanges } = require("./server");

async function clearDatabase() {
  const collections = await db.listCollections();
  for (const collection of collections) {
    const documents = await collection.get();
    const batch = db.batch();
    documents.docs.forEach((document) => batch.delete(document.ref));
    if (!documents.empty) await batch.commit();
  }
}

async function recordedMessages() {
  const snapshot = await db.collection("testFcmMessages").get();
  return snapshot.docs.map((document) => document.get("message"));
}

before(async () => clearDatabase());
after(async () => {
  await clearDatabase();
});

test("confirmed booking sends one vendor topic notification with seat totals", async () => {
  await db.collection("shows").doc("show-1").set({ title: "Final Match" });
  await db.collection("shows").doc("show-1").collection("slots").doc("slot-1")
    .set({ label: "6 PM" });
  await db.collection("bookings").doc("booking-1").set({
    status: "confirmed",
    showId: "show-1",
    slotId: "slot-1",
    seats: [1, 2, 3],
    seatCount: 3,
    userId: "customer-1",
  });

  await pollBookings();
  await pollBookings();

  const messages = await recordedMessages();
  const vendorMessages = messages.filter((message) => message.topic === "vendor_all_devices");
  assert.equal(vendorMessages.length, 1);
  assert.equal(vendorMessages[0].data.type, "booking_created");
  assert.match(vendorMessages[0].data.body, /3 new seats booked/);
  assert.match(vendorMessages[0].data.body, /3\/47/);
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
  await db.collection("shows").doc("show-2").update({ description: "Updated details" });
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
