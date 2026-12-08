const COLLECTIONS = Object.freeze({
  SHOWS: "shows",
  USERS: "users",
  BOOKINGS: "bookings",
  VENDOR_NOTIFICATION_EVENTS: "vendorNotificationEvents",
});

const SUBCOLLECTIONS = Object.freeze({
  SLOTS: "slots",
  CUSTOMER_DEVICES: "devices",
  CUSTOMER_NOTIFICATIONS: "notifications",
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

const BOOKING_STATUS = Object.freeze({ CONFIRMED: "confirmed" });

const NOTIFICATION_TYPES = Object.freeze({
  SHOW_UPDATED: "show_updated",
  SHOW_CANCELLED: "show_cancelled",
  SHOW_DELETED: "show_deleted",
});

const PLATFORMS = Object.freeze({ ANDROID: "android", IOS: "ios" });

function result(valid, error = null) {
  return { valid, error };
}

function isText(value) {
  return typeof value === "string" && value.trim().length > 0;
}

function isDateValue(value) {
  return value instanceof Date || (value && typeof value.toDate === "function");
}

function validateSeats(seats) {
  if (!Array.isArray(seats) || seats.length === 0) {
    return result(false, "Seats must be a non-empty array.");
  }
  if (seats.length > LIMITS.TOTAL_SEATS) {
    return result(false, "Cannot book more than 47 seats.");
  }
  if (!seats.every((seat) => Number.isInteger(seat) &&
      seat >= LIMITS.MIN_SEAT_NUMBER && seat <= LIMITS.MAX_SEAT_NUMBER)) {
    return result(false, "Seat numbers must be between 1 and 47.");
  }
  if (new Set(seats).size !== seats.length) {
    return result(false, "Duplicate seats are not allowed.");
  }
  return result(true);
}

function validateShow(show, slotCount) {
  if (!show || typeof show !== "object") return result(false, "Invalid show data.");
  if (!isText(show.title) || show.title.trim().length > 100) {
    return result(false, "Show title must contain 1 to 100 characters.");
  }
  if (!isText(show.description) || show.description.trim().length > 2000) {
    return result(false, "Show description must contain 1 to 2000 characters.");
  }
  if (typeof show.imageBase64 !== "string" ||
      show.imageBase64.length > LIMITS.MAX_IMAGE_BASE64_CHARS) {
    return result(false, "imageBase64 must be a string of at most 700 KB.");
  }
  if (!isDateValue(show.showDate)) return result(false, "Valid showDate is required.");
  if (!isDateValue(show.createdAt)) return result(false, "Valid createdAt is required.");
  if (!isText(show.titleLowercase) ||
      show.titleLowercase !== show.title.trim().toLowerCase()) {
    return result(false, "titleLowercase must match the normalized title.");
  }
  if (!Object.values(SHOW_STATUS).includes(show.status)) {
    return result(false, "Invalid show status.");
  }
  if (slotCount !== undefined && (!Number.isInteger(slotCount) ||
      slotCount < 0 || slotCount > LIMITS.MAX_SLOTS_PER_SHOW)) {
    return result(false, "A show must have 0 to 5 slots.");
  }
  return result(true);
}

function validateSlot(slot) {
  if (!slot || typeof slot !== "object") return result(false, "Invalid slot data.");
  if (!isText(slot.label) || slot.label.trim().length > 60) {
    return result(false, "Slot label must contain 1 to 60 characters.");
  }
  if (!isDateValue(slot.startAt)) return result(false, "Valid startAt is required.");
  if (slot.totalSeats !== LIMITS.TOTAL_SEATS) return result(false, "Each slot must have 47 seats.");
  if (!Array.isArray(slot.bookedSeats)) return result(false, "bookedSeats must be an array.");
  if (slot.bookedSeats.length > 0) {
    const seats = validateSeats(slot.bookedSeats);
    if (!seats.valid) return seats;
  }
  if (slot.totalBooked !== slot.bookedSeats.length) {
    return result(false, "totalBooked must equal bookedSeats.length.");
  }
  if (!Object.values(SLOT_STATUS).includes(slot.status)) return result(false, "Invalid slot status.");
  if (slot.status !== SLOT_STATUS.CANCELLED &&
      slot.status !== (slot.totalBooked === 47 ? SLOT_STATUS.FULL : SLOT_STATUS.AVAILABLE)) {
    return result(false, "Slot status does not match its occupancy.");
  }
  return result(true);
}

function validateBooking(booking) {
  if (!booking || typeof booking !== "object") return result(false, "Invalid booking data.");
  for (const field of ["userId", "showId", "slotId"]) {
    if (!isText(booking[field])) return result(false, `${field} is required.`);
  }
  const seats = validateSeats(booking.seats);
  if (!seats.valid) return seats;
  if (booking.seatCount !== booking.seats.length) return result(false, "seatCount must equal seats.length.");
  if (booking.status !== BOOKING_STATUS.CONFIRMED) return result(false, "Invalid booking status.");
  if (!isDateValue(booking.createdAt)) return result(false, "Valid createdAt is required.");
  return result(true);
}

function validateUser(user) {
  if (!user || typeof user !== "object") return result(false, "Invalid user data.");
  if (!isText(user.uid)) return result(false, "uid is required.");
  if (!isText(user.name)) return result(false, "name is required.");
  if (!isText(user.email) || user.email !== user.email.trim().toLowerCase() ||
      !user.email.includes("@")) {
    return result(false, "A normalized lowercase email is required.");
  }
  if (!isDateValue(user.createdAt) || !isDateValue(user.updatedAt)) {
    return result(false, "Valid createdAt and updatedAt timestamps are required.");
  }
  return result(true);
}

function validateCustomerNotification(notification) {
  if (!notification || typeof notification !== "object") {
    return result(false, "Invalid customer notification data.");
  }
  if (!Object.values(NOTIFICATION_TYPES).includes(notification.type)) {
    return result(false, "Invalid customer notification type.");
  }
  if (!isText(notification.title) || !isText(notification.body) ||
      !isText(notification.showId) || !isText(notification.route)) {
    return result(false, "Notification title, body, showId and route are required.");
  }
  if (!isDateValue(notification.createdAt)) {
    return result(false, "Valid createdAt is required.");
  }
  if (typeof notification.isRead !== "boolean") {
    return result(false, "isRead must be boolean.");
  }
  if (!["pending", "sent", "no_devices"].includes(notification.deliveryStatus)) {
    return result(false, "Invalid notification deliveryStatus.");
  }
  return result(true);
}

function validateCustomerDevice(device) {
  if (!device || typeof device !== "object") return result(false, "Invalid customer device data.");
  if (typeof device.token !== "string" || device.token.length <= 20) {
    return result(false, "FCM token must contain more than 20 characters.");
  }
  if (!Object.values(PLATFORMS).includes(device.platform)) {
    return result(false, "Invalid device platform.");
  }
  if (!isDateValue(device.updatedAt)) return result(false, "Valid updatedAt is required.");
  return result(true);
}

module.exports = {
  COLLECTIONS, SUBCOLLECTIONS, LIMITS, SHOW_STATUS, SLOT_STATUS,
  BOOKING_STATUS, NOTIFICATION_TYPES, PLATFORMS, validateSeats,
  validateShow, validateSlot, validateBooking, validateUser,
  validateCustomerNotification, validateCustomerDevice,
};
