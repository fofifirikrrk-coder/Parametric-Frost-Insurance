;; Payout Scheduler Contract
;; Calculates payouts per event severity and acreage
;; Automates claim processing when frost events are detected

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-unauthorized (err u301))
(define-constant err-claim-not-found (err u302))
(define-constant err-already-processed (err u303))
(define-constant err-policy-not-found (err u304))
(define-constant err-invalid-temperature (err u305))
(define-constant err-threshold-not-met (err u306))
(define-constant err-payout-failed (err u307))
(define-constant err-insufficient-funds (err u308))
(define-constant err-claim-exists (err u309))
(define-constant err-invalid-severity (err u310))

;; Severity multipliers (basis points: 10000 = 100%)
(define-constant severity-low u2500)     ;; 25% payout
(define-constant severity-medium u5000)  ;; 50% payout
(define-constant severity-high u7500)    ;; 75% payout
(define-constant severity-extreme u10000) ;; 100% payout

;; Data Variables
(define-data-var claim-count uint u0)
(define-data-var total-payouts uint u0)
(define-data-var processed-claims uint u0)

;; Claim Status
(define-constant status-pending u1)
(define-constant status-approved u2)
(define-constant status-paid u3)
(define-constant status-rejected u4)

;; Data Maps

;; Claims registry
(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    claimant: principal,
    frost-event-temp: int,
    event-timestamp: uint,
    severity-level: uint,
    payout-amount: uint,
    status: uint,
    created-at: uint,
    processed-at: uint
  }
)

;; Track claims by policy
(define-map policy-claims
  { policy-id: uint, index: uint }
  { claim-id: uint }
)

(define-map policy-claim-count
  { policy-id: uint }
  { count: uint }
)

;; Frost event records
(define-map frost-events
  { station-id: uint, timestamp: uint }
  {
    temperature: int,
    affected-policies: uint,
    total-payout: uint,
    recorded-at: uint
  }
)

;; Authorized claim processors
(define-map authorized-processors principal bool)

;; Reserve fund for payouts
(define-data-var payout-reserve uint u0)

;; Public Functions

;; Administrative Functions
(define-public (authorize-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-processors processor true))
  )
)

(define-public (revoke-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-processors processor false))
  )
)

(define-public (fund-reserve (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set payout-reserve (+ (var-get payout-reserve) amount))
    (ok true)
  )
)

;; Claim Creation and Processing
(define-public (create-claim
    (policy-id uint)
    (frost-temp int)
    (event-timestamp uint)
    (policy-threshold int)
    (coverage-amount uint)
    (acreage uint)
  )
  (let
    (
      (new-claim-id (+ (var-get claim-count) u1))
      (severity (calculate-severity frost-temp policy-threshold))
      (payout (calculate-payout coverage-amount acreage severity))
      (claim-index (default-to u0 (get count (map-get? policy-claim-count { policy-id: policy-id }))))
    )
    ;; Validations
    (asserts! (or (is-eq tx-sender contract-owner)
                  (default-to false (map-get? authorized-processors tx-sender)))
              err-unauthorized)
    (asserts! (< frost-temp policy-threshold) err-threshold-not-met)
    (asserts! (>= frost-temp -500) err-invalid-temperature)
    
    ;; Create claim
    (map-set claims
      { claim-id: new-claim-id }
      {
        policy-id: policy-id,
        claimant: tx-sender,
        frost-event-temp: frost-temp,
        event-timestamp: event-timestamp,
        severity-level: severity,
        payout-amount: payout,
        status: status-pending,
        created-at: stacks-block-height,
        processed-at: u0
      }
    )
    
    ;; Track claim for policy
    (map-set policy-claims
      { policy-id: policy-id, index: claim-index }
      { claim-id: new-claim-id }
    )
    (map-set policy-claim-count
      { policy-id: policy-id }
      { count: (+ claim-index u1) }
    )
    
    ;; Update counters
    (var-set claim-count new-claim-id)
    
    (ok new-claim-id)
  )
)

(define-public (approve-claim (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-claim-not-found))
    )
    (asserts! (or (is-eq tx-sender contract-owner)
                  (default-to false (map-get? authorized-processors tx-sender)))
              err-unauthorized)
    (asserts! (is-eq (get status claim) status-pending) err-already-processed)
    
    (ok (map-set claims
      { claim-id: claim-id }
      (merge claim { status: status-approved, processed-at: stacks-block-height })
    ))
  )
)

