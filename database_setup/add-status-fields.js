const { db, FieldValue } = require("./firebase-admin");

const demoShowIds = [
  "demo-show-1",
  "demo-show-2",
  "demo-show-3",
];

async function addStatusFields() {
  const batch = db.batch();
  let updatedShows = 0;
  let updatedSlots = 0;

  for (const showId of demoShowIds) {
    const showRef = db.collection("shows").doc(showId);
    const showDoc = await showRef.get();

    if (!showDoc.exists) {
      console.log(`NOT FOUND: ${showId}`);
      continue;
    }

    if (!showDoc.data().status) {
      batch.update(showRef, {
        status: "active",
        updatedAt: FieldValue.serverTimestamp(),
      });
      updatedShows++;
    }

    const slots = await showRef.collection("slots").get();

    for (const slotDoc of slots.docs) {
      const slot = slotDoc.data();

      if (!slot.status) {
        const bookedSeats = slot.bookedSeats || [];
        const status =
          bookedSeats.length >= slot.totalSeats
            ? "full"
            : "available";

        batch.update(slotDoc.ref, {
          status,
          updatedAt: FieldValue.serverTimestamp(),
        });

        updatedSlots++;
      }
    }
  }

  if (updatedShows + updatedSlots > 0) {
    await batch.commit();
  }

  console.log("\nStatus migration completed.");
  console.log(`Updated shows: ${updatedShows}`);
  console.log(`Updated slots: ${updatedSlots}`);
  console.log("setup-test-show was not modified.");
}

addStatusFields().catch((error) => {
  console.error("Migration failed:", error.message);
  process.exitCode = 1;
});
