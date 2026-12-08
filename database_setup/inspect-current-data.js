const { db } = require("./firebase-admin");

async function inspect() {
  const shows = await db.collection("shows").get();

  for (const doc of shows.docs) {
    const data = doc.data();

    console.log("\n========== SHOW:", doc.id, "==========");
    console.log("title:", data.title);
    console.log("titleLowercase:", data.titleLowercase);
    console.log("status:", data.status);
    console.log("createdAt exists:", data.createdAt != null);

    const slots = await doc.ref.collection("slots").get();

    for (const slot of slots.docs) {
      const slotData = slot.data();

      console.log("  SLOT:", slot.id);
      console.log("  status:", slotData.status);
      console.log("  totalSeats:", slotData.totalSeats);
      console.log("  totalBooked:", slotData.totalBooked);
    }
  }

  console.log("\nREAD-ONLY inspection completed.");
}

inspect().catch(error => {
  console.error("Inspection failed:", error);
  process.exitCode = 1;
});
