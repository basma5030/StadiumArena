import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";
import { before, after, test } from "node:test";
import assert from "node:assert/strict";

import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from "@firebase/rules-unit-testing";

import {
  doc,
  deleteDoc,
  getDoc,
  getDocs,
  setDoc,
  updateDoc,
  serverTimestamp,
  collection,
  query,
  where,
  orderBy,
  writeBatch,
  increment,
  Timestamp,
  runTransaction,
  arrayRemove,
} from "firebase/firestore";

const currentDir = dirname(fileURLToPath(import.meta.url));
const rules = readFileSync(
  resolve(currentDir, "../firestore.rules"),
  "utf8"
);

let testEnv;

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: "stadium-arena-2026",
    firestore: {
      host: "127.0.0.1",
      port: 8085,
      rules,
    },
  });

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();

    await setDoc(doc(db, "shows/active-test"), {
      title: "Active Test Show",
      status: "active",
      createdAt: new Date("2026-12-01T10:00:00Z"),
    });

    await setDoc(doc(db, "shows/active-test-2"), {
      title: "Second Active Show",
      status: "active",
      createdAt: new Date("2026-12-02T10:00:00Z"),
    });

    await setDoc(doc(db, "shows/inactive-test"), {
      title: "Inactive Test Show",
      status: "cancelled",
      createdAt: new Date("2026-12-03T10:00:00Z"),
    });

    await setDoc(doc(db, "shows/active-test/slots/slot-a"), {
      label: "Morning",
      status: "available",
      startAt: new Date("2026-12-12T08:00:00Z"),
    });

    await setDoc(doc(db, "shows/active-test/slots/slot-c"), {
      label: "Evening",
      status: "available",
      startAt: new Date("2026-12-12T18:00:00Z"),
    });

    await setDoc(doc(db, "shows/inactive-test/slots/slot-b"), {
      label: "Inactive Slot",
      status: "available",
      startAt: new Date("2026-12-15T08:00:00Z"),
    });

    await setDoc(doc(db, "users/alice"), {
      uid: "alice",
      name: "Alice",
      email: "alice@example.com",
      createdAt: new Date("2026-12-01T10:00:00Z"),
      updatedAt: new Date("2026-12-01T10:00:00Z"),
    });

    await setDoc(doc(db, "bookings/booking-alice"), {
      userId: "alice",
      showId: "active-test",
      slotId: "slot-a",
      seats: [1],
      seatCount: 1,
      status: "confirmed",
      showTitle: "Active Test Show",
      showDate: new Date("2030-12-12T00:00:00Z"),
      slotLabel: "Morning",
      slotStartAt: new Date("2030-12-12T08:00:00Z"),
    });

    await setDoc(doc(db, "notifications/test-notification"), {
      title: "Test notification",
      body: "Testing only",
      showId: "active-test",
      slotId: "slot-a",
      totalBooked: 1,
      isRead: false,
    });

    await setDoc(doc(db, "vendorDevices/test-device"), {
      fcmToken: "test-token",
      platform: "android",
      enabled: true,
    });
  });
});

after(async () => {
  if (testEnv) {
    await testEnv.cleanup();
  }
});

test("01 - Anyone can read an active show", async () => {
  const db = testEnv.unauthenticatedContext().firestore();
  await assertSucceeds(getDoc(doc(db, "shows/active-test")));
});

test("02 - The unauthenticated Vendor can read a cancelled show", async () => {
  const db = testEnv.unauthenticatedContext().firestore();
  await assertSucceeds(getDoc(doc(db, "shows/inactive-test")));
});

test("02A - A signed-in customer can directly read a cancelled show for booking history", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();
  await assertSucceeds(getDoc(doc(db, "shows/inactive-test")));
});

test("02B - An authenticated customer cannot query cancelled shows", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();
  const cancelledShows = query(
    collection(db, "shows"),
    where("status", "==", "cancelled")
  );
  await assertFails(getDocs(cancelledShows));
});

