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

test("02 - Anyone cannot read an inactive show", async () => {
  const db = testEnv.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(db, "shows/inactive-test")));
});

test("03 - Customers cannot create or modify shows", async () => {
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

test("05 - Anyone cannot read slots of an inactive show", async () => {
  const db = testEnv.unauthenticatedContext().firestore();
  await assertFails(
    getDoc(doc(db, "shows/inactive-test/slots/slot-b"))
  );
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

test("12 - Customers cannot create bookings directly", async () => {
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

test("24 - Slots query for an inactive show is denied", async () => {
  const db = testEnv.unauthenticatedContext().firestore();

  const slotsQuery = query(
    collection(db, "shows/inactive-test/slots"),
    orderBy("startAt", "asc")
  );

  await assertFails(getDocs(slotsQuery));
});





