# Firebase deployment on the Spark plan

The repository contains Cloud Functions source in `functions/`, and
`firebase.json` intentionally keeps its Functions configuration for future
emulator/deployment work. **Do not run bare `firebase deploy` on the current
Spark project**: it selects every configured deployable target, including
Cloud Functions, which are not deployed and require a billing upgrade.

The supported Spark-safe deployment is limited to Firestore Rules and indexes:

```powershell
firebase deploy --only firestore:rules,firestore:indexes --project stadium-arena-2026
```

Or run the repository helper from any PowerShell working directory:

```powershell
.\scripts\deploy-firestore-spark.ps1
```

This helper deliberately passes `--only firestore:rules,firestore:indexes`.
It never deploys Functions, Storage, Hosting, or other Firebase services.

Cloud Functions remain source-only until the project owner explicitly changes
the billing decision and approves a separate deployment. Do not enable Blaze
or billing as part of ordinary development.
