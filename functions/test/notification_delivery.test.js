const test = require("node:test");
const assert = require("node:assert/strict");
const {
  sendCustomerPushToDevices,
  sendVendorPush,
  buildCustomerRegistrationNotification,
  buildVendorBookingNotification,
  shouldSuppressSlotNotification,
} = require("../notification_delivery");

const FieldValue = { serverTimestamp: () => "SERVER_TIMESTAMP" };
const logger = { error: () => {} };

function createDeliveryStore() {
  const records = new Map();
  return {
    records,
    inboxRef: {
      collection: () => ({
        doc: (id) => ({
          get: async () => {
            const value = records.get(id);
            return {
              exists: value !== undefined,
              get: (key) => value?.[key],
            };
          },
          set: async (value) => {
            records.set(id, { ...records.get(id), ...value });
          },
        }),
      }),
    },
  };
}

function device(id, token) {
  return {
    id,
    get: (key) => key === "token" ? token : undefined,
    ref: { delete: async () => { device.deleted = true; } },
  };
}

function createEventRef() {
  let record;
  return {
    get: async () => ({
      exists: record !== undefined,
      get: (key) => record?.[key],
    }),
    create: async (value) => {
      if (record !== undefined) {
        const error = new Error("Already exists");
        error.code = 6;
        throw error;
      }
      record = { ...value };
    },
    set: async (value) => {
      record = { ...record, ...value };
    },
    read: () => record,
  };
}

test("Vendor notification remains pending after failure and succeeds on retry", async () => {
  const eventRef = createEventRef();
  let attempts = 0;
  const messaging = {
    send: async () => {
      attempts++;
      if (attempts === 1) throw new Error("temporary FCM outage");
    },
  };
  const payload = { topic: "vendor_all_devices", data: { type: "booking_created" } };

  await assert.rejects(
    sendVendorPush({ eventRef, payload, messaging, FieldValue }),
    /temporary FCM outage/,
  );
  assert.equal(eventRef.read().status, "pending");
  assert.equal(eventRef.read().sentAt, undefined);

  await sendVendorPush({ eventRef, payload, messaging, FieldValue });
  assert.equal(attempts, 2);
  assert.equal(eventRef.read().status, "sent");
  assert.ok(eventRef.read().sentAt);
});

test("Vendor notification skips a retry after sent marker exists", async () => {
  const eventRef = createEventRef();
  let sends = 0;
  const messaging = { send: async () => { sends++; } };
  const payload = { topic: "vendor_all_devices", data: {} };

  await sendVendorPush({ eventRef, payload, messaging, FieldValue });
  await sendVendorPush({ eventRef, payload, messaging, FieldValue });
  assert.equal(sends, 1);
});

test("Customer retry skips successful device and retries only failed device", async () => {
  const store = createDeliveryStore();
  const first = device("device-one", "a".repeat(30));
  const second = device("device-two", "b".repeat(30));
  const calls = new Map();
  let failSecond = true;
  const messaging = {
    send: async ({ token }) => {
      calls.set(token, (calls.get(token) || 0) + 1);
      if (token === second.get("token") && failSecond) {
        throw new Error("temporary device failure");
      }
    },
  };
  const args = {
    tokenDocuments: [first, second],
    notification: { title: "Update", body: "Show updated" },
    data: { showId: "show-1" },
    inboxRef: store.inboxRef,
    messaging,
    FieldValue,
    logger,
  };

  await assert.rejects(sendCustomerPushToDevices(args), /temporary device failure/);
  assert.equal(store.records.get("device-one").status, "sent");
  assert.equal(store.records.has("device-two"), false);

  failSecond = false;
  await sendCustomerPushToDevices(args);
  assert.equal(calls.get(first.get("token")), 1);
  assert.equal(calls.get(second.get("token")), 2);
  assert.equal(store.records.get("device-two").status, "sent");
});

test("Customer invalid token is removed and marked invalid", async () => {
  const store = createDeliveryStore();
  const invalidDevice = device("invalid-device", "c".repeat(30));
  let deleted = false;
  invalidDevice.ref.delete = async () => { deleted = true; };
  const messaging = {
    send: async () => {
      const error = new Error("Unregistered");
      error.code = "messaging/registration-token-not-registered";
      throw error;
    },
  };

  await sendCustomerPushToDevices({
    tokenDocuments: [invalidDevice],
    notification: {},
    data: {},
    inboxRef: store.inboxRef,
    messaging,
    FieldValue,
    logger,
  });

  assert.equal(deleted, true);
  assert.equal(store.records.get("invalid-device").status, "invalid");
});

test("Customer with no registered devices is not reported as push-delivered", async () => {
  const store = createDeliveryStore();
  let sends = 0;
  const result = await sendCustomerPushToDevices({
    tokenDocuments: [],
    notification: { title: "Update", body: "Show updated" },
    data: { showId: "show-1" },
    inboxRef: store.inboxRef,
    messaging: { send: async () => { sends++; } },
    FieldValue,
    logger,
  });

  assert.deepEqual(result, {
    attemptedCount: 0,
    sentCount: 0,
    invalidCount: 0,
  });
  assert.equal(sends, 0);
});

test("Slot cancellation notification is suppressed when show is cancelled", () => {
  assert.equal(
    shouldSuppressSlotNotification({
      exists: true,
      get: (key) => key === "status" ? "cancelled" : undefined,
    }),
    true,
  );
  assert.equal(
    shouldSuppressSlotNotification({
      exists: true,
      get: () => "active",
    }),
    false,
  );
  assert.equal(shouldSuppressSlotNotification({ exists: false }), false);
});


test("Customer registration creates a stable, privacy-preserving Vendor notification", () => {
  const first = buildCustomerRegistrationNotification("customer-123");
  const retry = buildCustomerRegistrationNotification("customer-123");

  assert.deepEqual(first, retry);
  assert.equal(first.notificationId, "customer_registered_customer-123");
  assert.equal(first.type, "customer_registered");
  assert.equal(first.title, "New customer registered");
  assert.equal(first.body, "A new customer has created a Stadium Arena account.");
  assert.equal("email" in first, false);
});


test("Vendor booking notification reports the session total booked seats", () => {
  const notification = buildVendorBookingNotification({
    showTitle: "Final Match",
    slotLabel: "2:00 PM",
    seats: [4, 5],
    totalBooked: 12,
    totalSeats: 47,
  });

  assert.deepEqual(notification, {
    title: "New seat booking",
    body: "Final Match · 2:00 PM: 2 new seats booked. Total booked: 12/47.",
  });
});

test("Vendor booking notification handles a single added seat", () => {
  const notification = buildVendorBookingNotification({
    showTitle: "Final Match",
    slotLabel: "10:00 AM",
    seats: [9],
    totalBooked: 1,
  });

  assert.equal(notification.body,
    "Final Match · 10:00 AM: 1 new seat booked. Total booked: 1/47.");
});
