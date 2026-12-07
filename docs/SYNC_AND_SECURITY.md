# Sync & Security Architecture

## Overview

Arabinda Money implements optional end-to-end encrypted cloud sync and backup using a credential-free folder-based backend. The system is designed with privacy-first principles: the app works fully offline by default, and no data ever leaves the device without explicit user consent.

---

## Encryption Model

### Key Hierarchy

```
┌─────────────────────────────────────────────────────────────┐
│                    User Passphrase (min 8 chars)            │
│                         │                                    │
│                         ▼                                    │
│  Argon2id KDF (memory=64MB, iterations=3, parallelism=4)   │
│  Salt: 32 bytes random per vault                            │
│                         │                                    │
│                         ▼                                    │
│           Key Encryption Key (KEK) - 256 bits               │
│                         │                                    │
│          ┌────────────────┴────────────────┐                │
│          ▼                                  ▼                │
│  ┌───────────────┐                 ┌───────────────┐       │
│  │ Passphrase    │                 │ Recovery      │       │
│  │ Slot          │                 │ Phrase Slot   │       │
│  │ (AES-GCM)     │                 │ (AES-GCM)     │       │
│  └───────┬───────┘                 └───────┬───────┘       │
│          │                                 │                │
│          └────────────────┬────────────────┘                │
│                           ▼                                  │
│              Data Encryption Key (DEK) - 256 bits          │
│                           │                                  │
│                           ▼                                  │
│              ┌───────────────────────────┐                  │
│              │   AES-256-GCM per blob    │                  │
│              │   AAD binds purpose       │                  │
│              └───────────────────────────┘                  │
└─────────────────────────────────────────────────────────────┘
```

### Key Derivation (Argon2id)

| Parameter | Value | Rationale |
|-----------|-------|-----------|
| Memory | 64 MB | High memory cost resists GPU/ASIC |
| Iterations | 3 | Time cost per verification |
| Parallelism | 4 | Uses 4 threads on modern phones |
| Hash Length | 32 bytes | 256-bit output for AES-256 |
| Salt | 32 bytes | Cryptographically random |

### Envelope Format (per slot)

```json
{
  "ciphertext": "base64(nonce || ciphertext || tag)",
  "nonce": "base64(12 bytes)",
  "salt": "base64(32 bytes)",
  "kdf": { "memory": 65536, "iterations": 3, "parallelism": 4, "hashLength": 32 }
}
```

### Recovery Phrase

- 24 words from a fixed 256-word English list (192 bits of entropy)
- Derives the same DEK via Argon2id with a fixed salt (`"arabinda-sync-recovery-v1"`)
- No checksum word: incorrect phrase fails AES-GCM authentication
- Generated once at vault creation; never shown again

### Android Keystore Integration

- DEK cached in Android Keystore (hardware-backed when available)
- Allows unlock with biometric/PIN after initial passphrase entry
- Cache cleared on app uninstall or explicit logout
- Vault JSON still validated on each unlock

---

## Data Model

### Sync Records (`sync_records`)

| Column | Type | Description |
|--------|------|-------------|
| id | INTEGER PK | Local row ID |
| entity | TEXT | Table name (accounts, transactions, loans, assets, goals, profiles, categories) |
| local_id | INTEGER | Original table PK |
| uuid | TEXT UUIDv7 | Global identifier |
| version | INTEGER | Monotonic version per UUID |
| updated_at_us | INTEGER | Microseconds since epoch |
| hash | TEXT | SHA-256 of canonical JSON payload |
| deleted | INTEGER | 0/1 tombstone |
| synced_hash | TEXT | Hash last acknowledged by server |

### Outbox (`sync_outbox`)

| Column | Type | Description |
|--------|------|-------------|
| id | INTEGER PK | Auto-increment |
| entity | TEXT | Table name |
| uuid | TEXT UUIDv7 | Global identifier |
| version | INTEGER | Version being pushed |
| updated_at_us | INTEGER | Timestamp |
| payload_json | TEXT | Encrypted canonical JSON |
| deleted | INTEGER | 0/1 |
| retry_count | INTEGER | Backoff attempts |
| next_retry_at | INTEGER | Scheduled retry (ms epoch) |
| error | TEXT | Last error message |

### Key-Value (`sync_kv`)

| Column | Type | Description |
|--------|------|-------------|
| key | TEXT PK | e.g., `pull_cursor:accounts` |
| value | TEXT | Cursor/token value |

### Conflicts (`sync_conflicts`)

