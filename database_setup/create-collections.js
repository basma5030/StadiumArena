const { initializeApp, cert } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");

const serviceAccount = require("C:\\StadiumArena_Secrets\\service-account.json");

initializeApp({
  credential: cert(serviceAccount),
  projectId: "stadium-arena-2026"
});

const db = getFirestore();

const collections = [
  "users",
  "bookings",
  "notifications",
  "vendorDevices"
];

async function main() {
  console.log("Creating missing Firestore collections...\n");

  for (const name of collections) {
    const ref = db.collection(name).doc("setup_placeholder_v1");
    const existing = await ref.get();

    if (existing.exists) {
      console.log(`EXISTS: ${name}`);
      continue;
    }

    await ref.set({
      isPlaceholder: true,
      recordType: "collection_setup",
      note: "Temporary setup document - not real application data",
      createdAt: FieldValue.serverTimestamp()
    });

    console.log(`CREATED: ${name}`);
  }

  console.log("\nVerifying collections...\n");

  for (const name of collections) {
    const snapshot = await db.collection(name).get();
    console.log(`${name}: ${snapshot.size} document(s)`);
  }

  console.log("\nDONE");
  process.exit(0);
}

main().catch(error => {
  console.error("ERROR:", error);
  process.exit(1);
});

