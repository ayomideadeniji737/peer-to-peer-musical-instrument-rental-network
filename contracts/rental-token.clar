;; rental-token
;; NFT-style smart contract for managing rental tokens representing rental agreements
;; in a peer-to-peer musical instrument rental network

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u200))
(define-constant ERR-TOKEN-NOT-FOUND (err u201))
(define-constant ERR-TOKEN-ALREADY-EXISTS (err u202))
(define-constant ERR-INVALID-RECIPIENT (err u203))
(define-constant ERR-TRANSFER-NOT-ALLOWED (err u204))
(define-constant ERR-INVALID-TOKEN-METADATA (err u205))
(define-constant ERR-TOKEN-LOCKED (err u206))
(define-constant ERR-RENTAL-EXPIRED (err u207))
(define-constant ERR-INVALID-INSTRUMENT (err u208))
(define-constant ERR-BURN-NOT-ALLOWED (err u209))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-RENTAL-DURATION u2592000) ;; 30 days in seconds
(define-constant MIN-RENTAL-DURATION u3600) ;; 1 hour in seconds

;; Token status constants
(define-constant STATUS-ACTIVE "active")
(define-constant STATUS-COMPLETED "completed")
(define-constant STATUS-CANCELLED "cancelled")
(define-constant STATUS-DISPUTED "disputed")

;; Data variables
(define-data-var next-token-id uint u1)
(define-data-var contract-uri (optional (string-utf8 256)) none)
(define-data-var total-supply uint u0)

;; NFT token definition
(define-non-fungible-token rental-nft uint)

;; Token metadata storage
(define-map token-metadata
  { token-id: uint }
  {
    instrument-id: (string-ascii 50),
    instrument-name: (string-ascii 100),
    instrument-category: (string-ascii 30),
    renter: principal,
    owner: principal,
    rental-start: uint,
    rental-end: uint,
    deposit-amount: uint,
    rental-fee: uint,
    status: (string-ascii 20),
    creation-time: uint,
    condition-at-start: uint,
    condition-at-end: (optional uint)
  }
)

;; Token URI mapping for metadata
(define-map token-uris
  { token-id: uint }
  { uri: (string-utf8 256) }
)

;; Rental agreement tracking
(define-map rental-agreements
  { instrument-id: (string-ascii 50) }
  {
    active-token-id: (optional uint),
    rental-history: (list 50 uint),
    total-rentals: uint
  }
)

;; Token transfer restrictions
(define-map transfer-restrictions
  { token-id: uint }
  {
    locked: bool,
    transferable-after: uint,
    authorized-transferees: (list 5 principal)
  }
)

;; User rental statistics
(define-map user-stats
  { user: principal }
  {
    tokens-owned: uint,
    rentals-completed: uint,
    total-spent: uint,
    reputation-score: uint
  }
)

;; Public functions

;; Mint a new rental token
(define-public (mint-rental-token 
  (instrument-id (string-ascii 50))
  (instrument-name (string-ascii 100))
  (instrument-category (string-ascii 30))
  (renter principal)
  (owner principal)
  (rental-duration uint)
  (deposit uint)
  (fee uint)
  (condition uint)
)
  (let
    (
      (token-id (var-get next-token-id))
      (current-time (unwrap! (get-block-info? time (- block-height u1)) ERR-INVALID-TOKEN-METADATA))
      (rental-end (+ current-time rental-duration))
    )
    (begin
      ;; Validate inputs
      (asserts! (and (>= rental-duration MIN-RENTAL-DURATION) (<= rental-duration MAX-RENTAL-DURATION)) ERR-INVALID-TOKEN-METADATA)
      (asserts! (not (is-eq renter owner)) ERR-INVALID-RECIPIENT)
      (asserts! (> deposit u0) ERR-INVALID-TOKEN-METADATA)
      (asserts! (> fee u0) ERR-INVALID-TOKEN-METADATA)
      
      ;; Check if instrument already has active rental
      (asserts! (is-none (get active-token-id (default-to {active-token-id: none, rental-history: (list), total-rentals: u0} 
        (map-get? rental-agreements {instrument-id: instrument-id})))) ERR-TOKEN-ALREADY-EXISTS)
      
      ;; Mint the NFT to the renter
      (try! (nft-mint? rental-nft token-id renter))
      
      ;; Store token metadata
      (map-set token-metadata
        {token-id: token-id}
        {
          instrument-id: instrument-id,
          instrument-name: instrument-name,
          instrument-category: instrument-category,
          renter: renter,
          owner: owner,
          rental-start: current-time,
          rental-end: rental-end,
          deposit-amount: deposit,
          rental-fee: fee,
          status: STATUS-ACTIVE,
          creation-time: current-time,
          condition-at-start: condition,
          condition-at-end: none
        }
      )
      
      ;; Set transfer restrictions (locked during active rental)
      (map-set transfer-restrictions
        {token-id: token-id}
        {
          locked: true,
          transferable-after: rental-end,
          authorized-transferees: (list renter owner)
        }
      )
      
      ;; Update rental agreement tracking
      (let
        ((current-agreement (default-to {active-token-id: none, rental-history: (list), total-rentals: u0} 
          (map-get? rental-agreements {instrument-id: instrument-id}))))
        (map-set rental-agreements
          {instrument-id: instrument-id}
          {
            active-token-id: (some token-id),
            rental-history: (unwrap! (as-max-len? (append (get rental-history current-agreement) token-id) u50) ERR-INVALID-TOKEN-METADATA),
            total-rentals: (+ (get total-rentals current-agreement) u1)
          }
        )
      )
      
      ;; Update user statistics
      (update-user-stats renter u0 fee)
      
      ;; Increment token ID and total supply
      (var-set next-token-id (+ token-id u1))
      (var-set total-supply (+ (var-get total-supply) u1))
      
      (ok token-id)
    )
  )
)

