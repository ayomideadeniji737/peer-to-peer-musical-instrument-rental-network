;; condition-validator
;; Smart contract for validating rental conditions, instrument states, and deposit requirements
;; in a peer-to-peer musical instrument rental network

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-INVALID-CONDITION (err u101))
(define-constant ERR-INVALID-DEPOSIT (err u102))
(define-constant ERR-INVALID-DURATION (err u103))
(define-constant ERR-INSTRUMENT-NOT-FOUND (err u104))
(define-constant ERR-RENTAL-ALREADY-EXISTS (err u105))
(define-constant ERR-RENTAL-NOT-FOUND (err u106))
(define-constant ERR-INVALID-RETURN-CONDITION (err u107))
(define-constant ERR-DAMAGE-ASSESSMENT-FAILED (err u108))
(define-constant ERR-INSUFFICIENT-DEPOSIT (err u109))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-RENTAL-DURATION u3600) ;; 1 hour in seconds
(define-constant MAX-RENTAL-DURATION u2592000) ;; 30 days in seconds
(define-constant BASE-DEPOSIT-RATE u100) ;; Base deposit percentage (1%)

;; Condition ratings (0-100 scale)
(define-constant CONDITION-EXCELLENT u95)
(define-constant CONDITION-GOOD u80)
(define-constant CONDITION-FAIR u60)
(define-constant CONDITION-POOR u30)

;; Data variables
(define-data-var next-rental-id uint u1)
(define-data-var platform-fee-rate uint u250) ;; 2.5% platform fee

;; Data maps for instrument registry
(define-map instruments
  { instrument-id: (string-ascii 50) }
  {
    owner: principal,
    condition-score: uint,
    base-value: uint,
    category: (string-ascii 30),
    created-at: uint,
    last-inspection: uint,
    maintenance-history: uint
  }
)

;; Data maps for rental agreements
(define-map rental-agreements
  { rental-id: uint }
  {
    instrument-id: (string-ascii 50),
    renter: principal,
    owner: principal,
    start-time: uint,
    end-time: uint,
    deposit-amount: uint,
    rental-fee: uint,
    initial-condition: uint,
    return-condition: (optional uint),
    damage-assessment: (optional uint),
    status: (string-ascii 20)
  }
)

;; Condition validation history
(define-map condition-history
  { instrument-id: (string-ascii 50), timestamp: uint }
  {
    validator: principal,
    condition-score: uint,
    notes: (string-ascii 200),
    photo-hash: (optional (buff 32))
  }
)

;; Damage assessment records
(define-map damage-assessments
  { rental-id: uint }
  {
    assessor: principal,
    damage-score: uint,
    repair-cost: uint,
    description: (string-ascii 300),
    assessment-date: uint
  }
)

;; Public functions

;; Register a new instrument with initial condition assessment
(define-public (register-instrument (instrument-id (string-ascii 50)) (base-value uint) (category (string-ascii 30)) (initial-condition uint))
  (let
    ((current-time (unwrap! (get-block-info? time (- block-height u1)) ERR-INVALID-CONDITION)))
    (begin
      (asserts! (is-valid-condition-score initial-condition) ERR-INVALID-CONDITION)
      (asserts! (> base-value u0) ERR-INVALID-DEPOSIT)
      (asserts! (is-none (map-get? instruments {instrument-id: instrument-id})) ERR-RENTAL-ALREADY-EXISTS)
      
      ;; Store instrument data
      (map-set instruments
        {instrument-id: instrument-id}
        {
          owner: tx-sender,
          condition-score: initial-condition,
          base-value: base-value,
          category: category,
          created-at: current-time,
          last-inspection: current-time,
          maintenance-history: u0
        }
      )
      
      ;; Record initial condition assessment
      (map-set condition-history
        {instrument-id: instrument-id, timestamp: current-time}
        {
          validator: tx-sender,
          condition-score: initial-condition,
          notes: "Initial registration condition assessment",
          photo-hash: none
        }
      )
      
      (ok instrument-id)
    )
  )
)

