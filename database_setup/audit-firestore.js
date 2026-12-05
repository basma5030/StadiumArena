const { initializeApp, cert } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");

const {
  validateShow,
  validateSlot,
  LIMITS,
} = require("./schema");

const serviceAccount = require(
  "C:\\StadiumArena_Secrets\\service-account.json"
);

initializeApp({
  credential: cert(serviceAccount),
  projectId: "stadium-arena-2026",
});

const db = getFirestore();

async function auditFirestore() {
  console.log("Starting READ-ONLY Firestore contract audit...\n");

  const showsSnapshot = await db.collection("shows").get();

  let totalSlots = 0;
  let errors = 0;
  let warnings = 0;

  console.log(`Shows found: ${showsSnapshot.size}\n`);

  for (const showDoc of showsSnapshot.docs) {
    const show = showDoc.data();

    console.log(`SHOW: ${showDoc.id}`);

    const slotsSnapshot = await showDoc.ref
      .collection("slots")
      .get();

    totalSlots += slotsSnapshot.size;

    const showResult = validateShow(show, slotsSnapshot.size);

    if (!showResult.valid) {
      console.log(`  ERROR: ${showResult.error}`);
      errors++;
    } else {
      console.log("  PASS - Show data contract");
    }

    if (
      slotsSnapshot.size < 1 ||
      slotsSnapshot.size > LIMITS.MAX_SLOTS_PER_SHOW
    ) {
      console.log(
        `  ERROR: Show has ${slotsSnapshot.size} slots; expected 1 to ${LIMITS.MAX_SLOTS_PER_SHOW}.`
      );
      errors++;
    }

    console.log(`  Slots found: ${slotsSnapshot.size}`);

    for (const slotDoc of slotsSnapshot.docs) {
      const slotResult = validateSlot(slotDoc.data());

      if (!slotResult.valid) {
        console.log(
          `  ERROR in slot ${slotDoc.id}: ${slotResult.error}`
        );
        errors++;
      } else {
        console.log(`  PASS - Slot ${slotDoc.id}`);
      }
    }

    console.log("");
  }

  console.log("========== AUDIT SUMMARY ==========");
  console.log(`Total shows: ${showsSnapshot.size}`);
  console.log(`Total slots: ${totalSlots}`);
  console.log(`Errors: ${errors}`);
  console.log(`Warnings: ${warnings}`);
  console.log("===================================");

  if (errors === 0) {
    console.log("No structural errors found.");
  } else {
    console.log("Some data needs attention.");
  }

  console.log("\nREAD-ONLY audit completed. No data was changed.");
}

auditFirestore().catch((error) => {
  console.error("Audit failed:", error.message);
  process.exitCode = 1;
});