test("03 - A show with missing required fields is rejected", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();
  await assertFails(setDoc(doc(db, "shows/new-show"), {
    title: "Unauthorized Show",
    status: "active",
  }));
});

test("04 - Anyone can read slots of an active show", async () => {
  const db = testEnv.unauthenticatedContext().firestore();
  await assertSucceeds(
    getDoc(doc(db, "shows/active-test/slots/slot-a"))
  );
});

test("05 - The unauthenticated Vendor can read slots of a cancelled show", async () => {
  const db = testEnv.unauthenticatedContext().firestore();
  await assertSucceeds(
    getDoc(doc(db, "shows/inactive-test/slots/slot-b"))
  );
});

test("05A - A signed-in customer can directly read a cancelled slot for booking history", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();
  await assertSucceeds(
    getDoc(doc(db, "shows/inactive-test/slots/slot-b"))
  );
});

test("05B - An authenticated customer cannot query cancelled show's slots", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();
  const cancelledSlots = query(
    collection(db, "shows/inactive-test/slots")
  );
  await assertFails(getDocs(cancelledSlots));
});

test("06 - A customer can read their own profile", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();
  await assertSucceeds(getDoc(doc(db, "users/alice")));
});

test("07 - A customer cannot read another customer's profile", async () => {
  const db = testEnv.authenticatedContext("bob").firestore();
  await assertFails(getDoc(doc(db, "users/alice")));
});

test("08 - A new customer can create their own profile", async () => {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await deleteDoc(
      doc(context.firestore(), "users/profile-create-test-08")
    );
  });

  const db = testEnv.authenticatedContext("profile-create-test-08", {
    email: "new-profile@example.com",
  }).firestore();

  await assertSucceeds(setDoc(
    doc(db, "users/profile-create-test-08"),
    {
      uid: "profile-create-test-08",
      name: "New Profile",
      email: "new-profile@example.com",
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    }
  ));
});

test("08A - A customer cannot create a profile with a mismatched email", async () => {
  const uid = "profile-email-mismatch-test-08a";

  const db = testEnv.authenticatedContext(uid, {
    email: "correct@example.com",
  }).firestore();

  await assertFails(setDoc(doc(db, `users/${uid}`), {
    uid,
    name: "Email Mismatch",
    email: "wrong@example.com",
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  }));
});
test("09 - A customer cannot create a profile for another UID", async () => {
  const db = testEnv.authenticatedContext("bob", {
    email: "bob@example.com",
  }).firestore();

  await assertFails(setDoc(doc(db, "users/alice-copy"), {
    uid: "alice-copy",
    name: "Someone Else",
    email: "bob@example.com",
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  }));
});

test("10 - A customer can read their own booking", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();
  await assertSucceeds(getDoc(doc(db, "bookings/booking-alice")));
});

test("11 - A customer cannot read another customer's booking", async () => {
  const db = testEnv.authenticatedContext("bob").firestore();
  await assertFails(getDoc(doc(db, "bookings/booking-alice")));
});

test("12 - A booking without the matching slot update is rejected", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();

  await assertFails(setDoc(doc(db, "bookings/unauthorized-booking"), {
    userId: "alice",
    showId: "active-test",
    slotId: "slot-a",
    seats: [2],
    seatCount: 1,
    status: "confirmed",
  }));
});

test("12A - Customer notification inboxes and FCM device tokens are not accessible", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();

  await assertFails(getDoc(doc(db, "users/alice/notifications/old-notification")));
  await assertFails(setDoc(doc(db, "users/alice/notifications/new-notification"), {
    title: "Should not be writable",
    body: "Customer notifications are disabled",
  }));
  await assertFails(getDoc(doc(db, "users/alice/devices/old-device")));
  await assertFails(setDoc(doc(db, "users/alice/devices/new-device"), {
    token: "customer-device-token-that-is-long-enough",
    platform: "android",
    updatedAt: serverTimestamp(),
  }));
});

test("13 - Customers cannot read vendor notifications", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();
  await assertFails(
    getDoc(doc(db, "notifications/test-notification"))
  );
});

