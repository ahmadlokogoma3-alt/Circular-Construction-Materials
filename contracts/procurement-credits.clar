;; Procurement Credits Smart Contract
;; Issues and manages credits for sustainable procurement and circularity targets

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u400))
(define-constant err-not-found (err u401))
(define-constant err-unauthorized (err u402))
(define-constant err-insufficient-credits (err u403))
(define-constant err-invalid-amount (err u404))
(define-constant err-target-not-met (err u405))
(define-constant err-already-claimed (err u406))

;; Data Variables
(define-data-var target-nonce uint u0)
(define-data-var credit-issuance-nonce uint u0)
(define-data-var credit-exchange-rate uint u100)

;; Data Maps
(define-map credit-balances
  { holder: principal }
  { balance: uint }
)

(define-map circularity-targets
  { target-id: uint }
  {
    project-name: (string-ascii 100),
    project-manager: principal,
    target-recycled-percentage: uint,
    target-reuse-percentage: uint,
    target-diversion-rate: uint,
    target-deadline: uint,
    credits-reward: uint,
    achieved: bool,
    claimed: bool,
    verification-date: uint
  }
)

(define-map credit-issuances
  { issuance-id: uint }
  {
    recipient: principal,
    amount: uint,
    reason: (string-ascii 200),
    issuance-date: uint,
    issuer: principal,
    target-id: (optional uint)
  }
)

(define-map credit-transfers
  { transfer-id: uint, from: principal, to: principal }
  {
    amount: uint,
    transfer-date: uint,
    notes: (string-ascii 100)
  }
)

(define-map project-achievements
  { project-id: uint }
  {
    recycled-percentage: uint,
    reuse-percentage: uint,
    diversion-rate: uint,
    total-credits-earned: uint,
    submission-date: uint
  }
)

(define-map credit-redemptions
  { redemption-id: uint }
  {
    redeemer: principal,
    amount: uint,
    redemption-date: uint,
    purpose: (string-ascii 200)
  }
)

;; Private Functions
(define-private (get-balance (holder principal))
  (default-to u0 (get balance (map-get? credit-balances { holder: holder })))
)

(define-private (set-balance (holder principal) (new-balance uint))
  (map-set credit-balances { holder: holder } { balance: new-balance })
)

;; Public Functions - Target Management
(define-public (create-circularity-target
  (project-name (string-ascii 100))
  (target-recycled-percentage uint)
  (target-reuse-percentage uint)
  (target-diversion-rate uint)
  (target-deadline uint)
  (credits-reward uint)
)
  (let (
    (target-id (var-get target-nonce))
  )
    (asserts! (<= target-recycled-percentage u100) err-invalid-amount)
    (asserts! (<= target-reuse-percentage u100) err-invalid-amount)
    (asserts! (<= target-diversion-rate u100) err-invalid-amount)
    (asserts! (> target-deadline stacks-block-height) err-invalid-amount)
    (asserts! (> credits-reward u0) err-invalid-amount)
    
    (map-set circularity-targets
      { target-id: target-id }
      {
        project-name: project-name,
        project-manager: tx-sender,
        target-recycled-percentage: target-recycled-percentage,
        target-reuse-percentage: target-reuse-percentage,
        target-diversion-rate: target-diversion-rate,
        target-deadline: target-deadline,
        credits-reward: credits-reward,
        achieved: false,
        claimed: false,
        verification-date: u0
      }
    )
    
    (var-set target-nonce (+ target-id u1))
    (ok target-id)
  )
)

