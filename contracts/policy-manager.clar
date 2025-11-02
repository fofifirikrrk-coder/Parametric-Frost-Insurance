;; Policy Manager Contract
;; Issues parametric insurance policies with crop-specific and region-specific frost thresholds
;; Manages policy lifecycle and coverage details

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-unauthorized (err u201))
(define-constant err-policy-not-found (err u202))
(define-constant err-policy-expired (err u203))
(define-constant err-policy-not-active (err u204))
(define-constant err-invalid-premium (err u205))
(define-constant err-invalid-threshold (err u206))
(define-constant err-invalid-coverage (err u207))
(define-constant err-payment-failed (err u208))
(define-constant err-already-active (err u209))
(define-constant err-invalid-acreage (err u210))
(define-constant err-invalid-duration (err u211))

;; Minimum premium: 100 STX (100000000 micro-STX)
(define-constant min-premium u100000000)

;; Data Variables
(define-data-var policy-count uint u0)
(define-data-var total-premiums-collected uint u0)
(define-data-var active-policy-count uint u0)

;; Policy Status Constants
(define-constant status-pending u1)
(define-constant status-active u2)
(define-constant status-expired u3)
(define-constant status-cancelled u4)

;; Crop Types (for reference)
;; 1: Grapes/Vineyard, 2: Citrus, 3: Stone Fruit, 4: Vegetables, 5: Coffee, 6: Tea

;; Data Maps

;; Main policy registry
(define-map policies
  { policy-id: uint }
  {
    holder: principal,
    crop-type: uint,
    station-id: uint,
    acreage: uint,
    frost-threshold: int,
    coverage-amount: uint,
    premium: uint,
    start-block: uint,
    end-block: uint,
    status: uint,
    created-at: uint
  }
)

;; Track policies by holder
(define-map holder-policies
  { holder: principal, index: uint }
  { policy-id: uint }
)

(define-map holder-policy-count
  { holder: principal }
  { count: uint }
)

;; Crop-specific default thresholds (in 0.1C units)
(define-map crop-thresholds
  { crop-type: uint }
  {
    default-threshold: int,
    min-threshold: int,
    max-threshold: int,
    base-rate: uint
  }
)

;; Premium pool for payouts
(define-data-var premium-pool uint u0)

;; Public Functions

;; Administrative Functions
(define-public (set-crop-threshold (crop-type uint) (default-threshold int) (min-threshold int) (max-threshold int) (base-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set crop-thresholds
      { crop-type: crop-type }
      {
        default-threshold: default-threshold,
        min-threshold: min-threshold,
        max-threshold: max-threshold,
        base-rate: base-rate
      }
    ))
  )
)

;; Policy Creation
(define-public (create-policy
    (crop-type uint)
    (station-id uint)
    (acreage uint)
    (frost-threshold int)
    (coverage-amount uint)
    (duration-blocks uint)
  )
  (let
    (
      (new-policy-id (+ (var-get policy-count) u1))
      (premium (calculate-premium acreage coverage-amount duration-blocks))
      (holder-count (default-to u0 (get count (map-get? holder-policy-count { holder: tx-sender }))))
    )
    ;; Validations
    (asserts! (> acreage u0) err-invalid-acreage)
    (asserts! (> coverage-amount u0) err-invalid-coverage)
    (asserts! (>= duration-blocks u144) err-invalid-duration) ;; Minimum 1 day
    (asserts! (<= frost-threshold 0) err-invalid-threshold) ;; Must be at or below freezing
    (asserts! (>= frost-threshold -500) err-invalid-threshold) ;; Not below -50C
    (asserts! (>= premium min-premium) err-invalid-premium)
    
    ;; Transfer premium to contract
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    
    ;; Create policy
    (map-set policies
      { policy-id: new-policy-id }
      {
        holder: tx-sender,
        crop-type: crop-type,
        station-id: station-id,
        acreage: acreage,
        frost-threshold: frost-threshold,
        coverage-amount: coverage-amount,
        premium: premium,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height duration-blocks),
        status: status-pending,
        created-at: stacks-block-height
      }
    )
    
    ;; Track policy for holder
    (map-set holder-policies
      { holder: tx-sender, index: holder-count }
      { policy-id: new-policy-id }
    )
    (map-set holder-policy-count
      { holder: tx-sender }
      { count: (+ holder-count u1) }
    )
    
    ;; Update contract state
    (var-set policy-count new-policy-id)
    (var-set total-premiums-collected (+ (var-get total-premiums-collected) premium))
    (var-set premium-pool (+ (var-get premium-pool) premium))
    
    (ok new-policy-id)
  )
)