test("14 - Customers cannot read vendor device records", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();
  await assertFails(getDoc(doc(db, "vendorDevices/test-device")));
});

test("15 - Unauthenticated users cannot read customer profiles", async () => {
  const db = testEnv.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(db, "users/alice")));
});

test("16 - A customer can update their own name", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();

  await assertSucceeds(updateDoc(doc(db, "users/alice"), {
    name: "Alice Updated",
    updatedAt: serverTimestamp(),
  }));
});

test("17 - A customer cannot change their UID", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();

  await assertFails(updateDoc(doc(db, "users/alice"), {
    uid: "another-user",
    updatedAt: serverTimestamp(),
  }));
});

test("18 - A customer cannot change their email", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();

  await assertFails(updateDoc(doc(db, "users/alice"), {
    email: "another@example.com",
    updatedAt: serverTimestamp(),
  }));
});

test("19 - A customer cannot add an unauthorized profile field", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();

  await assertFails(updateDoc(doc(db, "users/alice"), {
    isAdmin: true,
    updatedAt: serverTimestamp(),
  }));
});

test("20 - A customer cannot change createdAt", async () => {
  const db = testEnv.authenticatedContext("alice").firestore();

  await assertFails(updateDoc(doc(db, "users/alice"), {
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
  }));
});

test("21 - A customer cannot update another customer's profile", async () => {
  const db = testEnv.authenticatedContext("bob").firestore();

  await assertFails(updateDoc(doc(db, "users/alice"), {
    name: "Changed by Bob",
    updatedAt: serverTimestamp(),
  }));
});

test("22 - Active shows query ordered by createdAt works", async () => {
  const db = testEnv.unauthenticatedContext().firestore();

  const showsQuery = query(
    collection(db, "shows"),
    where("status", "==", "active"),
    orderBy("createdAt", "desc")
  );

  const result = await assertSucceeds(getDocs(showsQuery));

  assert.equal(result.size, 2);

  for (const show of result.docs) {
    assert.equal(show.data().status, "active");
  }

  assert.equal(result.docs[0].id, "active-test-2");
});

test("23 - Slots query ordered by startAt works for an active show", async () => {
  const db = testEnv.unauthenticatedContext().firestore();

  const slotsQuery = query(
    collection(db, "shows/active-test/slots"),
    orderBy("startAt", "asc")
  );

  const result = await assertSucceeds(getDocs(slotsQuery));

  assert.equal(result.size, 2);
  assert.equal(result.docs[0].id, "slot-a");
  assert.equal(result.docs[1].id, "slot-c");
});

test("24 - Slots query for a cancelled show remains readable", async () => {
  const db = testEnv.unauthenticatedContext().firestore();

  const slotsQuery = query(
    collection(db, "shows/inactive-test/slots"),
    orderBy("startAt", "asc")
  );

  const result = await assertSucceeds(getDocs(slotsQuery));
  assert.equal(result.size, 1);
});


// ---------------------------------------------------------------------------
// Member 2 — Vendor writes on shows/slots WITHOUT Auth (shape validation only)
// ---------------------------------------------------------------------------

const SHOW_DAY = Timestamp.fromDate(new Date("2030-12-12T00:00:00Z"));
const at = (hour) =>
  Timestamp.fromDate(new Date(`2030-12-12T${String(hour).padStart(2, "0")}:00:00Z`));
const TINY_IMAGE = "aGVsbG8=";

function vendorDb() {
  return testEnv.unauthenticatedContext().firestore();
}

function validNewShow(overrides = {}) {
  return {
    title: "Vendor Match",
    description: "Created by the vendor",
    imageBase64: TINY_IMAGE,
    showDate: SHOW_DAY,
    status: "active",
    titleLowercase: "vendor match",
    slotCount: 0,
    createdAt: serverTimestamp(),
    ...overrides,
  };
}

function emptySlot(overrides = {}) {
  return {
    label: "Morning",
    startAt: at(10),
    totalSeats: 47,
    bookedSeats: [],
    totalBooked: 0,
    status: "available",
    ...overrides,
  };
}

