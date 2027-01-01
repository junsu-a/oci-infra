# Client Setup (macOS & Android)

Configure Obsidian **Self-hosted LiveSync (1.0 UI)** on MacBook and Android with **End-to-End Encryption (E2EE)** and **event-based sync only** (protects Android battery).

> **Safety tip**: Test first with a **throwaway vault** before connecting your real vault, and run `make backup` beforehand.

## 1. Tailscale Setup

1. Install **Tailscale** on both **MacBook** and **Android** and sign in to your tailnet (`<your-tailnet>.ts.net`).
2. Confirm `obsidian-sync` appears online in the Tailscale app on both devices.
3. On **Android**, set Tailscale battery usage to **Unrestricted** if Android pauses the VPN before Obsidian opens.

## 2. Install Self-hosted LiveSync Plugin

On both **MacBook** and **Android**:

1. Open Obsidian → **Settings → Community plugins → Turn on community plugins** (if off).
2. **Browse** → search **Self-hosted LiveSync** (by `vrtmrz`) → **Install** → **Enable**.

## 3. Configure MacBook First (Primary Device — 1.0 Onboarding Wizard)

A fresh install opens on **🧙‍♂️ Quick Setup** rather than showing raw CouchDB fields directly:

1. Open **Settings → Self-hosted LiveSync**, and under **🧙‍♂️ Quick Setup** click **Rerun Onboarding Wizard** *(or **Manual setup** if shown)*.
2. Select **`I am setting this up for the first time`** → confirm setting up a new synchronization.
3. On **Connection Method**, select **`Configure a remote manually`** → **`Proceed with manual configuration`**.
4. On **End-to-End Encryption**:
   - Enable **`End-to-End Encryption`** and enter a strong Vault encryption passphrase (save it in your password manager — separate from any Setup URI passphrase!).
   - Enable **`Obfuscate Properties`** (encrypts file paths/metadata in CouchDB).
5. On **Choose a synchronisation remote**, select **`CouchDB`** → **`Continue to CouchDB setup`**.
6. Enter your CouchDB connection details:
   - **URL / URI**: `https://obsidian-sync.<your-tailnet>.ts.net`
   - **Username**: `obsidian_admin` (value of `COUCHDB_USER` in `.env`)
   - **Password**: run `make couchdb-password` in the repo root (fetches from OCI Vault)
   - **Database name**: `obsidian`
7. Click **`Create or connect to database and continue`** → **`Restart and Initialise Server`** → **`I Understand, Overwrite Server`**.
8. If **`No Synchronisation Settings Found`** appears on the new database, choose **`Use this device's settings`**.

*(To view or edit CouchDB connection details later, open **🔄 Synchronisation → Remote Configuration**.)*

## 4. Set Event-Based Sync Only (Battery Friendly)

After Obsidian restarts:

1. Open **Settings → Self-hosted LiveSync → 🔄 Synchronisation → Sync Settings → Synchronization Method**.
2. Set **Sync Mode** to **`On events`** (leave continuous `LiveSync` and `Periodic Sync` **OFF**).
3. Enable:
   - **Sync on Start**: **ON**
   - **Sync on File Open**: **ON**
   - **Sync on Save**: **ON**
   - **Sync on Editor Save** (if present): **ON**

## 5. Add Android via Setup URI

1. On **MacBook**: open **Settings → Self-hosted LiveSync → 📲 Set up other devices → Copy settings as a new Setup URI** *(or Command Palette → `Self-hosted LiveSync: Copy settings as a new Setup URI`)*.
   - Enter a temporary **Setup URI passphrase** (different from your Vault E2EE passphrase).
   - Send the URI and passphrase separately over a private channel (e.g., AirDrop / QR / LocalSend).
2. On **Android**: open a **fresh empty vault** with LiveSync installed → open onboarding → **`Connect with Setup URI`** → paste the URI + temporary passphrase → choose **`🔗 Join this device`**.
3. Wait for the initial fetch to finish, then confirm in **🔄 Synchronisation → Sync Settings → Synchronization Method** that **Sync Mode** is **`On events`** (fetch leaves automatic sync paused until enabled) with **Sync on Start / File Open / Save** ON.

## 6. Post-Setup Verification Checklist

- [ ] Create a note on MacBook → save → confirm it uploads to CouchDB.
- [ ] Open Android → confirm the note arrives on start / file open.
- [ ] Edit the note on Android → save → reopen on MacBook → confirm the update arrives.
- [ ] Disconnect Tailscale on Android → confirm sync fails cleanly (cannot reach CouchDB publicly).