;; Validate rental conditions and calculate deposit
(define-public (validate-rental-request (instrument-id (string-ascii 50)) (duration uint) (renter principal))
  (let
    (
      (instrument (unwrap! (map-get? instruments {instrument-id: instrument-id}) ERR-INSTRUMENT-NOT-FOUND))
      (deposit-amount (calculate-deposit instrument-id duration))
      (rental-fee (calculate-rental-fee instrument-id duration))
    )
    (begin
      (asserts! (>= duration MIN-RENTAL-DURATION) ERR-INVALID-DURATION)
      (asserts! (<= duration MAX-RENTAL-DURATION) ERR-INVALID-DURATION)
      (asserts! (not (is-eq (get owner instrument) renter)) ERR-UNAUTHORIZED)
      
      (ok {
        deposit-required: (unwrap! deposit-amount ERR-INVALID-DEPOSIT),
        rental-fee: (unwrap! rental-fee ERR-INVALID-DEPOSIT),
        condition-score: (get condition-score instrument),
        estimated-value: (get base-value instrument)
      })
    )
  )
)

;; Create rental agreement after validation
(define-public (create-rental-agreement (instrument-id (string-ascii 50)) (duration uint) (deposit uint) (fee uint))
  (let
    (
      (rental-id (var-get next-rental-id))
      (instrument (unwrap! (map-get? instruments {instrument-id: instrument-id}) ERR-INSTRUMENT-NOT-FOUND))
      (current-time (unwrap! (get-block-info? time (- block-height u1)) ERR-INVALID-CONDITION))
      (end-time (+ current-time duration))
    )
    (begin
      ;; Validate deposit amount
      (asserts! (>= deposit (unwrap! (calculate-deposit instrument-id duration) ERR-INVALID-DEPOSIT)) ERR-INSUFFICIENT-DEPOSIT)
      
      ;; Create rental agreement
      (map-set rental-agreements
        {rental-id: rental-id}
        {
          instrument-id: instrument-id,
          renter: tx-sender,
          owner: (get owner instrument),
          start-time: current-time,
          end-time: end-time,
          deposit-amount: deposit,
          rental-fee: fee,
          initial-condition: (get condition-score instrument),
          return-condition: none,
          damage-assessment: none,
          status: "active"
        }
      )
      
      ;; Increment rental ID counter
      (var-set next-rental-id (+ rental-id u1))
      
      (ok rental-id)
    )
  )
)

;; Validate instrument return condition
(define-public (validate-return-condition (rental-id uint) (return-condition uint) (notes (string-ascii 200)))
  (let
    (
      (rental (unwrap! (map-get? rental-agreements {rental-id: rental-id}) ERR-RENTAL-NOT-FOUND))
      (current-time (unwrap! (get-block-info? time (- block-height u1)) ERR-INVALID-CONDITION))
    )
    (begin
      (asserts! (is-valid-condition-score return-condition) ERR-INVALID-CONDITION)
      (asserts! (or (is-eq tx-sender (get owner rental)) (is-eq tx-sender (get renter rental))) ERR-UNAUTHORIZED)
      
      ;; Update rental agreement with return condition
      (map-set rental-agreements
        {rental-id: rental-id}
        (merge rental {return-condition: (some return-condition), status: "returned"})
      )
      
      ;; Record condition assessment
      (map-set condition-history
        {instrument-id: (get instrument-id rental), timestamp: current-time}
        {
          validator: tx-sender,
          condition-score: return-condition,
          notes: notes,
          photo-hash: none
        }
      )
      
      ;; Update instrument condition score
      (update-instrument-condition (get instrument-id rental) return-condition)
      
      (ok true)
    )
  )
)

;; Assess damage and calculate repair costs
(define-public (assess-damage (rental-id uint) (damage-score uint) (repair-cost uint) (description (string-ascii 300)))
  (let
    (
      (rental (unwrap! (map-get? rental-agreements {rental-id: rental-id}) ERR-RENTAL-NOT-FOUND))
      (current-time (unwrap! (get-block-info? time (- block-height u1)) ERR-INVALID-CONDITION))
    )
    (begin
      (asserts! (is-eq tx-sender (get owner rental)) ERR-UNAUTHORIZED)
      (asserts! (<= damage-score u100) ERR-DAMAGE-ASSESSMENT-FAILED)
      
      ;; Record damage assessment
      (map-set damage-assessments
        {rental-id: rental-id}
        {
          assessor: tx-sender,
          damage-score: damage-score,
          repair-cost: repair-cost,
          description: description,
          assessment-date: current-time
        }
      )
      
      ;; Update rental agreement
      (map-set rental-agreements
        {rental-id: rental-id}
        (merge rental {damage-assessment: (some damage-score), status: "damage-assessed"})
      )
      
      (ok repair-cost)
    )
  )
)