// Seeds shows/{id} with `slotCount` and the given slots (rules disabled).
async function seedShow(id, slots = {}) {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, `shows/${id}`), {
      title: "Seeded",
      description: "Seeded show",
      imageBase64: TINY_IMAGE,
      showDate: SHOW_DAY,
      status: "active",
      titleLowercase: "seeded",
      slotCount: Object.keys(slots).length,
      createdAt: new Date("2026-12-01T10:00:00Z"),
    });
    for (const [slotId, data] of Object.entries(slots)) {
      await setDoc(doc(db, `shows/${id}/slots/${slotId}`), emptySlot(data));
    }
  });
}

async function addSlotBatch(db, showId, slotId, slot) {
  const batch = writeBatch(db);
  batch.set(doc(db, `shows/${showId}/slots/${slotId}`), slot);
  batch.update(doc(db, `shows/${showId}`), { slotCount: increment(1) });
  return batch.commit();
}

test("25 - Vendor without Auth can create a show with its first slot atomically", async () => {
  const db = vendorDb();
  const batch = writeBatch(db);
  batch.set(doc(db, "shows/v-create"), validNewShow({ slotCount: 1 }));
  batch.set(doc(db, "shows/v-create/slots/slot-1"), emptySlot());
  await assertSucceeds(batch.commit());
});

test("25A - Vendor cannot create a show without an initial slot", async () => {
  await assertFails(setDoc(
    doc(vendorDb(), "shows/v-create-without-slot"),
    validNewShow({ slotCount: 0 })
  ));
});

test("25B - Vendor cannot create a show with a slotCount that does not match its slots", async () => {
  const db = vendorDb();
  const batch = writeBatch(db);
  batch.set(doc(db, "shows/v-create-count-mismatch"), validNewShow({ slotCount: 2 }));
  batch.set(doc(db, "shows/v-create-count-mismatch/slots/slot-1"), emptySlot());
  await assertFails(batch.commit());
});

test("26 - Show with wrong titleLowercase is rejected", async () => {
  await assertFails(setDoc(
    doc(vendorDb(), "shows/v-bad-lower"),
    validNewShow({ titleLowercase: "something else" })
  ));
});

test("27 - Show with image larger than 700 KB is rejected", async () => {
  await assertFails(setDoc(
    doc(vendorDb(), "shows/v-big-image"),
    validNewShow({ imageBase64: "A".repeat(716801) })
  ));
});

test("28 - Show with an unknown field is rejected", async () => {
  await assertFails(setDoc(
    doc(vendorDb(), "shows/v-extra"),
    validNewShow({ isFeatured: true })
  ));
});

test("29 - Existing show cannot be overwritten by a new create", async () => {
  await seedShow("v-existing");
  await assertFails(setDoc(doc(vendorDb(), "shows/v-existing"), validNewShow()));
});

test("30 - Vendor can add a valid slot and increment slotCount", async () => {
  await seedShow("v-add-slot");
  await assertSucceeds(addSlotBatch(vendorDb(), "v-add-slot", "slot-1", emptySlot()));
});

test("31 - Adding a slot without updating slotCount is rejected", async () => {
  await seedShow("v-no-count");
  await assertFails(setDoc(doc(vendorDb(), "shows/v-no-count/slots/slot-1"), emptySlot()));
});

test("32 - Slot with capacity other than 47 is rejected", async () => {
  await seedShow("v-cap");
  await assertFails(addSlotBatch(vendorDb(), "v-cap", "slot-1", emptySlot({ totalSeats: 50 })));
});

test("33 - New slot that starts with booked seats is rejected", async () => {
  await seedShow("v-prebooked");
  await assertFails(addSlotBatch(
    vendorDb(), "v-prebooked", "slot-1",
    emptySlot({ bookedSeats: [1], totalBooked: 1 })
  ));
});

