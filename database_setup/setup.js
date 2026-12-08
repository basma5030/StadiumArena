
const { initializeApp, cert } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");

const serviceAccount = require(
  "C:\\StadiumArena_Secrets\\service-account.json"
);

initializeApp({
  credential: cert(serviceAccount),
  projectId: "stadium-arena-2026",
});

const db = getFirestore();

// بيانات تجريبية مؤقتة
const shows = [
  {
    id: "demo-show-1",
    title: "Stadium Arena - Demo Match 1",
    description: "First demo match for testing the booking system.",
    date: "2026-12-12",
    slots: [
      { id: "slot-1", label: "4:00 PM", time: "16:00" },
      { id: "slot-2", label: "6:00 PM", time: "18:00" },
      { id: "slot-3", label: "8:00 PM", time: "20:00" },
    ],
  },
  {
    id: "demo-show-2",
    title: "Stadium Arena - Demo Match 2",
    description: "Second demo match for testing the booking system.",
    date: "2026-12-15",
    slots: [
      { id: "slot-1", label: "3:00 PM", time: "15:00" },
      { id: "slot-2", label: "5:00 PM", time: "17:00" },
      { id: "slot-3", label: "7:00 PM", time: "19:00" },
    ],
  },
  {
    id: "demo-show-3",
    title: "Stadium Arena - Demo Match 3",
    description: "Third demo match for testing the booking system.",
    date: "2026-12-19",
    slots: [
      { id: "slot-1", label: "4:00 PM", time: "16:00" },
      { id: "slot-2", label: "6:00 PM", time: "18:00" },
      { id: "slot-3", label: "8:00 PM", time: "20:00" },
    ],
  },
];

async function createDemoShow(show) {
  const showRef = db.collection("shows").doc(show.id);

  const slotRefs = show.slots.map((slot) =>
    showRef.collection("slots").doc(slot.id)
  );

  const created = await db.runTransaction(async (transaction) => {
    const existingShow = await transaction.get(showRef);

    const existingSlots = await Promise.all(
      slotRefs.map((ref) => transaction.get(ref))
    );

    const anySlotExists = existingSlots.some((doc) => doc.exists);
    const allSlotsExist = existingSlots.every((doc) => doc.exists);

    // لو العرض ومواعيده موجودين بالفعل، نتخطاهم بدون تكرار
    if (existingShow.exists && allSlotsExist) {
      return false;
    }

    // منع الكتابة فوق بيانات موجودة أو ترك بيانات ناقصة
    if (existingShow.exists || anySlotExists) {
      throw new Error(
        `Incomplete existing data for show: ${show.id}. No changes made.`
      );
    }

    transaction.create(showRef, {
      title: show.title,
      description: show.description,
      imageBase64: "",
      slotCount: show.slots.length,
      showDate: new Date(`${show.date}T00:00:00+02:00`),
      status: "active",
      titleLowercase: show.title.trim().toLowerCase(),
      createdAt: FieldValue.serverTimestamp(),
    });

    show.slots.forEach((slot, index) => {
      transaction.create(slotRefs[index], {
        label: slot.label,
        startAt: new Date(
          `${show.date}T${slot.time}:00+02:00`
        ),
        bookedSeats: [],
        totalBooked: 0,
        totalSeats: 47,
        status: "available",
      });
    });

    return true;
  });

  if (created) {
    console.log(`Created: ${show.title}`);
  } else {
    console.log(`Already exists, skipped: ${show.title}`);
  }
}

async function setupDatabase() {
  console.log("Starting demo data setup...");

  for (const show of shows) {
    await createDemoShow(show);
  }

  console.log("Demo data setup completed successfully!");
  console.log("Total demo shows: 3");
  console.log("Total demo slots: 9");
  console.log("Total available seats: 423");
}

setupDatabase()
  .then(() => process.exit(0))
  .catch((error) => {
    console.error("Setup failed:", error.message);
    process.exit(1);
  });