;; Activate policy (can be done by owner or automatically)
(define-public (activate-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
    )
    (asserts! (is-eq (get status policy) status-pending) err-already-active)
    (asserts! (or (is-eq tx-sender contract-owner) (is-eq tx-sender (get holder policy))) err-unauthorized)
    
    (ok (map-set policies
      { policy-id: policy-id }
      (merge policy { status: status-active })
    ))
  )
)

;; Cancel policy (only before activation)
(define-public (cancel-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
    )
    (asserts! (is-eq tx-sender (get holder policy)) err-unauthorized)
    (asserts! (is-eq (get status policy) status-pending) err-policy-not-active)
    
    ;; Refund premium (minus small processing fee)
    (let
      (
        (refund-amount (- (get premium policy) u10000000)) ;; 10 STX fee
      )
      (try! (as-contract (stx-transfer? refund-amount tx-sender (get holder policy))))
      (var-set premium-pool (- (var-get premium-pool) (get premium policy)))
    )
    
    (ok (map-set policies
      { policy-id: policy-id }
      (merge policy { status: status-cancelled })
    ))
  )
)

;; Mark policy as expired (callable by anyone after end-block)
(define-public (expire-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-policy-not-found))
    )
    (asserts! (>= stacks-block-height (get end-block policy)) err-policy-not-active)
    (asserts! (is-eq (get status policy) status-active) err-policy-not-active)
    
    (ok (map-set policies
      { policy-id: policy-id }
      (merge policy { status: status-expired })
    ))
  )
)

;; Read-only Functions

(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-holder-policy (holder principal) (index uint))
  (map-get? holder-policies { holder: holder, index: index })
)

(define-read-only (get-holder-policy-count (holder principal))
  (default-to u0 (get count (map-get? holder-policy-count { holder: holder })))
)

(define-read-only (get-crop-threshold (crop-type uint))
  (map-get? crop-thresholds { crop-type: crop-type })
)

(define-read-only (is-policy-active (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy
      (and
        (is-eq (get status policy) status-active)
        (< stacks-block-height (get end-block policy))
      )
    false
  )
)

(define-read-only (get-policy-count)
  (var-get policy-count)
)

(define-read-only (get-total-premiums)
  (var-get total-premiums-collected)
)

(define-read-only (get-premium-pool)
  (var-get premium-pool)
)

(define-read-only (get-contract-owner)
  contract-owner
)

;; Private Functions

;; Calculate premium based on coverage, acreage, and duration
(define-private (calculate-premium (acreage uint) (coverage-amount uint) (duration-blocks uint))
  (let
    (
      ;; Base calculation: (coverage * acreage * duration) / 10000
      (base (* (* coverage-amount acreage) duration-blocks))
      (calculated (/ base u10000))
    )
    ;; Ensure minimum premium
    (if (>= calculated min-premium)
      calculated
      min-premium
    )
  )
)

;; Initialize default crop thresholds
(map-set crop-thresholds { crop-type: u1 } { default-threshold: -20, min-threshold: -50, max-threshold: 0, base-rate: u1000 })
(map-set crop-thresholds { crop-type: u2 } { default-threshold: -30, min-threshold: -50, max-threshold: 0, base-rate: u1200 })
(map-set crop-thresholds { crop-type: u3 } { default-threshold: -25, min-threshold: -50, max-threshold: 0, base-rate: u1100 })
(map-set crop-thresholds { crop-type: u4 } { default-threshold: -10, min-threshold: -30, max-threshold: 0, base-rate: u800 })
(map-set crop-thresholds { crop-type: u5 } { default-threshold: -15, min-threshold: -40, max-threshold: 0, base-rate: u1300 })
(map-set crop-thresholds { crop-type: u6 } { default-threshold: -18, min-threshold: -40, max-threshold: 0, base-rate: u1250 })

;; title: policy-manager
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