(define-public (submit-achievement
  (target-id uint)
  (recycled-percentage uint)
  (reuse-percentage uint)
  (diversion-rate uint)
)
  (let (
    (target (unwrap! (map-get? circularity-targets { target-id: target-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get project-manager target)) err-unauthorized)
    (asserts! (not (get claimed target)) err-already-claimed)
    (asserts! (<= recycled-percentage u100) err-invalid-amount)
    (asserts! (<= reuse-percentage u100) err-invalid-amount)
    (asserts! (<= diversion-rate u100) err-invalid-amount)
    
    (let (
      (target-met (and
        (>= recycled-percentage (get target-recycled-percentage target))
        (>= reuse-percentage (get target-reuse-percentage target))
        (>= diversion-rate (get target-diversion-rate target))
      ))
    )
      (if target-met
        (begin
          (map-set circularity-targets
            { target-id: target-id }
            (merge target { achieved: true, verification-date: stacks-block-height })
          )
          
          (map-set project-achievements
            { project-id: target-id }
            {
              recycled-percentage: recycled-percentage,
              reuse-percentage: reuse-percentage,
              diversion-rate: diversion-rate,
              total-credits-earned: (get credits-reward target),
              submission-date: stacks-block-height
            }
          )
          (ok true)
        )
        err-target-not-met
      )
    )
  )
)

(define-public (claim-credits (target-id uint))
  (let (
    (target (unwrap! (map-get? circularity-targets { target-id: target-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get project-manager target)) err-unauthorized)
    (asserts! (get achieved target) err-target-not-met)
    (asserts! (not (get claimed target)) err-already-claimed)
    
    (let (
      (credits-amount (get credits-reward target))
      (current-balance (get-balance tx-sender))
    )
      (map-set circularity-targets
        { target-id: target-id }
        (merge target { claimed: true })
      )
      
      (set-balance tx-sender (+ current-balance credits-amount))
      
      (let (
        (issuance-id (var-get credit-issuance-nonce))
      )
        (map-set credit-issuances
          { issuance-id: issuance-id }
          {
            recipient: tx-sender,
            amount: credits-amount,
            reason: "Circularity target achievement",
            issuance-date: stacks-block-height,
            issuer: contract-owner,
            target-id: (some target-id)
          }
        )
        (var-set credit-issuance-nonce (+ issuance-id u1))
      )
      
      (ok credits-amount)
    )
  )
)

(define-public (transfer-credits (recipient principal) (amount uint) (notes (string-ascii 100)))
  (let (
    (sender-balance (get-balance tx-sender))
  )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= sender-balance amount) err-insufficient-credits)
    
    (set-balance tx-sender (- sender-balance amount))
    (set-balance recipient (+ (get-balance recipient) amount))
    
    (ok true)
  )
)

(define-public (issue-credits
  (recipient principal)
  (amount uint)
  (reason (string-ascii 200))
)
  (let (
    (issuance-id (var-get credit-issuance-nonce))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount u0) err-invalid-amount)
    
    (set-balance recipient (+ (get-balance recipient) amount))
    
    (map-set credit-issuances
      { issuance-id: issuance-id }
      {
        recipient: recipient,
        amount: amount,
        reason: reason,
        issuance-date: stacks-block-height,
        issuer: tx-sender,
        target-id: none
      }
    )
    
    (var-set credit-issuance-nonce (+ issuance-id u1))
    (ok issuance-id)
  )
)

(define-public (redeem-credits (amount uint) (purpose (string-ascii 200)))
  (let (
    (current-balance (get-balance tx-sender))
  )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= current-balance amount) err-insufficient-credits)
    
    (set-balance tx-sender (- current-balance amount))
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-credit-balance (holder principal))
  (ok (get-balance holder))
)

(define-read-only (get-target (target-id uint))
  (map-get? circularity-targets { target-id: target-id })
)

(define-read-only (get-issuance (issuance-id uint))
  (map-get? credit-issuances { issuance-id: issuance-id })
)

(define-read-only (get-project-achievement (project-id uint))
  (map-get? project-achievements { project-id: project-id })
)

(define-read-only (get-target-nonce)
  (ok (var-get target-nonce))
)

(define-read-only (get-issuance-nonce)
  (ok (var-get credit-issuance-nonce))
)

(define-read-only (get-exchange-rate)
  (ok (var-get credit-exchange-rate))
)

;; title: procurement-credits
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