test("34 - Slot outside the show day is rejected", async () => {
  await seedShow("v-day");
  await assertFails(addSlotBatch(
    vendorDb(), "v-day", "slot-1",
    emptySlot({ startAt: Timestamp.fromDate(new Date("2026-12-13T10:00:00Z")) })
  ));
});

test("35 - A 6th slot is rejected", async () => {
  await seedShow("v-six", {
    "slot-1": { startAt: at(8) }, "slot-2": { startAt: at(9) },
    "slot-3": { startAt: at(10) }, "slot-4": { startAt: at(11) },
    "slot-5": { startAt: at(12) },
  });
  await assertFails(addSlotBatch(vendorDb(), "v-six", "slot-6", emptySlot({ startAt: at(13) })));
});


test("35A - A slot ID outside slot-1 through slot-5 is rejected", async () => {
  await seedShow("v-invalid-slot-id");
  await assertFails(addSlotBatch(
    vendorDb(), "v-invalid-slot-id", "random-id", emptySlot()
  ));
});

test("35B - slotCount cannot be changed without creating or deleting one slot", async () => {
  await seedShow("v-count-tamper");
  await assertFails(updateDoc(doc(vendorDb(), "shows/v-count-tamper"), {
    slotCount: 5,
  }));
});

test("36 - Vendor cannot change bookedSeats or totalBooked", async () => {
  await seedShow("v-book-fields", { "slot-1": {} });
  await assertFails(updateDoc(doc(vendorDb(), "shows/v-book-fields/slots/slot-1"), {
    bookedSeats: [5],
    totalBooked: 1,
  }));
});

test("37 - startAt of a booked slot cannot change; label can", async () => {
  await seedShow("v-booked-time", { "slot-1": { bookedSeats: [1, 2], totalBooked: 2 } });
  const ref = doc(vendorDb(), "shows/v-booked-time/slots/slot-1");
  await assertFails(updateDoc(ref, { startAt: at(11) }));
  await assertSucceeds(updateDoc(ref, { label: "Renamed", updatedAt: serverTimestamp() }));
});

test("38 - startAt of an empty slot can change within the show day", async () => {
  await seedShow("v-empty-time", { "slot-1": {} });
  const ref = doc(vendorDb(), "shows/v-empty-time/slots/slot-1");
  await assertSucceeds(updateDoc(ref, { startAt: at(15) }));
  await assertFails(updateDoc(ref, {
    startAt: Timestamp.fromDate(new Date("2026-12-14T15:00:00Z")),
  }));
});

test("39 - A booked slot cannot be deleted", async () => {
  await seedShow("v-del-booked", { "slot-1": { bookedSeats: [3], totalBooked: 1 } });
  const db = vendorDb();
  const batch = writeBatch(db);
  batch.delete(doc(db, "shows/v-del-booked/slots/slot-1"));
  batch.update(doc(db, "shows/v-del-booked"), { slotCount: increment(-1) });
  await assertFails(batch.commit());
});

test("40A - A show cannot be deleted while child slots remain", async () => {
  await seedShow("v-show-only-delete", { "slot-1": {} });
  await assertFails(deleteDoc(doc(vendorDb(), "shows/v-show-only-delete")));
});

test("40B - A show and all empty slots can be hard-delete atomically", async () => {
  await seedShow("v-show-full-delete", {
    "slot-1": {}, "slot-2": { startAt: at(14) },
  });
  const db = vendorDb();
  const batch = writeBatch(db);
  batch.delete(doc(db, "shows/v-show-full-delete/slots/slot-1"));
  batch.delete(doc(db, "shows/v-show-full-delete/slots/slot-2"));
  batch.delete(doc(db, "shows/v-show-full-delete"));
  await assertSucceeds(batch.commit());
});

test("40 - An empty slot can be deleted with slotCount decrement", async () => {
  await seedShow("v-del-empty", { "slot-1": {} });
  const db = vendorDb();
  const batch = writeBatch(db);
  batch.delete(doc(db, "shows/v-del-empty/slots/slot-1"));
  batch.update(doc(db, "shows/v-del-empty"), { slotCount: increment(-1) });
  await assertSucceeds(batch.commit());
});

