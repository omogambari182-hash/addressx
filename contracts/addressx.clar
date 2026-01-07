;; AddressX - Blockchain Digital Address System
;; A simple, verifiable, on-chain address registry without cross-contract calls or traits.
;; Each principal can maintain a single canonical address record and optionally verify it
;; via a commit-reveal scheme.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants (errors, limits)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-NOT-REGISTERED u100)
(define-constant ERR-ALREADY-REGISTERED u101)
(define-constant ERR-NOT-OWNER u102)
(define-constant ERR-INVALID-INPUT u103)
(define-constant ERR-ALREADY-VERIFIED u104)
(define-constant ERR-NO-COMMIT u105)
(define-constant ERR-NOT-PENDING u106)

(define-constant MAX-LABEL  u32)
(define-constant MAX-LINE   u64)
(define-constant MAX-CITY   u48)
(define-constant MAX-REGION u48)
(define-constant MAX-POSTAL u16)
(define-constant CC-LEN     u2)   ;; 2-letter country code
(define-constant MAX-GEOHASH u16)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Vars
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-data-var next-id uint u1)
(define-data-var total-registered uint u0)
(define-data-var total-verified uint u0)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Maps
;; Keyed by principal; each principal can have at most one primary record
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-map addresses
  principal
  {
    id: uint,
    label: (string-utf8 32),
    line1: (string-utf8 64),
    line2: (optional (string-utf8 64)),
    city: (string-utf8 48),
    region: (string-utf8 48),
    postal: (string-utf8 16),
    country: (string-ascii 2),
    geohash: (optional (string-ascii 16)),
    lat: (optional int),
    lon: (optional int),
    verified: bool,
    verified-at: (optional uint),
    commit: (optional (buff 32)),
    proof-hash: (optional (buff 32)),
    created-at: uint,
    updated-at: uint
  }
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Private Helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Fallback timestamp (environment may not expose block-height); use u0 placeholder
(define-private (now) (ok u0))

;; Validate required fields length (> 0) and max-length naturally enforced by types
(define-private (valid-required (s32 (string-utf8 32)))
  (> (len s32) u0)
)

(define-private (valid-required-64 (s64 (string-utf8 64)))
  (> (len s64) u0)
)

(define-private (valid-required-48 (s48 (string-utf8 48)))
  (> (len s48) u0)
)

(define-private (country-ok (cc (string-ascii 2)))
  (is-eq (len cc) CC-LEN)
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public Functions - CRUD
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (register-address
    (label (string-utf8 32))
    (line1 (string-utf8 64))
    (line2 (optional (string-utf8 64)))
    (city (string-utf8 48))
    (region (string-utf8 48))
    (postal (string-utf8 16))
    (country (string-ascii 2))
    (geohash (optional (string-ascii 16)))
    (lat (optional int))
    (lon (optional int))
  )
  (if (and (valid-required label)
           (valid-required-64 line1)
           (valid-required-48 city)
           (valid-required-48 region)
           (country-ok country))
      (let
        (
          (nid (var-get next-id))
          (bh (unwrap-panic (now)))
        )
        (if (map-insert addresses tx-sender {
              id: nid,
              label: label,
              line1: line1,
              line2: line2,
              city: city,
              region: region,
              postal: postal,
              country: country,
              geohash: geohash,
              lat: lat,
              lon: lon,
              verified: false,
              verified-at: none,
              commit: none,
              proof-hash: none,
              created-at: bh,
              updated-at: bh
            })
            (begin
              (var-set next-id (+ nid u1))
              (var-set total-registered (+ (var-get total-registered) u1))
              (ok nid)
            )
            (err ERR-ALREADY-REGISTERED)
        )
      )
      (err ERR-INVALID-INPUT)
  )
)

(define-public (update-address
    (label (string-utf8 32))
    (line1 (string-utf8 64))
    (line2 (optional (string-utf8 64)))
    (city (string-utf8 48))
    (region (string-utf8 48))
    (postal (string-utf8 16))
    (country (string-ascii 2))
    (geohash (optional (string-ascii 16)))
    (lat (optional int))
    (lon (optional int))
  )
  (if (and (valid-required label)
           (valid-required-64 line1)
           (valid-required-48 city)
           (valid-required-48 region)
           (country-ok country))
      (match (map-get? addresses tx-sender)
        record
        (let
          (
            (bh (unwrap-panic (now)))
            (was-verified (get verified record))
          )
          (begin
            (map-set addresses tx-sender {
              id: (get id record),
              label: label,
              line1: line1,
              line2: line2,
              city: city,
              region: region,
              postal: postal,
              country: country,
              geohash: geohash,
              lat: lat,
              lon: lon,
              verified: was-verified,
              verified-at: (get verified-at record),
              commit: (get commit record),
              proof-hash: (get proof-hash record),
              created-at: (get created-at record),
              updated-at: bh
            })
            (ok true)
          )
        )
        (err ERR-NOT-REGISTERED)
      )
      (err ERR-INVALID-INPUT)
  )
)