;; Complete rental and unlock token
(define-public (complete-rental (token-id uint) (return-condition uint))
  (let
    (
      (token-data (unwrap! (map-get? token-metadata {token-id: token-id}) ERR-TOKEN-NOT-FOUND))
      (current-time (unwrap! (get-block-info? time (- block-height u1)) ERR-INVALID-TOKEN-METADATA))
    )
    (begin
      ;; Verify authorization (only renter or owner can complete)
      (asserts! (or (is-eq tx-sender (get renter token-data)) (is-eq tx-sender (get owner token-data))) ERR-UNAUTHORIZED)
      
      ;; Update token metadata with completion
      (map-set token-metadata
        {token-id: token-id}
        (merge token-data {
          status: STATUS-COMPLETED,
          condition-at-end: (some return-condition)
        })
      )
      
      ;; Unlock token for transfer
      (map-set transfer-restrictions
        {token-id: token-id}
        {
          locked: false,
          transferable-after: current-time,
          authorized-transferees: (list (get renter token-data) (get owner token-data))
        }
      )
      
      ;; Clear active rental from instrument
      (let
        ((agreement (unwrap! (map-get? rental-agreements {instrument-id: (get instrument-id token-data)}) ERR-INVALID-INSTRUMENT)))
        (map-set rental-agreements
          {instrument-id: (get instrument-id token-data)}
          (merge agreement {active-token-id: none})
        )
      )
      
      ;; Update user statistics
      (update-user-stats (get renter token-data) u1 u0)
      
      (ok true)
    )
  )
)

;; Transfer rental token (with restrictions)
(define-public (transfer (token-id uint) (sender principal) (recipient principal))
  (let
    (
      (restrictions (map-get? transfer-restrictions {token-id: token-id}))
      (current-time (unwrap! (get-block-info? time (- block-height u1)) ERR-INVALID-TOKEN-METADATA))
    )
    (begin
      ;; Verify token exists
      (asserts! (is-some (nft-get-owner? rental-nft token-id)) ERR-TOKEN-NOT-FOUND)
      
      ;; Verify sender owns the token
      (asserts! (is-eq (some sender) (nft-get-owner? rental-nft token-id)) ERR-UNAUTHORIZED)
      
      ;; Check transfer restrictions
      (match restrictions
        restriction
        (begin
          (asserts! (not (get locked restriction)) ERR-TOKEN-LOCKED)
          (asserts! (>= current-time (get transferable-after restriction)) ERR-TRANSFER-NOT-ALLOWED)
        )
        true ;; No restrictions if none exist
      )
      
      ;; Perform the transfer
      (try! (nft-transfer? rental-nft token-id sender recipient))
      
      ;; Update user statistics
      (update-user-ownership-stats sender recipient)
      
      (ok true)
    )
  )
)

;; Burn completed rental token
(define-public (burn-token (token-id uint))
  (let
    (
      (token-data (unwrap! (map-get? token-metadata {token-id: token-id}) ERR-TOKEN-NOT-FOUND))
      (token-owner (unwrap! (nft-get-owner? rental-nft token-id) ERR-TOKEN-NOT-FOUND))
    )
    (begin
      ;; Only token owner can burn
      (asserts! (is-eq tx-sender token-owner) ERR-UNAUTHORIZED)
      
      ;; Only allow burning completed or cancelled rentals
      (asserts! (or (is-eq (get status token-data) STATUS-COMPLETED) 
                   (is-eq (get status token-data) STATUS-CANCELLED)) ERR-BURN-NOT-ALLOWED)
      
      ;; Burn the token
      (try! (nft-burn? rental-nft token-id token-owner))
      
      ;; Clean up metadata
      (map-delete token-metadata {token-id: token-id})
      (map-delete token-uris {token-id: token-id})
      (map-delete transfer-restrictions {token-id: token-id})
      
      ;; Update total supply
      (var-set total-supply (- (var-get total-supply) u1))
      
      (ok true)
    )
  )
)

