
const schema = require("./schema");
const now = new Date();

const cases = [
  ["valid seats", schema.validateSeats([1, 12, 47]), true],
  ["reject seat 48", schema.validateSeats([48]), false],
  ["reject duplicate seats", schema.validateSeats([5, 5]), false],
  ["reject empty seats", schema.validateSeats([]), false],
  ["valid show", schema.validateShow({ title:"Stunt Show", description:"Demo", imageBase64:"aGVsbG8=", showDate:now, status:"active", createdAt:now, titleLowercase:"stunt show" }, 0), true],
  ["reject six slots", schema.validateShow({ title:"Stunt Show", description:"Demo", imageBase64:"aGVsbG8=", showDate:now, status:"active", createdAt:now, titleLowercase:"stunt show" }, 6), false],
  ["valid available slot", schema.validateSlot({ label:"Evening", startAt:now, totalSeats:47, bookedSeats:[1,2], totalBooked:2, status:"available" }), true],
  ["valid booking", schema.validateBooking({ userId:"u1", showId:"s1", slotId:"slot-1", seats:[12,13], seatCount:2, status:"confirmed", createdAt:now }), true],
  ["valid normalized user", schema.validateUser({ uid:"u1", name:"Test", email:"test@example.com", createdAt:now, updatedAt:now }), true],
  ["reject mixed-case email", schema.validateUser({ uid:"u1", name:"Test", email:"Test@Example.com", createdAt:now, updatedAt:now }), false],
  ["valid customer notification", schema.validateCustomerNotification({ type:"show_updated", title:"Updated", body:"Details changed", showId:"s1", route:"show_details", createdAt:now, isRead:false, deliveryStatus:"pending" }), true],
  ["reject legacy booking notification type", schema.validateCustomerNotification({ type:"booking_created", title:"Booking", body:"Booked", showId:"s1", route:"show_details", createdAt:now, isRead:false, deliveryStatus:"pending" }), false],
  ["valid customer device", schema.validateCustomerDevice({ token:"fcm-token-12345678901234567890", platform:"android", updatedAt:now }), true],
  ["reject invalid device platform", schema.validateCustomerDevice({ token:"fcm-token-12345678901234567890", platform:"windows", updatedAt:now }), false],
];

let passed = 0;
for (const [name, actual, expected] of cases) {
  const ok = actual.valid === expected;
  console.log(`${ok ? "PASS" : "FAIL"} - ${name}`);
  if (ok) passed++;
  else console.error("  ", actual.error);
}
console.log(`\nResults: ${passed}/${cases.length} tests passed`);
console.log("\nCurrent collection contract:", schema.COLLECTIONS);
if (passed !== cases.length) process.exitCode = 1;
