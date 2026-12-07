const COLLECTIONS = Object.freeze({
  SHOWS: "shows",
  USERS: "users",
  BOOKINGS: "bookings",
  NOTIFICATIONS: "notifications",
  VENDOR_DEVICES: "vendorDevices",
});

const SUBCOLLECTIONS = Object.freeze({
  SLOTS: "slots",
});

const LIMITS = Object.freeze({
  TOTAL_SEATS: 47,
  MIN_SEAT_NUMBER: 1,
  MAX_SEAT_NUMBER: 47,
  MAX_SLOTS_PER_SHOW: 5,
  MAX_IMAGE_BASE64_CHARS: 700 * 1024,
});

const SHOW_STATUS = Object.freeze({
  ACTIVE: "active",
  CANCELLED: "cancelled",
  COMPLETED: "completed",
});

const SLOT_STATUS = Object.freeze({
  AVAILABLE: "available",
  FULL: "full",
  CANCELLED: "cancelled",
});

const BOOKING_STATUS = Object.freeze({
  CONFIRMED: "confirmed",
  CANCELLED: "cancelled",
});

const NOTIFICATION_TYPES = Object.freeze({
  BOOKING_CREATED: "booking_created",
  BOOKING_CANCELLED: "booking_cancelled",
});

const PLATFORMS = Object.freeze({
  ANDROID: "android",
  IOS: "ios",
});

function result(valid, error = null) {
  return { valid, error };
}

function isText(value) {
  return typeof value === "string" && value.trim().length > 0;
}

function isDateValue(value) {
  return value instanceof Date ||
    (value && typeof value.toDate === "function");
}

function validateSeats(seats) {
  if (!Array.isArray(seats) || seats.length === 0) {
    return result(false, "Seats must be a non-empty array.");
  }

  if (seats.length > LIMITS.TOTAL_SEATS) {
    return result(false, "Cannot book more than 47 seats.");
  }

  if (!seats.every(seat =>
    Number.isInteger(seat) &&
    seat >= LIMITS.MIN_SEAT_NUMBER &&
    seat <= LIMITS.MAX_SEAT_NUMBER
  )) {
    return result(false, "Seat numbers must be between 1 and 47.");
  }

  if (new Set(seats).size !== seats.length) {
    return result(false, "Duplicate seats are not allowed.");
  }

  return result(true);
}

function validateShow(show, slotCount) {
  if (!show || typeof show !== "object") {
    return result(false, "Invalid show data.");
  }

  if (!isText(show.title)) {
    return result(false, "Show title is required.");
  }

  if (!isText(show.description)) {
    return result(false, "Show description is required.");
  }

  if (typeof show.imageBase64 !== "string") {
    return result(false, "imageBase64 must be a string.");
  }

  if (show.imageBase64.length > LIMITS.MAX_IMAGE_BASE64_CHARS) {
    return result(false, "imageBase64 must be at most 700 KB.");
  }

  if (!isDateValue(show.showDate)) {
    return result(false, "Valid showDate is required.");
  }

  if (!isDateValue(show.createdAt)) {
    return result(false, "Valid createdAt is required.");
  }

  if (!isText(show.titleLowercase)) {
    return result(false, "titleLowercase is required.");
  }

  if (show.titleLowercase !== show.title.trim().toLowerCase()) {
    return result(false, "titleLowercase must match the normalized title.");
  }

  if (!Object.values(SHOW_STATUS).includes(show.status)) {
    return result(false, "Invalid show status.");
  }

  if (
    slotCount !== undefined &&
    (!Number.isInteger(slotCount) ||
      slotCount < 1 ||
      slotCount > LIMITS.MAX_SLOTS_PER_SHOW)
  ) {
    return result(false, "A show must have 1 to 5 slots.");
  }

  return result(true);
}

