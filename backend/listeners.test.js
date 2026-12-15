const { after, beforeEach, test } = require("node:test");
const assert = require("node:assert/strict");

process.env.FIRESTORE_EMULATOR_HOST ||= "127.0.0.1:8085";
process.env.GCLOUD_PROJECT = "demo-stadium-arena";
process.env.FCM_DRY_RUN = "true";
delete process.env.VENDOR_FCM_TOKEN;

const { FieldValue } = require("firebase-admin/firestore");
const { db, startListeners, stopListeners } = require("./server");

async function clearDatabase() {
  const collections = await db.listCollections();
  for (const collection of collections) await db.recursiveDelete(collection);
}

async function waitFor(predicate, label, timeoutMs = 10000) {
  const started = Date.now();
  while (Date.now() - started < timeoutMs) {
    if (await predicate()) return;
    await new Promise((resolve) => setTimeout(resolve, 50));
  }
  throw new Error("Timed out waiting for " + label);
}

async function recordedMessages() {
  const snapshot = await db.collection("testFcmMessages").get();
  return snapshot.docs.map((document) => document.get("message"));
}

beforeEach(async () => {
  stopListeners();
  await clearDatabase();
});
after(async () => {
  stopListeners();
  await clearDatabase();
});

test("Firestore listeners ignore legacy bookings and deliver new bookings to the registered Vendor", async () => {
  await db.collection("shows").doc("listener-show").set({ title: "Listener Final" });
  await db.collection("shows").doc("listener-show").collection("slots").doc("slot-1")
    .set({ label: "6 PM", totalSeats: 47 });
  await db.collection("vendorPushRegistration").doc("primary").set({
    token: "registered-vendor-device-token-long-enough",
    platform: "android",
    updatedAt: FieldValue.serverTimestamp(),
  });
  await db.collection("bookings").doc("legacy-listener-booking").set({
    status: "confirmed", showId: "listener-show", slotId: "slot-1",
    seats: [2], seatCount: 1, userId: "legacy-user",
  });

  await startListeners();
  await new Promise((resolve) => setTimeout(resolve, 250));
  assert.equal((await recordedMessages()).length, 0);

  await db.collection("bookings").doc("new-listener-booking").set({
    status: "confirmed", showId: "listener-show", slotId: "slot-1",
    seats: [3, 4], seatCount: 2, userId: "new-user",
    createdAt: FieldValue.serverTimestamp(),
  });

  await waitFor(async () => {
    const messages = await recordedMessages();
    return messages.some((message) =>
      message.token === "registered-vendor-device-token-long-enough" &&
      message.data?.bookingId === "new-listener-booking"
    );
  }, "Vendor booking push");

  const messages = await recordedMessages();
  assert.equal(messages.filter((message) =>
    message.data?.bookingId === "new-listener-booking"
  ).length, 1);
  assert.equal(messages.some((message) =>
    message.data?.bookingId === "legacy-listener-booking"
  ), false);
});