| Column | Type | Description |
|--------|------|-------------|
| id | INTEGER PK | Auto-increment |
| entity | TEXT | Table name |
| uuid | TEXT UUIDv7 | Conflicting UUID |
| local_version | INTEGER | Local version |
| local_payload | TEXT | Local encrypted payload |
| remote_version | INTEGER | Remote version |
| remote_payload | TEXT | Remote encrypted payload |
| resolved_version | INTEGER | User-chosen resolution |
| resolved_payload | TEXT | User-chosen payload |
| created_at | INTEGER | Timestamp |
| resolved_at | INTEGER | Resolution timestamp |

### Devices (`sync_devices`)

| Column | Type | Description |
|--------|------|-------------|
| device_id | TEXT PK | UUIDv7 |
| name | TEXT | User-friendly name |
| public_key | TEXT | Reserved for future E2EE key exchange |
| last_seen | INTEGER | Last sync timestamp |
| revoked | INTEGER | 0/1 |
| is_current | INTEGER | 0/1 (this device) |

### Snapshots (`sync_snapshots`)

| Column | Type | Description |
|--------|------|-------------|
| id | TEXT PK | UUIDv7 |
| kind | TEXT | daily, weekly, monthly, manual |
| file_name | TEXT | Encrypted file name |
| created_at_ms | INTEGER | Timestamp |
| byte_size | INTEGER | File size |
| transaction_count | INTEGER | Total rows in snapshot |
| data_hash | TEXT | SHA-256 of decrypted DB |

---

## Sync Protocol

### Push (Outbox Drain)

1. Capture local changes → `sync_records` + enqueue in `sync_outbox`
2. Sort outbox by `next_retry_at` ASC, `updated_at_us` ASC
3. For each entry (batch of 50):
   - Encrypt payload with DEK (AAD: `arabinda-sync-v1/outbox/{entity}/{uuid}`)
   - Write to backend (`PUT blob/{uuid}-v{version}.enc`)
   - On success: update `synced_hash`, remove from outbox
   - On failure: exponential backoff (1m, 2m, 4m, 8m, 15m max)

### Pull (Remote → Local)

1. List remote blobs since `pull_cursor:{entity}`
2. For each blob:
   - Download and decrypt with DEK
   - Parse canonical JSON
   - LWW merge: compare `updated_at_us`
     - Remote newer → apply, update `synced_hash`
     - Local newer → keep local, push will overwrite
     - Equal & different hash → create `sync_conflicts` entry
   - Update `pull_cursor:{entity}` to latest blob name

### Conflict Resolution (LWW + Manual)

- Last-Writer-Wins by `updated_at_us` (microsecond precision from UUIDv7)
- Ties (same timestamp, different hash) → user resolves in UI
- Conflicts stored in `sync_conflicts` for manual review

---

## Snapshot Retention (Grandfather-Father-Son)

| Tier | Frequency | Retention | Trigger |
|------|-----------|-----------|---------|
| Daily | Every day | 7 most recent | Daily sync or manual |
| Weekly | Every Monday | 4 most recent | `weekday == Monday` |
| Monthly | 1st of month | 6 most recent | `day == 1` |
| Manual | User-initiated | Never auto-delete | User action |

**Algorithm**: `selectSnapshotsToDelete()` groups by kind, sorts by date descending, keeps N newest per tier. Manual snapshots excluded.

### Snapshot File Format

```
[4 bytes] Magic: "AMB1"
[12 bytes] Nonce
[32 bytes] Salt (for header key derivation)
[variable] Encrypted Header (AES-GCM)
  - kind: "daily" | "weekly" | "monthly" | "manual"
  - createdAt: ISO8601
  - aad: "arabinda-sync-v1/snapshot/{kind}/{id}"
  - schemaVersion: 15
  - formatVersion: 1
[variable] Encrypted Database (SQLite VACUUM INTO + AES-GCM)
[16 bytes] Tag
```

---

## Backend: Folder Sync

### Design

- **Credential-free**: Writes encrypted blobs to a user-selected folder
- Works with any sync provider: Google Drive, OneDrive, Dropbox, Syncthing, local folder
- No server component required

### Directory Structure

```
<user-folder>/
├── blobs/
│   ├── accounts-018e3d2f-...-v1.enc
│   ├── transactions-018e3d2f-...-v3.enc
│   └── ...
├── snapshots/
│   ├── daily-018e3d2f-....enc
│   ├── weekly-018e3d2f-....enc
│   └── monthly-018e3d2f-....enc
├── vault.json          # Encrypted vault (for new device setup)
└── manifest.json       # Blob index for fast listing
```

### API (SyncBackend Interface)

