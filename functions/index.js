// Notification delivery is owned by the separately hosted OAuth 2.0 backend.
// Deploying this Functions package intentionally exports no notification
// triggers, preventing duplicate Vendor pushes. Customer notification delivery has been removed.
// Existing deployed triggers must be removed with a Functions deployment.
const { initializeApp } = require("firebase-admin/app");
const { setGlobalOptions } = require("firebase-functions/v2");

initializeApp();
setGlobalOptions({ region: "europe-west1", maxInstances: 10 });
