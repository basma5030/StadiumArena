// Shared Admin SDK bootstrap for maintenance scripts.
// Safe by default: scripts target the local Firestore Emulator. Add --live
// explicitly to use Application Default Credentials against Firebase Live.
const { applicationDefault, getApps, initializeApp } = require("firebase-admin/app");
const { FieldValue, getFirestore } = require("firebase-admin/firestore");

const projectId = process.env.GCLOUD_PROJECT || "stadium-arena-2026";
const useLive = process.argv.includes("--live");

if (!useLive) {
  process.env.FIRESTORE_EMULATOR_HOST ||= "127.0.0.1:8085";
}

const options = { projectId };
if (useLive) options.credential = applicationDefault();

const app = getApps()[0] || initializeApp(options);

module.exports = {
  db: getFirestore(app),
  FieldValue,
  projectId,
  useLive,
};
