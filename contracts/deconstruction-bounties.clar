;; Deconstruction Bounties Smart Contract
;; Manages bounty programs for salvage, sorting, and verified reinstallation

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u500))
(define-constant err-not-found (err u501))
(define-constant err-unauthorized (err u502))
(define-constant err-insufficient-funds (err u503))
(define-constant err-invalid-amount (err u504))
(define-constant err-bounty-closed (err u505))
(define-constant err-already-claimed (err u506))
(define-constant err-not-approved (err u507))

;; Data Variables
(define-data-var bounty-nonce uint u0)
(define-data-var claim-nonce uint u0)

;; Data Maps
(define-map bounty-programs
  { bounty-id: uint }
  {
    program-name: (string-ascii 100),
    sponsor: principal,
    material-type: (string-ascii 100),
    target-weight-kg: uint,
    reward-per-kg: uint,
    total-fund: uint,
    remaining-fund: uint,
    start-date: uint,
    end-date: uint,
    quality-threshold: uint,
    is-active: bool,
    total-collected: uint
  }
)

(define-map salvage-claims
  { claim-id: uint }
  {
    bounty-id: uint,
    claimer: principal,
    weight-kg: uint,
    quality-rating: uint,
    salvage-location: (string-ascii 100),
    documentation: (string-ascii 200),
    claim-date: uint,
    verification-status: (string-ascii 20),
    verifier: (optional principal),
    reward-amount: uint,
    paid: bool
  }
)

(define-map sorting-operations
  { operation-id: uint }
  {
    operator: principal,
    facility: (string-ascii 100),
    materials-processed: uint,
    contamination-rate: uint,
    operation-date: uint,
    efficiency-score: uint,
    reward-earned: uint
  }
)

(define-map reinstallation-verifications
  { verification-id: uint }
  {
    material-id: uint,
    installer: principal,
    installation-location: (string-ascii 100),
    installation-date: uint,
    quality-certification: (string-ascii 100),
    verified: bool,
    verifier: (optional principal),
    bonus-reward: uint
  }
)

(define-map operator-stats
  { operator: principal }
  {
    total-claims: uint,
    total-weight-salvaged: uint,
    total-rewards-earned: uint,
    average-quality: uint,
    successful-verifications: uint
  }
)

;; Private Functions
(define-private (calculate-reward (weight uint) (rate uint))
  (* weight rate)
)

(define-private (update-operator-stats
  (operator principal)
  (weight uint)
  (reward uint)
  (quality uint)
)
  (let (
    (current-stats (default-to
      { total-claims: u0, total-weight-salvaged: u0, total-rewards-earned: u0, average-quality: u0, successful-verifications: u0 }
      (map-get? operator-stats { operator: operator })
    ))
  )
    (map-set operator-stats
      { operator: operator }
      {
        total-claims: (+ (get total-claims current-stats) u1),
        total-weight-salvaged: (+ (get total-weight-salvaged current-stats) weight),
        total-rewards-earned: (+ (get total-rewards-earned current-stats) reward),
        average-quality: (/ (+ (* (get average-quality current-stats) (get total-claims current-stats)) quality)
                            (+ (get total-claims current-stats) u1)),
        successful-verifications: (get successful-verifications current-stats)
      }
    )
  )
)

;; Public Functions - Bounty Management
(define-public (create-bounty-program
  (program-name (string-ascii 100))
  (material-type (string-ascii 100))
  (target-weight-kg uint)
  (reward-per-kg uint)
  (total-fund uint)
  (end-date uint)
  (quality-threshold uint)
)
  (let (
    (bounty-id (var-get bounty-nonce))
  )
    (asserts! (> total-fund u0) err-invalid-amount)
    (asserts! (> reward-per-kg u0) err-invalid-amount)
    (asserts! (> target-weight-kg u0) err-invalid-amount)
    (asserts! (<= quality-threshold u100) err-invalid-amount)
    (asserts! (> end-date stacks-block-height) err-invalid-amount)
    
    (map-set bounty-programs
      { bounty-id: bounty-id }
      {
        program-name: program-name,
        sponsor: tx-sender,
        material-type: material-type,
        target-weight-kg: target-weight-kg,
        reward-per-kg: reward-per-kg,
        total-fund: total-fund,
        remaining-fund: total-fund,
        start-date: stacks-block-height,
        end-date: end-date,
        quality-threshold: quality-threshold,
        is-active: true,
        total-collected: u0
      }
    )
    
    (var-set bounty-nonce (+ bounty-id u1))
    (ok bounty-id)
  )
)

(define-public (submit-salvage-claim
  (bounty-id uint)
  (weight-kg uint)
  (quality-rating uint)
  (salvage-location (string-ascii 100))
  (documentation (string-ascii 200))
)
  (let (
    (bounty (unwrap! (map-get? bounty-programs { bounty-id: bounty-id }) err-not-found))
    (claim-id (var-get claim-nonce))
    (potential-reward (calculate-reward weight-kg (get reward-per-kg bounty)))
  )
    (asserts! (get is-active bounty) err-bounty-closed)
    (asserts! (<= stacks-block-height (get end-date bounty)) err-bounty-closed)
    (asserts! (>= quality-rating (get quality-threshold bounty)) err-invalid-amount)
    (asserts! (<= quality-rating u100) err-invalid-amount)
    (asserts! (> weight-kg u0) err-invalid-amount)
    (asserts! (<= potential-reward (get remaining-fund bounty)) err-insufficient-funds)
    
    (map-set salvage-claims
      { claim-id: claim-id }
      {
        bounty-id: bounty-id,
        claimer: tx-sender,
        weight-kg: weight-kg,
        quality-rating: quality-rating,
        salvage-location: salvage-location,
        documentation: documentation,
        claim-date: stacks-block-height,
        verification-status: "pending",
        verifier: none,
        reward-amount: potential-reward,
        paid: false
      }
    )
    
    (var-set claim-nonce (+ claim-id u1))
    (ok claim-id)
  )
)