```dart
abstract class SyncBackend {
  Future<void> initialize();
  Future<void> writeBlob(String name, Uint8List data);
  Future<Uint8List?> readBlob(String name);
  Future<void> deleteBlob(String name);
  Future<List<String>> listBlobs({String? prefix});
  Future<void> writeJson(String name, Map<String, dynamic> json);
  Future<Map<String, dynamic>?> readJson(String name);
  Future<void> close();
}
```

---

## Multi-Device Management

### Device Registration

1. New device: user enters recovery phrase or scans QR code (vault JSON)
2. App derives DEK, unlocks vault
3. Registers device in `sync_devices` with `is_current = 1`
4. Full pull from backend

### Device Revocation

1. User selects device → "Revoke Access"
2. Sets `revoked = 1` in local `sync_devices`
3. Pushes revocation to backend
4. Other devices pull revocation → revoked device can no longer sync

### Passphrase Change (Re-wrap)

1. User enters current + new passphrase
2. App verifies current passphrase against passphrase slot
3. Re-wraps DEK with new passphrase (new salt, new KDF params)
4. Updates vault JSON
5. Pushes updated `vault.json` to backend
6. Other devices: on next unlock, detect vault version change → re-derive DEK

---

## DPDP Act 2023 Compliance

### Consent & Transparency

- Sync is **opt-in**: app works fully offline by default
- Clear explanation before first sync: what data, where stored, encryption model
- Privacy Policy link in sync setup screen

### User Rights

| Right | Implementation |
|-------|----------------|
| Access | Export all data (JSON + CSV) from Settings |
| Rectification | Edit any transaction/loan/asset locally |
| Erasure | "Delete Cloud Data" → wipes backend blobs, keeps local |
| Portability | Export + Import (JSON) |
| Restriction | Disable sync anytime (local-only mode) |
| Objection | No analytics/tracking; no profiling |

### Double-Confirm Deletion

1. "Delete Cloud Data" → modal: "This removes all encrypted backups from your synced folder. Local data is **not** affected. Continue?"
2. "Delete Account" → modal: "This permanently deletes your sync vault and all cloud data. You will need the recovery phrase to set up sync again. Type 'DELETE' to confirm."

### Data Minimization

- Only financial data + sync metadata synced
- No device IDs, no analytics, no telemetry
- No personal identifiers beyond what user enters

---

## Setup Flow

```
┌─────────────────────────────────────────────────────────────┐
│                    Sync Setup Screen                         │
├─────────────────────────────────────────────────────────────┤
│  1. Choose folder (FilePicker.pickDirectory)               │
│  2. Create passphrase (min 8 chars, strength meter)        │
│  3. Show 24-word recovery phrase (write down, confirm)     │
│  4. Test unlock with passphrase                             │
│  5. Optional: enable biometric unlock                       │
│  6. First sync (push local → folder)                        │
└─────────────────────────────────────────────────────────────┘
```

---

## Testing Checklist

### Unit Tests
- [x] Recovery phrase generation, normalization, validation
- [x] Vault create/unlock with passphrase and recovery phrase
- [x] Payload seal/open round-trip and tamper detection
- [x] Passphrase change preserves DEK
- [x] Snapshot retention selection (7/4/6 + manual protection)
- [x] Sync engine: device registration, capture, push, pull, LWW merge

### Integration Tests
- [x] Migration v14 → v15 creates all sync tables
- [x] Two-device sync via MemorySyncBackend
- [x] Outbox backoff and retry
- [x] Conflict creation on concurrent edits

### Phone Verification (per item)
- [ ] Fresh install → enable sync → add data → verify in folder
- [ ] Second device → recovery phrase → verify data appears
- [ ] Edit on device A → sync → verify on device B
- [ ] Edit on both devices → sync → verify conflict UI
- [ ] Change passphrase on A → unlock on B with new passphrase
- [ ] Revoke device B → verify it can no longer sync
- [ ] Create manual snapshot → verify retention keeps it
- [ ] Delete cloud data → verify local intact, folder empty
- [ ] Delete account → verify vault gone, recovery phrase works

---

## Release Notes (v1.3.0)

- Optional end-to-end encrypted sync & backup
- 24-word recovery phrase for disaster recovery
- Folder-based backend (Google Drive, OneDrive, local, Syncthing)
- Daily/weekly/monthly encrypted database snapshots (7/4/6 retention)
- Multi-device management with revocation
- Passphrase change with automatic re-wrap
- DPDP Act 2023 compliant: consent, export, double-confirm deletion
- Schema v15: sync_records, sync_outbox, sync_kv, sync_conflicts, sync_devices, sync_snapshots