test("41 - Soft delete: show and booked slot become cancelled", async () => {
  await seedShow("v-soft", { "slot-1": { bookedSeats: [1], totalBooked: 1 } });
  const db = vendorDb();
  const batch = writeBatch(db);
  batch.update(doc(db, "shows/v-soft"), {
    status: "cancelled",
    updatedAt: serverTimestamp(),
  });
  batch.update(doc(db, "shows/v-soft/slots/slot-1"), {
    status: "cancelled",
    updatedAt: serverTimestamp(),
  });
  await assertSucceeds(batch.commit());
});

test("42 - Vendor cannot change createdAt of a show", async () => {
  await seedShow("v-created");
  await assertFails(updateDoc(doc(vendorDb(), "shows/v-created"), {
    createdAt: serverTimestamp(),
  }));
});

test("43 - Vendor still cannot read bookings", async () => {
  await assertFails(getDoc(doc(vendorDb(), "bookings/booking-alice")));
});


// ---------------------------------------------------------------------------
// Member 5 — Booking: booking document + slot update in ONE write
// ---------------------------------------------------------------------------

function customerDb(uid) {
  return testEnv
    .authenticatedContext(uid, { email: `${uid}@example.com` })
    .firestore();
}

// Same writes as BookingService.bookSeats, as one batch.
function bookBatch(db, {
  uid, showId, slotId, bookingId, seats, before,
  slotStartAt = at(10), extra = {},
}) {
  const booked = [...new Set([...before, ...seats])].sort((a, b) => a - b);
  const batch = writeBatch(db);
  batch.set(doc(db, `bookings/${bookingId}`), {
    userId: uid,
    showId,
    slotId,
    seats,
    seatCount: seats.length,
    status: "confirmed",
    createdAt: serverTimestamp(),
    showTitle: "Seeded",
    showDate: SHOW_DAY,
    slotLabel: "Morning",
    slotStartAt,
    ...extra,
  });
  batch.update(doc(db, `shows/${showId}/slots/${slotId}`), {
    bookedSeats: booked,
    totalBooked: booked.length,
    status: booked.length === 47 ? "full" : "available",
    lastBookingId: bookingId,
    updatedAt: serverTimestamp(),
  });
  return batch.commit();
}

test("44 - Signed-in customer can book seats (booking + slot together)", async () => {
  await seedShow("b-ok", { "slot-1": {} });
  await assertSucceeds(bookBatch(customerDb("alice"), {
    uid: "alice", showId: "b-ok", slotId: "slot-1", bookingId: "bk-44",
    seats: [3, 4], before: [],
  }));
});

test("44A - Booking after the slot start time is rejected", async () => {
  await seedShow("b-expired", {
    "slot-1": { startAt: Timestamp.fromDate(new Date("2020-12-12T10:00:00Z")) },
  });
  await assertFails(bookBatch(customerDb("alice"), {
    uid: "alice", showId: "b-expired", slotId: "slot-1", bookingId: "bk-44a",
    seats: [3], before: [],
    slotStartAt: Timestamp.fromDate(new Date("2020-12-12T10:00:00Z")),
  }));
});

test("45 - Unauthenticated user cannot book", async () => {
  await seedShow("b-anon", { "slot-1": {} });
  await assertFails(bookBatch(vendorDb(), {
    uid: "alice", showId: "b-anon", slotId: "slot-1", bookingId: "bk-45",
    seats: [1], before: [],
  }));
});

test("46 - Booking for another user's ID is rejected", async () => {
  await seedShow("b-other", { "slot-1": {} });
  await assertFails(bookBatch(customerDb("alice"), {
    uid: "bob", showId: "b-other", slotId: "slot-1", bookingId: "bk-46",
    seats: [1], before: [],
  }));
});