(define-public (verify-salvage-claim (claim-id uint) (approved bool))
  (let (
    (claim (unwrap! (map-get? salvage-claims { claim-id: claim-id }) err-not-found))
    (bounty (unwrap! (map-get? bounty-programs { bounty-id: (get bounty-id claim) }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get sponsor bounty)) err-unauthorized)
    
    (if approved
      (begin
        (map-set salvage-claims
          { claim-id: claim-id }
          (merge claim {
            verification-status: "approved",
            verifier: (some tx-sender)
          })
        )
        
        (map-set bounty-programs
          { bounty-id: (get bounty-id claim) }
          (merge bounty {
            remaining-fund: (- (get remaining-fund bounty) (get reward-amount claim)),
            total-collected: (+ (get total-collected bounty) (get weight-kg claim))
          })
        )
        
        (update-operator-stats
          (get claimer claim)
          (get weight-kg claim)
          (get reward-amount claim)
          (get quality-rating claim)
        )
        
        (ok true)
      )
      (begin
        (map-set salvage-claims
          { claim-id: claim-id }
          (merge claim {
            verification-status: "rejected",
            verifier: (some tx-sender)
          })
        )
        (ok false)
      )
    )
  )
)

(define-public (pay-claim-reward (claim-id uint))
  (let (
    (claim (unwrap! (map-get? salvage-claims { claim-id: claim-id }) err-not-found))
  )
    (asserts! (is-eq (get verification-status claim) "approved") err-not-approved)
    (asserts! (not (get paid claim)) err-already-claimed)
    (asserts! (is-eq tx-sender (get claimer claim)) err-unauthorized)
    
    (map-set salvage-claims
      { claim-id: claim-id }
      (merge claim { paid: true })
    )
    
    (ok (get reward-amount claim))
  )
)

(define-public (record-sorting-operation
  (facility (string-ascii 100))
  (materials-processed uint)
  (contamination-rate uint)
  (efficiency-score uint)
)
  (let (
    (operation-id (var-get claim-nonce))
    (reward (/ materials-processed u10))
  )
    (asserts! (> materials-processed u0) err-invalid-amount)
    (asserts! (<= contamination-rate u100) err-invalid-amount)
    (asserts! (<= efficiency-score u100) err-invalid-amount)
    
    (map-set sorting-operations
      { operation-id: operation-id }
      {
        operator: tx-sender,
        facility: facility,
        materials-processed: materials-processed,
        contamination-rate: contamination-rate,
        operation-date: stacks-block-height,
        efficiency-score: efficiency-score,
        reward-earned: reward
      }
    )
    
    (var-set claim-nonce (+ operation-id u1))
    (ok { operation-id: operation-id, reward: reward })
  )
)

(define-public (verify-reinstallation
  (material-id uint)
  (installation-location (string-ascii 100))
  (quality-certification (string-ascii 100))
  (bonus-reward uint)
)
  (let (
    (verification-id (var-get claim-nonce))
  )
    (asserts! (> bonus-reward u0) err-invalid-amount)
    
    (map-set reinstallation-verifications
      { verification-id: verification-id }
      {
        material-id: material-id,
        installer: tx-sender,
        installation-location: installation-location,
        installation-date: stacks-block-height,
        quality-certification: quality-certification,
        verified: true,
        verifier: (some tx-sender),
        bonus-reward: bonus-reward
      }
    )
    
    (var-set claim-nonce (+ verification-id u1))
    (ok verification-id)
  )
)

(define-public (close-bounty-program (bounty-id uint))
  (let (
    (bounty (unwrap! (map-get? bounty-programs { bounty-id: bounty-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get sponsor bounty)) err-unauthorized)
    
    (map-set bounty-programs
      { bounty-id: bounty-id }
      (merge bounty { is-active: false })
    )
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-bounty-program (bounty-id uint))
  (map-get? bounty-programs { bounty-id: bounty-id })
)

(define-read-only (get-salvage-claim (claim-id uint))
  (map-get? salvage-claims { claim-id: claim-id })
)

(define-read-only (get-sorting-operation (operation-id uint))
  (map-get? sorting-operations { operation-id: operation-id })
)

(define-read-only (get-reinstallation-verification (verification-id uint))
  (map-get? reinstallation-verifications { verification-id: verification-id })
)

(define-read-only (get-operator-stats (operator principal))
  (map-get? operator-stats { operator: operator })
)

(define-read-only (get-bounty-nonce)
  (ok (var-get bounty-nonce))
)

(define-read-only (get-claim-nonce)
  (ok (var-get claim-nonce))
)

;; title: deconstruction-bounties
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