(define-public (remove-address)
  (match (map-get? addresses tx-sender)
    record
    (begin
      (map-delete addresses tx-sender)
      (if (get verified record)
          (begin
            (var-set total-verified (if (> (var-get total-verified) u0)
                                         (- (var-get total-verified) u1)
                                         u0))
            true)
          true)
      (ok true)
    )
    (err ERR-NOT-REGISTERED)
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Public Functions - Verification (Commit-Reveal)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (begin-verification (commit (buff 32)))
  (match (map-get? addresses tx-sender)
    record
    (if (get verified record)
        (err ERR-ALREADY-VERIFIED)
        (let ((bh (unwrap-panic (now))))
          (begin
            (map-set addresses tx-sender {
              id: (get id record),
              label: (get label record),
              line1: (get line1 record),
              line2: (get line2 record),
              city: (get city record),
              region: (get region record),
              postal: (get postal record),
              country: (get country record),
              geohash: (get geohash record),
              lat: (get lat record),
              lon: (get lon record),
              verified: false,
              verified-at: none,
              commit: (some commit),
              proof-hash: none,
              created-at: (get created-at record),
              updated-at: bh
            })
            (ok true)
          )
        )
    )
    (err ERR-NOT-REGISTERED)
  )
)

(define-public (reveal-and-verify (preimage (buff 128)))
  (match (map-get? addresses tx-sender)
    record
    (let (
          (maybe-commit (get commit record))
         )
      (if (is-none maybe-commit)
          (err ERR-NO-COMMIT)
          (let (
                (c (unwrap-panic maybe-commit))
                (calc (sha256 preimage))
              )
            (if (is-eq c calc)
                (let ((bh (unwrap-panic (now))))
                  (begin
                    (map-set addresses tx-sender {
                      id: (get id record),
                      label: (get label record),
                      line1: (get line1 record),
                      line2: (get line2 record),
                      city: (get city record),
                      region: (get region record),
                      postal: (get postal record),
                      country: (get country record),
                      geohash: (get geohash record),
                      lat: (get lat record),
                      lon: (get lon record),
                      verified: true,
                      verified-at: (some bh),
                      commit: none,
                      proof-hash: (some calc),
                      created-at: (get created-at record),
                      updated-at: bh
                    })
                    (if (not (get verified record))
                        (begin (var-set total-verified (+ (var-get total-verified) u1)) true)
                        true)
                    (ok true)
                  )
                )
                (err ERR-NOT-PENDING)
            )
          )
      )
    )
    (err ERR-NOT-REGISTERED)
  )
)

(define-public (revoke-verification)
  (match (map-get? addresses tx-sender)
    record
    (let ((bh (unwrap-panic (now))))
      (begin
        (map-set addresses tx-sender {
          id: (get id record),
          label: (get label record),
          line1: (get line1 record),
          line2: (get line2 record),
          city: (get city record),
          region: (get region record),
          postal: (get postal record),
          country: (get country record),
          geohash: (get geohash record),
          lat: (get lat record),
          lon: (get lon record),
          verified: false,
          verified-at: none,
          commit: none,
          proof-hash: none,
          created-at: (get created-at record),
          updated-at: bh
        })
        (if (get verified record)
            (begin
              (var-set total-verified (if (> (var-get total-verified) u0)
                                           (- (var-get total-verified) u1)
                                           u0))
              true)
            true)
        (ok true)
      )
    )
    (err ERR-NOT-REGISTERED)
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Read-Only Functions
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-address (who principal))
  (map-get? addresses who)
)

(define-read-only (has-address (who principal))
  (if (is-none (map-get? addresses who)) false true)
)

(define-read-only (is-verified (who principal))
  (match (map-get? addresses who)
    record (get verified record)
    false
  )
)

(define-read-only (get-commit (who principal))
  (match (map-get? addresses who)
    record (get commit record)
    none
  )
)

(define-read-only (get-stats)
  { next-id: (var-get next-id)
    , total-registered: (var-get total-registered)
    , total-verified: (var-get total-verified)
  }
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Notes
;; - All inputs are validated for basic presence and shape via types and length checks.
;; - Coordinates are stored as optional signed integers.
;; - No cross-contract calls or trait usages.
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