test("47 - Adding seats to a slot without a booking is rejected", async () => {
  await seedShow("b-noboking", { "slot-1": {} });
  await assertFails(updateDoc(doc(customerDb("alice"), "shows/b-noboking/slots/slot-1"), {
    bookedSeats: [9],
    totalBooked: 1,
    lastBookingId: "ghost",
  }));
});

test("48 - Booking an already booked seat is rejected", async () => {
  await seedShow("b-taken", { "slot-1": { bookedSeats: [5], totalBooked: 1 } });
  await assertFails(bookBatch(customerDb("alice"), {
    uid: "alice", showId: "b-taken", slotId: "slot-1", bookingId: "bk-48",
    seats: [5, 6], before: [5],
  }));
});

test("49 - Empty, duplicate and out-of-range seats are rejected", async () => {
  await seedShow("b-invalid", { "slot-1": {} });
  const db = customerDb("alice");
  const base = { uid: "alice", showId: "b-invalid", slotId: "slot-1", before: [] };
  await assertFails(bookBatch(db, { ...base, bookingId: "bk-49a", seats: [] }));
  await assertFails(bookBatch(db, { ...base, bookingId: "bk-49b", seats: [0] }));
  await assertFails(bookBatch(db, { ...base, bookingId: "bk-49c", seats: [48] }));
  await assertFails(bookBatch(db, {
    ...base, bookingId: "bk-49d", seats: [2, 2],
    extra: { seatCount: 2 },
  }));
});

test("50 - Customer cannot remove booked seats or reduce totalBooked", async () => {
  await seedShow("b-reduce", { "slot-1": { bookedSeats: [1, 2], totalBooked: 2 } });
  await assertFails(updateDoc(doc(customerDb("alice"), "shows/b-reduce/slots/slot-1"), {
    bookedSeats: arrayRemove(2),
    totalBooked: 1,
  }));
});

test("51 - Customer cannot change slot label, startAt or totalSeats", async () => {
  await seedShow("b-fields", { "slot-1": {} });
  const ref = doc(customerDb("alice"), "shows/b-fields/slots/slot-1");
  await assertFails(updateDoc(ref, { label: "Hacked" }));
  await assertFails(updateDoc(ref, { totalSeats: 50 }));
});

test("51A - Signed-in customers cannot perform vendor show or slot writes", async () => {
  await seedShow("customer-vendor-write", { "slot-1": {} });
  const db = customerDb("alice");

  await assertFails(updateDoc(doc(db, "shows/customer-vendor-write"), {
    title: "Customer edit",
    titleLowercase: "customer edit",
    updatedAt: serverTimestamp(),
  }));

  await assertFails(setDoc(
    doc(db, "shows/customer-vendor-write/slots/slot-2"),
    emptySlot()
  ));

  await assertFails(updateDoc(
    doc(db, "shows/customer-vendor-write/slots/slot-1"),
    { label: "Customer edit" }
  ));

  await assertFails(deleteDoc(
    doc(db, "shows/customer-vendor-write/slots/slot-1")
  ));

  await assertFails(deleteDoc(doc(db, "shows/customer-vendor-write")));
});

test("52 - Booking a cancelled slot is rejected", async () => {
  await seedShow("b-cancelled", { "slot-1": { status: "cancelled" } });
  await assertFails(bookBatch(customerDb("alice"), {
    uid: "alice", showId: "b-cancelled", slotId: "slot-1", bookingId: "bk-52",
    seats: [1], before: [],
  }));
});

test("53 - Booking the 47th seat marks the slot full", async () => {
  const fortySix = Array.from({ length: 46 }, (_, i) => i + 1);
  await seedShow("b-full", { "slot-1": { bookedSeats: fortySix, totalBooked: 46 } });
  await assertSucceeds(bookBatch(customerDb("alice"), {
    uid: "alice", showId: "b-full", slotId: "slot-1", bookingId: "bk-53",
    seats: [47], before: fortySix,
  }));
});

