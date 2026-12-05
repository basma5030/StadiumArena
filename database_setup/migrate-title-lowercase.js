const { initializeApp, cert } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");

const serviceAccount = require(
  "C:\\StadiumArena_Secrets\\service-account.json"
);

initializeApp({
  credential: cert(serviceAccount),
  projectId: "stadium-arena-2026",
});

const db = getFirestore();

const demoShowIds = [
  "demo-show-1",
  "demo-show-2",
  "demo-show-3",
];

async function migrate() {
  console.log("Starting limited titleLowercase migration...\n");

  for (const id of demoShowIds) {
    const ref = db.collection("shows").doc(id);
    const snapshot = await ref.get();

    if (!snapshot.exists) {
      console.log(`SKIP ${id}: document not found`);
      continue;
    }

    const data = snapshot.data();

    if (typeof data.title !== "string" || !data.title.trim()) {
      console.log(`SKIP ${id}: invalid title`);
      continue;
    }

    const expected = data.title.trim().toLowerCase();

    if (
      data.titleLowercase !== undefined &&
      data.titleLowercase !== expected
    ) {
      console.log(`SKIP ${id}: existing value differs; no overwrite`);
      continue;
    }

    if (data.titleLowercase === expected) {
      console.log(`NO CHANGE ${id}: already correct`);
      continue;
    }

    await ref.update({
      titleLowercase: expected,
    });

    console.log(`UPDATED ${id}: ${expected}`);
  }

  console.log("\nMigration completed.");
}

migrate().catch(error => {
  console.error("Migration failed:", error);
  process.exitCode = 1;
});
