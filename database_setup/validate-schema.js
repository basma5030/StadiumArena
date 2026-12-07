const schema = require("./schema");

const {
  validateSeats,
  validateShow,
  validateSlot,
  validateBooking,
  validateUser,
  validateNotification,
  validateVendorDevice,
} = schema;

const now = new Date();

const tests = [
  ["Valid seats", validateSeats([1, 12, 47]), true],
  ["Reject seat 48", validateSeats([48]), false],
  ["Reject duplicate seats", validateSeats([5, 5]), false],
  ["Reject empty seats", validateSeats([]), false],

  ["Valid show", validateShow({
    title: "Stunt Show",
    description: "Demo show",
    imageBase64: "",
    showDate: now,
    status: "active",
    createdAt: now,
    titleLowercase: "stunt show",
  }, 3), true],

  ["Reject more than 5 slots", validateShow({
    title: "Stunt Show",
    description: "Demo show",
    imageBase64: "",
    showDate: now,
    status: "active",
    createdAt: now,
    titleLowercase: "stunt show",
  }, 6), false],

  ["Reject show without createdAt", validateShow({
    title: "Stunt Show",
    description: "Demo show",
    imageBase64: "",
    showDate: now,
    status: "active",
    titleLowercase: "stunt show",
  }, 3), false],

  ["Reject show without titleLowercase", validateShow({
    title: "Stunt Show",
    description: "Demo show",
    imageBase64: "",
    showDate: now,
    status: "active",
    createdAt: now,
  }, 3), false],

  ["Reject incorrect titleLowercase", validateShow({
    title: "Stunt Show",
    description: "Demo show",
    imageBase64: "",
    showDate: now,
    status: "active",
    createdAt: now,
    titleLowercase: "different title",
  }, 3), false],

  ["Valid available slot", validateSlot({
    label: "7:00 PM",
    startAt: now,
    totalSeats: 47,
    bookedSeats: [1, 2],
    totalBooked: 2,
    status: "available",
  }), true],

  ["Valid full slot", validateSlot({
    label: "7:00 PM",
    startAt: now,
    totalSeats: 47,
    bookedSeats: Array.from({length: 47}, (_, i) => i + 1),
    totalBooked: 47,
    status: "full",
  }), true],

  ["Reject incorrect totalBooked", validateSlot({
    label: "7:00 PM",
    startAt: now,
    totalSeats: 47,
    bookedSeats: [1, 2],
    totalBooked: 1,
    status: "available",
  }), false],

  ["Reject invalid slot status", validateSlot({
    label: "7:00 PM",
    startAt: now,
    totalSeats: 47,
    bookedSeats: [],
    totalBooked: 0,
    status: "unknown",
  }), false],

  ["Valid booking", validateBooking({
    userId: "user-1",
    showId: "show-1",
    slotId: "slot-1",
    seats: [12, 13],
    seatCount: 2,
    status: "confirmed",
  }), true],

  ["Reject wrong seatCount", validateBooking({
    userId: "user-1",
    showId: "show-1",
    slotId: "slot-1",
    seats: [12, 13],
    seatCount: 1,
    status: "confirmed",
  }), false],

  ["Valid user", validateUser({
    uid: "user-1",
    name: "Test User",
    email: "test@example.com",
  }), true],

  ["Valid notification", validateNotification({
    type: "booking_created",
    title: "New Booking",
    body: "Two seats booked",
    showId: "show-1",
    slotId: "slot-1",
    totalBooked: 2,
    isRead: false,
  }), true],

  ["Valid vendor device", validateVendorDevice({
    fcmToken: "test-token",
    platform: "android",
    enabled: true,
  }), true],
];

let passed = 0;

for (const [name, result, expected] of tests) {
  const success = result.valid === expected;
  console.log(`${success ? "PASS" : "FAIL"} - ${name}`);

  if (success) {
    passed++;
  } else {
    console.log("  Error:", result.error);
  }
}

console.log(`\nResults: ${passed}/${tests.length} tests passed`);

console.log("\nAvailable collections:");
console.log(schema.COLLECTIONS);

if (passed !== tests.length) {
  process.exitCode = 1;
}