test("54 - A booking cannot be updated or deleted", async () => {
  await seedShow("b-immutable", { "slot-1": {} });
  const db = customerDb("alice");
  await assertSucceeds(bookBatch(db, {
    uid: "alice", showId: "b-immutable", slotId: "slot-1", bookingId: "bk-54",
    seats: [7], before: [],
  }));
  await assertFails(updateDoc(doc(db, "bookings/bk-54"), { seats: [8] }));
  await assertFails(deleteDoc(doc(db, "bookings/bk-54")));
});

test("55 - Customer can list only their own bookings", async () => {
  const db = customerDb("alice");
  await assertSucceeds(getDocs(query(
    collection(db, "bookings"), where("userId", "==", "alice")
  )));
  await assertFails(getDocs(query(
    collection(db, "bookings"), where("userId", "==", "bob")
  )));
});

test("56 - Two customers booking the same seat at once: only one succeeds", async () => {
  await seedShow("b-race", { "slot-1": {} });

  // Same logic as BookingService.bookSeats (transaction with fresh reads).
  async function book(uid, bookingId) {
    const db = customerDb(uid);
    const slotRef = doc(db, "shows/b-race/slots/slot-1");
    return runTransaction(db, async (tx) => {
      const slot = (await tx.get(slotRef)).data();
      if (slot.bookedSeats.includes(10)) throw new Error("SeatsTaken");
      const booked = [...slot.bookedSeats, 10].sort((a, b) => a - b);
      tx.set(doc(db, `bookings/${bookingId}`), {
        userId: uid, showId: "b-race", slotId: "slot-1", seats: [10],
        seatCount: 1, status: "confirmed", createdAt: serverTimestamp(),
        showTitle: "Seeded", showDate: SHOW_DAY, slotLabel: "Morning",
        slotStartAt: at(10),
      });
      tx.update(slotRef, {
        bookedSeats: booked, totalBooked: booked.length, status: "available",
        lastBookingId: bookingId, updatedAt: serverTimestamp(),
      });
    });
  }

  const results = await Promise.allSettled([
    book("alice", "bk-56a"),
    book("bob", "bk-56b"),
  ]);
  const ok = results.filter((r) => r.status === "fulfilled").length;
  assert.equal(ok, 1);

  await testEnv.withSecurityRulesDisabled(async (context) => {
    const slot = (await getDoc(doc(context.firestore(), "shows/b-race/slots/slot-1"))).data();
    assert.deepEqual(slot.bookedSeats, [10]);
    assert.equal(slot.totalBooked, 1);
  });
});

// ---------------------------------------------------------------------------
// Vendor push registration (single login-free Vendor installation)
// ---------------------------------------------------------------------------

test("57 - Anonymous Vendor can register a valid write-only FCM token", async () => {
  const db = vendorDb();
  await assertSucceeds(setDoc(doc(db, "vendorPushRegistration/primary"), {
    token: "valid-vendor-registration-token-long-enough",
    platform: "android",
    updatedAt: serverTimestamp(),
  }));
  await assertFails(getDoc(doc(db, "vendorPushRegistration/primary")));
});

test("58 - Vendor push registration rejects malformed or extra fields", async () => {
  const db = vendorDb();
  await assertFails(setDoc(doc(db, "vendorPushRegistration/primary"), {
    token: "valid-vendor-registration-token-long-enough",
    platform: "windows",
    updatedAt: serverTimestamp(),
  }));
  await assertFails(setDoc(doc(db, "vendorPushRegistration/primary"), {
    token: "valid-vendor-registration-token-long-enough",
    platform: "android",
    updatedAt: serverTimestamp(),
    trusted: true,
  }));
  await assertFails(setDoc(doc(db, "vendorPushRegistration/primary"), {
    token: "short",
    platform: "android",
    updatedAt: serverTimestamp(),
  }));
});

test("59 - Customers cannot overwrite the Vendor push registration", async () => {
  const db = customerDb("alice");
  await assertFails(setDoc(doc(db, "vendorPushRegistration/primary"), {
    token: "customer-overwrite-token-long-enough",
    platform: "android",
    updatedAt: serverTimestamp(),
  }));
});