function validateSlot(slot) {
  if (!slot || typeof slot !== "object") {
    return result(false, "Invalid slot data.");
  }

  if (!isText(slot.label)) {
    return result(false, "Slot label is required.");
  }

  if (!isDateValue(slot.startAt)) {
    return result(false, "Valid startAt is required.");
  }

  if (slot.totalSeats !== LIMITS.TOTAL_SEATS) {
    return result(false, "Each slot must have 47 seats.");
  }

  if (!Array.isArray(slot.bookedSeats)) {
    return result(false, "bookedSeats must be an array.");
  }

  if (slot.bookedSeats.length > 0) {
    const seatsResult = validateSeats(slot.bookedSeats);
    if (!seatsResult.valid) return seatsResult;
  }

  if (slot.totalBooked !== slot.bookedSeats.length) {
    return result(false, "totalBooked must equal bookedSeats.length.");
  }

  if (!Object.values(SLOT_STATUS).includes(slot.status)) {
    return result(false, "Invalid slot status.");
  }

  if (
    slot.status !== SLOT_STATUS.CANCELLED &&
    slot.status !== (
      slot.totalBooked === LIMITS.TOTAL_SEATS
        ? SLOT_STATUS.FULL
        : SLOT_STATUS.AVAILABLE
    )
  ) {
    return result(false, "Slot status does not match its occupancy.");
  }

  return result(true);
}

function validateBooking(booking) {
  if (!booking || typeof booking !== "object") {
    return result(false, "Invalid booking data.");
  }

  for (const field of ["userId", "showId", "slotId"]) {
    if (!isText(booking[field])) {
      return result(false, `${field} is required.`);
    }
  }

  const seatsResult = validateSeats(booking.seats);
  if (!seatsResult.valid) return seatsResult;

  if (booking.seatCount !== booking.seats.length) {
    return result(false, "seatCount must equal seats.length.");
  }

  if (!Object.values(BOOKING_STATUS).includes(booking.status)) {
    return result(false, "Invalid booking status.");
  }

  return result(true);
}

function validateUser(user) {
  if (!user || typeof user !== "object") {
    return result(false, "Invalid user data.");
  }

  if (!isText(user.uid)) return result(false, "uid is required.");
  if (!isText(user.name)) return result(false, "name is required.");
  if (!isText(user.email) || !user.email.includes("@")) {
    return result(false, "Valid email is required.");
  }

  return result(true);
}

function validateNotification(notification) {
  if (!notification || typeof notification !== "object") {
    return result(false, "Invalid notification data.");
  }

  if (!Object.values(NOTIFICATION_TYPES).includes(notification.type)) {
    return result(false, "Invalid notification type.");
  }

  if (!isText(notification.title) || !isText(notification.body)) {
    return result(false, "Notification title and body are required.");
  }

  if (!isText(notification.showId) || !isText(notification.slotId)) {
    return result(false, "showId and slotId are required.");
  }

  if (
    !Number.isInteger(notification.totalBooked) ||
    notification.totalBooked < 0 ||
    notification.totalBooked > LIMITS.TOTAL_SEATS
  ) {
    return result(false, "Invalid totalBooked.");
  }

  if (typeof notification.isRead !== "boolean") {
    return result(false, "isRead must be boolean.");
  }

  return result(true);
}

function validateVendorDevice(device) {
  if (!device || typeof device !== "object") {
    return result(false, "Invalid vendor device data.");
  }

  if (!isText(device.fcmToken)) {
    return result(false, "FCM token is required.");
  }

  if (!Object.values(PLATFORMS).includes(device.platform)) {
    return result(false, "Invalid device platform.");
  }

  if (typeof device.enabled !== "boolean") {
    return result(false, "enabled must be boolean.");
  }

  return result(true);
}

module.exports = {
  COLLECTIONS,
  SUBCOLLECTIONS,
  LIMITS,
  SHOW_STATUS,
  SLOT_STATUS,
  BOOKING_STATUS,
  NOTIFICATION_TYPES,
  PLATFORMS,
  validateSeats,
  validateShow,
  validateSlot,
  validateBooking,
  validateUser,
  validateNotification,
  validateVendorDevice,
};