(define-public (process-payout (claim-id uint) (recipient principal))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-claim-not-found))
      (payout-amount (get payout-amount claim))
    )
    ;; Validations
    (asserts! (or (is-eq tx-sender contract-owner)
                  (default-to false (map-get? authorized-processors tx-sender)))
              err-unauthorized)
    (asserts! (is-eq (get status claim) status-approved) err-already-processed)
    (asserts! (>= (var-get payout-reserve) payout-amount) err-insufficient-funds)
    
    ;; Process payout
    (try! (as-contract (stx-transfer? payout-amount tx-sender recipient)))
    
    ;; Update claim status
    (map-set claims
      { claim-id: claim-id }
      (merge claim { status: status-paid })
    )
    
    ;; Update totals
    (var-set payout-reserve (- (var-get payout-reserve) payout-amount))
    (var-set total-payouts (+ (var-get total-payouts) payout-amount))
    (var-set processed-claims (+ (var-get processed-claims) u1))
    
    (ok payout-amount)
  )
)

(define-public (reject-claim (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-claim-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status claim) status-pending) err-already-processed)
    
    (ok (map-set claims
      { claim-id: claim-id }
      (merge claim { status: status-rejected, processed-at: stacks-block-height })
    ))
  )
)

;; Record frost events for tracking
(define-public (record-frost-event (station-id uint) (timestamp uint) (temperature int))
  (begin
    (asserts! (or (is-eq tx-sender contract-owner)
                  (default-to false (map-get? authorized-processors tx-sender)))
              err-unauthorized)
    
    (ok (map-set frost-events
      { station-id: station-id, timestamp: timestamp }
      {
        temperature: temperature,
        affected-policies: u0,
        total-payout: u0,
        recorded-at: stacks-block-height
      }
    ))
  )
)

;; Read-only Functions

(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-policy-claim (policy-id uint) (index uint))
  (map-get? policy-claims { policy-id: policy-id, index: index })
)

(define-read-only (get-policy-claim-count (policy-id uint))
  (default-to u0 (get count (map-get? policy-claim-count { policy-id: policy-id })))
)

(define-read-only (get-frost-event (station-id uint) (timestamp uint))
  (map-get? frost-events { station-id: station-id, timestamp: timestamp })
)

(define-read-only (is-authorized-processor (processor principal))
  (default-to false (map-get? authorized-processors processor))
)

(define-read-only (get-claim-count)
  (var-get claim-count)
)

(define-read-only (get-total-payouts)
  (var-get total-payouts)
)

(define-read-only (get-processed-claims)
  (var-get processed-claims)
)

(define-read-only (get-payout-reserve)
  (var-get payout-reserve)
)

(define-read-only (get-contract-owner)
  contract-owner
)

;; Private Functions

;; Calculate severity level based on how far below threshold
;; Returns: 1=low, 2=medium, 3=high, 4=extreme
(define-private (calculate-severity (frost-temp int) (threshold int))
  (let
    (
      (difference (- threshold frost-temp))
    )
    (if (<= difference 50)  ;; 0-5C below threshold
      u1
      (if (<= difference 100) ;; 5-10C below threshold
        u2
        (if (<= difference 150) ;; 10-15C below threshold
          u3
          u4 ;; >15C below threshold
        )
      )
    )
  )
)

;; Calculate payout based on coverage, acreage, and severity
(define-private (calculate-payout (coverage-amount uint) (acreage uint) (severity uint))
  (let
    (
      (base-payout (* coverage-amount acreage))
      (multiplier (get-severity-multiplier severity))
    )
    (/ (* base-payout multiplier) u10000)
  )
)

;; Get severity multiplier in basis points
(define-private (get-severity-multiplier (severity uint))
  (if (is-eq severity u1)
    severity-low
    (if (is-eq severity u2)
      severity-medium
      (if (is-eq severity u3)
        severity-high
        severity-extreme
      )
    )
  )
)

;; Initialize contract owner as authorized processor
(map-set authorized-processors contract-owner true)

;; title: payout-scheduler
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