;; Read-only functions

;; Get instrument details
(define-read-only (get-instrument (instrument-id (string-ascii 50)))
  (map-get? instruments {instrument-id: instrument-id})
)

;; Get rental agreement details
(define-read-only (get-rental-agreement (rental-id uint))
  (map-get? rental-agreements {rental-id: rental-id})
)

;; Calculate deposit amount based on instrument value and condition
(define-read-only (calculate-deposit (instrument-id (string-ascii 50)) (duration uint))
  (match (map-get? instruments {instrument-id: instrument-id})
    instrument
    (let
      (
        (base-value (get base-value instrument))
        (condition-score (get condition-score instrument))
        (condition-multiplier (calculate-condition-multiplier condition-score))
        (duration-multiplier (calculate-duration-multiplier duration))
      )
      (ok (/ (* (* (/ (* base-value BASE-DEPOSIT-RATE) u100) condition-multiplier) duration-multiplier) u10000))
    )
    ERR-INSTRUMENT-NOT-FOUND
  )
)

;; Calculate rental fee
(define-read-only (calculate-rental-fee (instrument-id (string-ascii 50)) (duration uint))
  (match (map-get? instruments {instrument-id: instrument-id})
    instrument
    (let
      (
        (base-value (get base-value instrument))
        (daily-rate (/ base-value u3650)) ;; ~0.027% of value per day
        (days (/ duration u86400))
      )
      (ok (* daily-rate (if (is-eq days u0) u1 days)))
    )
    ERR-INSTRUMENT-NOT-FOUND
  )
)

;; Get condition history for an instrument
(define-read-only (get-condition-history (instrument-id (string-ascii 50)) (timestamp uint))
  (map-get? condition-history {instrument-id: instrument-id, timestamp: timestamp})
)

;; Get damage assessment for a rental
(define-read-only (get-damage-assessment (rental-id uint))
  (map-get? damage-assessments {rental-id: rental-id})
)

;; Private functions

;; Validate condition score (0-100)
(define-private (is-valid-condition-score (score uint))
  (and (>= score u0) (<= score u100))
)

;; Calculate condition-based multiplier for deposits
(define-private (calculate-condition-multiplier (condition-score uint))
  (if (>= condition-score CONDITION-EXCELLENT)
    u100  ;; 1.0x for excellent condition
    (if (>= condition-score CONDITION-GOOD)
      u120  ;; 1.2x for good condition
      (if (>= condition-score CONDITION-FAIR)
        u150  ;; 1.5x for fair condition
        u200  ;; 2.0x for poor condition
      )
    )
  )
)

;; Calculate duration-based multiplier
(define-private (calculate-duration-multiplier (duration uint))
  (let ((days (/ duration u86400)))
    (if (<= days u1)
      u100   ;; 1.0x for 1 day or less
      (if (<= days u7)
        u80    ;; 0.8x for week rentals
        (if (<= days u30)
          u60    ;; 0.6x for monthly rentals
          u50    ;; 0.5x for longer rentals
        )
      )
    )
  )
)

;; Update instrument condition after return
(define-private (update-instrument-condition (instrument-id (string-ascii 50)) (new-condition uint))
  (match (map-get? instruments {instrument-id: instrument-id})
    instrument
    (let
      ((current-time (unwrap! (get-block-info? time (- block-height u1)) u0)))
      (begin
        (map-set instruments
          {instrument-id: instrument-id}
          (merge instrument {
            condition-score: new-condition,
            last-inspection: current-time,
            maintenance-history: (+ (get maintenance-history instrument) u1)
          })
        )
        u1
      )
    )
    u0
  )
)