;; Set token URI for metadata
(define-public (set-token-uri (token-id uint) (uri (string-utf8 256)))
  (let
    (
      (token-data (unwrap! (map-get? token-metadata {token-id: token-id}) ERR-TOKEN-NOT-FOUND))
    )
    (begin
      ;; Only owner or renter can set URI
      (asserts! (or (is-eq tx-sender (get owner token-data)) (is-eq tx-sender (get renter token-data))) ERR-UNAUTHORIZED)
      
      (map-set token-uris {token-id: token-id} {uri: uri})
      (ok true)
    )
  )
)

;; Read-only functions

;; Get token metadata
(define-read-only (get-token-metadata (token-id uint))
  (map-get? token-metadata {token-id: token-id})
)

;; Get token URI
(define-read-only (get-token-uri (token-id uint))
  (get uri (default-to {uri: u""} (map-get? token-uris {token-id: token-id})))
)

;; Get token owner
(define-read-only (get-owner (token-id uint))
  (ok (nft-get-owner? rental-nft token-id))
)

;; Get rental agreement info
(define-read-only (get-rental-agreement (instrument-id (string-ascii 50)))
  (map-get? rental-agreements {instrument-id: instrument-id})
)

;; Get transfer restrictions
(define-read-only (get-transfer-restrictions (token-id uint))
  (map-get? transfer-restrictions {token-id: token-id})
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
  (map-get? user-stats {user: user})
)

;; Get total supply
(define-read-only (get-total-supply)
  (ok (var-get total-supply))
)

;; Get next token ID
(define-read-only (get-next-token-id)
  (var-get next-token-id)
)

;; Check if rental is active
(define-read-only (is-rental-active (token-id uint))
  (match (map-get? token-metadata {token-id: token-id})
    metadata
    (let
      ((current-time (default-to u0 (get-block-info? time (- block-height u1)))))
      (and 
        (is-eq (get status metadata) STATUS-ACTIVE)
        (< current-time (get rental-end metadata))
      )
    )
    false
  )
)

;; Private functions

;; Update user statistics
(define-private (update-user-stats (user principal) (completed-rentals uint) (amount-spent uint))
  (let
    (
      (current-stats (default-to 
        {tokens-owned: u0, rentals-completed: u0, total-spent: u0, reputation-score: u50}
        (map-get? user-stats {user: user})
      ))
    )
    (map-set user-stats
      {user: user}
      {
        tokens-owned: (get tokens-owned current-stats),
        rentals-completed: (+ (get rentals-completed current-stats) completed-rentals),
        total-spent: (+ (get total-spent current-stats) amount-spent),
        reputation-score: (calculate-reputation-score 
          (+ (get rentals-completed current-stats) completed-rentals)
          (+ (get total-spent current-stats) amount-spent)
        )
      }
    )
  )
)

;; Update ownership statistics during transfers
(define-private (update-user-ownership-stats (from principal) (to principal))
  (begin
    ;; Decrease sender's token count
    (let
      (
        (sender-stats (default-to 
          {tokens-owned: u0, rentals-completed: u0, total-spent: u0, reputation-score: u50}
          (map-get? user-stats {user: from})
        ))
      )
      (map-set user-stats
        {user: from}
        (merge sender-stats {tokens-owned: (- (get tokens-owned sender-stats) u1)})
      )
    )
    
    ;; Increase recipient's token count
    (let
      (
        (recipient-stats (default-to 
          {tokens-owned: u0, rentals-completed: u0, total-spent: u0, reputation-score: u50}
          (map-get? user-stats {user: to})
        ))
      )
      (map-set user-stats
        {user: to}
        (merge recipient-stats {tokens-owned: (+ (get tokens-owned recipient-stats) u1)})
      )
    )
  )
)

;; Calculate reputation score based on activity
(define-private (calculate-reputation-score (completed-rentals uint) (total-spent uint))
  (let
    (
      (base-score u50)
      (rental-bonus (* completed-rentals u2))
      (spending-bonus (/ total-spent u1000000)) ;; Bonus for every 1 STX spent
      (bonus-total (+ rental-bonus spending-bonus))
    )
    (+ base-score (if (> bonus-total u50) u50 bonus-total)) ;; Max score of 100
  )
)

