AddressX is a simple, verifiable, on-chain address registry built in Clarity. Each principal can register a canonical address record and optionally complete a commit–reveal verification to mark the record as “verified.” The contract avoids cross-contract calls and traits, focusing purely on core registry and verification logic.

## Key Features
- One primary address record per principal
- Clean data model with typed fields (label, lines, city, region, postal, country, geohash, coordinates)
- Commit–reveal verification flow (begin with a hash commit, later reveal the preimage to verify)
- Non-destructive updates with timestamps and counters
- Read-only helpers to inspect state

## Data Model
- Map: `addresses` keyed by `principal`
- Value fields:
  - `id: uint` — sequential id for each registered principal
  - Core fields: `label`, `line1`, `line2?`, `city`, `region`, `postal`, `country`, `geohash?`, `lat?`, `lon?`
  - Verification: `verified: bool`, `verified-at? : uint`, `commit? : (buff 32)`, `proof-hash? : (buff 32)`
  - Bookkeeping: `created-at: uint`, `updated-at: uint`
- Vars:
  - `next-id: uint` — global incremental id counter
  - `total-registered: uint` — total ever registered
  - `total-verified: uint` — current number verified

## Verification (Commit–Reveal)
1. User calls `begin-verification(commit)` with a 32-byte hash (e.g., `sha256(preimage)`).
2. Later, user calls `reveal-and-verify(preimage)`. The contract checks `sha256(preimage) == commit` and, if so, marks the record verified, sets timestamps and proof hash.
3. A user can `revoke-verification()` at any time, which clears verified state.

## Core Public Functions
- `register-address(...)` — create a new record for `tx-sender`
- `update-address(...)` — update the record for `tx-sender`
- `remove-address()` — delete the record for `tx-sender`
- `begin-verification(commit)` — start verification with a commit hash
- `reveal-and-verify(preimage)` — complete verification by revealing the preimage
- `revoke-verification()` — unverify your record

## Read-Only Functions
- `get-address(who)` — returns the full record if present
- `has-address(who)` — boolean presence check
- `is-verified(who)` — boolean verification check
- `get-stats()` — returns stats and next id

## Error Codes
- `ERR-NOT-REGISTERED`, `ERR-ALREADY-REGISTERED`, `ERR-NOT-OWNER`, `ERR-INVALID-INPUT`, `ERR-ALREADY-VERIFIED`, `ERR-NO-COMMIT`, `ERR-NOT-PENDING`

## Development
- Create a new contract scaffold: `clarinet contract new addressx`
- Type-check / lint Clarity contracts: `clarinet check`

## Running Locally
1. Install Clarinet (see Hiro docs).
2. In this project directory:
   - `clarinet check` to verify syntax and types.
   - Use the Clarinet console or tests to call contract functions.

## Notes
- No cross-contract calls or traits are used.
- Inputs are validated for basic string lengths and required fields.
- Coordinates use integers (scaled if desired by off-chain tooling).
