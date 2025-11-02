;; Temperature Oracle Contract
;; Pulls minimum temperature data from verified weather stations and satellites
;; Ensures data integrity through authorized oracle operators

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-invalid-temperature (err u102))
(define-constant err-already-reported (err u103))
(define-constant err-invalid-timestamp (err u104))
(define-constant err-station-not-found (err u105))
(define-constant err-future-timestamp (err u106))

;; Temperature scale: multiplied by 10 for decimal precision
;; Example: -5.5C = -55, 0C = 0, 12.3C = 123

;; Data Variables
(define-data-var oracle-count uint u0)
(define-data-var reading-count uint u0)
(define-data-var station-count uint u0)

;; Data Maps

;; Track authorized oracle operators
(define-map authorized-oracles principal bool)

;; Weather station registry with location data
(define-map weather-stations
  { station-id: uint }
  {
    name: (string-ascii 100),
    latitude: int,
    longitude: int,
    active: bool,
    registered-at: uint
  }
)

;; Temperature readings indexed by station and timestamp
(define-map temperature-readings
  { station-id: uint, timestamp: uint }
  {
    temperature: int,
    reported-by: principal,
    block-height: uint,
    verified: bool
  }
)

;; Track latest reading per station
(define-map latest-readings
  { station-id: uint }
  {
    temperature: int,
    timestamp: uint,
    block-height: uint
  }
)

;; Historical minimum temperatures for statistical analysis
(define-map daily-minimums
  { station-id: uint, date-key: uint }
  { min-temperature: int }
)

;; Public Functions

;; Oracle Management
(define-public (authorize-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-oracles oracle true))
  )
)

(define-public (revoke-oracle (oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-oracles oracle false))
  )
)

;; Weather Station Management
(define-public (register-station (name (string-ascii 100)) (latitude int) (longitude int))
  (let
    (
      (new-station-id (+ (var-get station-count) u1))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set weather-stations
      { station-id: new-station-id }
      {
        name: name,
        latitude: latitude,
        longitude: longitude,
        active: true,
        registered-at: stacks-block-height
      }
    )
    (var-set station-count new-station-id)
    (ok new-station-id)
  )
)

(define-public (deactivate-station (station-id uint))
  (let
    (
      (station (unwrap! (map-get? weather-stations { station-id: station-id }) err-station-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set weather-stations
      { station-id: station-id }
      (merge station { active: false })
    ))
  )
)

;; Temperature Reporting
(define-public (submit-temperature (station-id uint) (temperature int) (timestamp uint))
  (let
    (
      (station (unwrap! (map-get? weather-stations { station-id: station-id }) err-station-not-found))
      (date-key (/ timestamp u86400)) ;; Convert timestamp to day number
    )
    (asserts! (default-to false (map-get? authorized-oracles tx-sender)) err-not-authorized)
    (asserts! (get active station) err-station-not-found)
    (asserts! (<= timestamp stacks-block-height) err-future-timestamp)
    (asserts! (>= temperature -500) err-invalid-temperature) ;; -50.0C minimum
    (asserts! (<= temperature 600) err-invalid-temperature)  ;; 60.0C maximum
    
    ;; Check if reading already exists
    (asserts! (is-none (map-get? temperature-readings { station-id: station-id, timestamp: timestamp }))
              err-already-reported)
    
    ;; Store the temperature reading
    (map-set temperature-readings
      { station-id: station-id, timestamp: timestamp }
      {
        temperature: temperature,
        reported-by: tx-sender,
        block-height: stacks-block-height,
        verified: true
      }
    )
    
    ;; Update latest reading
    (map-set latest-readings
      { station-id: station-id }
      {
        temperature: temperature,
        timestamp: timestamp,
        block-height: stacks-block-height
      }
    )
    
    ;; Update daily minimum if lower
    (match (map-get? daily-minimums { station-id: station-id, date-key: date-key })
      existing-min
        (if (< temperature (get min-temperature existing-min))
          (map-set daily-minimums { station-id: station-id, date-key: date-key } { min-temperature: temperature })
          true
        )
      (map-set daily-minimums { station-id: station-id, date-key: date-key } { min-temperature: temperature })
    )
    
    (var-set reading-count (+ (var-get reading-count) u1))
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (is-authorized-oracle (oracle principal))
  (default-to false (map-get? authorized-oracles oracle))
)

(define-read-only (get-station-info (station-id uint))
  (map-get? weather-stations { station-id: station-id })
)

(define-read-only (get-temperature-reading (station-id uint) (timestamp uint))
  (map-get? temperature-readings { station-id: station-id, timestamp: timestamp })
)

(define-read-only (get-latest-reading (station-id uint))
  (map-get? latest-readings { station-id: station-id })
)

(define-read-only (get-daily-minimum (station-id uint) (date-key uint))
  (map-get? daily-minimums { station-id: station-id, date-key: date-key })
)

(define-read-only (get-oracle-count)
  (var-get oracle-count)
)

(define-read-only (get-reading-count)
  (var-get reading-count)
)

(define-read-only (get-station-count)
  (var-get station-count)
)

(define-read-only (get-contract-owner)
  contract-owner
)

;; Initialize contract owner as first oracle
(map-set authorized-oracles contract-owner true)

;; title: temperature-oracle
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

