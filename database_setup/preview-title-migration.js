const { db } = require("./firebase-admin");

const demoShowIds = [
  "demo-show-1",
  "demo-show-2",
  "demo-show-3",
];

async function previewMigration() {
  console.log("READ-ONLY MIGRATION PREVIEW\n");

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

    console.log(`SHOW: ${id}`);
    console.log(`  Current: ${data.titleLowercase}`);
    console.log(`  Proposed: ${expected}`);
    console.log(
      `  Action: ${
        data.titleLowercase === expected
          ? "NO CHANGE"
          : "ADD OR CORRECT titleLowercase"
      }`
    );
  }

  console.log("\nNo Firestore data was changed.");
}

previewMigration().catch(error => {
  console.error("Preview failed:", error);
  process.exitCode = 1;
});
