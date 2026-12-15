const test = require("node:test");
const assert = require("node:assert/strict");
const {
  sendVendorPush,
  buildVendorBookingNotification,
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

