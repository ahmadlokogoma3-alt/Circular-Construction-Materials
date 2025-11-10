;; Material Passport Smart Contract
;; Tracks construction material composition, provenance, recyclability, and ownership

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-rating (err u104))
(define-constant err-invalid-transfer (err u105))

;; Data Variables
(define-data-var passport-nonce uint u0)

;; Data Maps
(define-map material-passports
  { passport-id: uint }
  {
    material-name: (string-ascii 100),
    composition: (string-ascii 200),
    manufacturer: principal,
    current-owner: principal,
    manufacture-date: uint,
    recyclability-rating: uint,
    carbon-footprint: uint,
    origin-location: (string-ascii 100),
    weight-kg: uint,
    material-category: (string-ascii 50),
    certifications: (string-ascii 200),
    is-active: bool
  }
)

(define-map ownership-history
  { passport-id: uint, transfer-index: uint }
  {
    from-owner: principal,
    to-owner: principal,
    transfer-date: uint,
    transfer-reason: (string-ascii 100)
  }
)

(define-map transfer-counts
  { passport-id: uint }
  { count: uint }
)

(define-map owner-passport-count
  { owner: principal }
  { count: uint }
)

;; Private Functions
(define-private (increment-owner-count (owner principal))
  (let (
    (current-count (default-to { count: u0 } (map-get? owner-passport-count { owner: owner })))
  )
    (map-set owner-passport-count
      { owner: owner }
      { count: (+ (get count current-count) u1) }
    )
  )
)

(define-private (decrement-owner-count (owner principal))
  (let (
    (current-count (default-to { count: u0 } (map-get? owner-passport-count { owner: owner })))
  )
    (if (> (get count current-count) u0)
      (map-set owner-passport-count
        { owner: owner }
        { count: (- (get count current-count) u1) }
      )
      false
    )
  )
)

;; Public Functions
(define-public (register-material
  (material-name (string-ascii 100))
  (composition (string-ascii 200))
  (recyclability-rating uint)
  (carbon-footprint uint)
  (origin-location (string-ascii 100))
  (weight-kg uint)
  (material-category (string-ascii 50))
  (certifications (string-ascii 200))
)
  (let (
    (passport-id (var-get passport-nonce))
  )
    (asserts! (<= recyclability-rating u100) err-invalid-rating)
    (asserts! (is-none (map-get? material-passports { passport-id: passport-id })) err-already-exists)
    
    (map-set material-passports
      { passport-id: passport-id }
      {
        material-name: material-name,
        composition: composition,
        manufacturer: tx-sender,
        current-owner: tx-sender,
        manufacture-date: stacks-block-height,
        recyclability-rating: recyclability-rating,
        carbon-footprint: carbon-footprint,
        origin-location: origin-location,
        weight-kg: weight-kg,
        material-category: material-category,
        certifications: certifications,
        is-active: true
      }
    )
    
    (map-set transfer-counts { passport-id: passport-id } { count: u0 })
    (increment-owner-count tx-sender)
    (var-set passport-nonce (+ passport-id u1))
    (ok passport-id)
  )
)

(define-public (transfer-ownership
  (passport-id uint)
  (new-owner principal)
  (transfer-reason (string-ascii 100))
)
  (let (
    (passport (unwrap! (map-get? material-passports { passport-id: passport-id }) err-not-found))
    (transfer-count-data (default-to { count: u0 } (map-get? transfer-counts { passport-id: passport-id })))
    (transfer-index (get count transfer-count-data))
  )
    (asserts! (is-eq tx-sender (get current-owner passport)) err-unauthorized)
    (asserts! (get is-active passport) err-invalid-transfer)
    (asserts! (not (is-eq tx-sender new-owner)) err-invalid-transfer)
    
    (map-set ownership-history
      { passport-id: passport-id, transfer-index: transfer-index }
      {
        from-owner: tx-sender,
        to-owner: new-owner,
        transfer-date: stacks-block-height,
        transfer-reason: transfer-reason
      }
    )
    
    (map-set material-passports
      { passport-id: passport-id }
      (merge passport { current-owner: new-owner })
    )
    
    (map-set transfer-counts
      { passport-id: passport-id }
      { count: (+ transfer-index u1) }
    )
    
    (decrement-owner-count tx-sender)
    (increment-owner-count new-owner)
    (ok true)
  )
)

(define-public (update-recyclability-rating
  (passport-id uint)
  (new-rating uint)
)
  (let (
    (passport (unwrap! (map-get? material-passports { passport-id: passport-id }) err-not-found))
  )
    (asserts! (or (is-eq tx-sender (get manufacturer passport)) (is-eq tx-sender contract-owner)) err-unauthorized)
    (asserts! (<= new-rating u100) err-invalid-rating)
    
    (map-set material-passports
      { passport-id: passport-id }
      (merge passport { recyclability-rating: new-rating })
    )
    (ok true)
  )
)

(define-public (deactivate-passport (passport-id uint))
  (let (
    (passport (unwrap! (map-get? material-passports { passport-id: passport-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get current-owner passport)) err-unauthorized)
    
    (map-set material-passports
      { passport-id: passport-id }
      (merge passport { is-active: false })
    )
    (ok true)
  )
)

(define-public (reactivate-passport (passport-id uint))
  (let (
    (passport (unwrap! (map-get? material-passports { passport-id: passport-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get current-owner passport)) err-unauthorized)
    
    (map-set material-passports
      { passport-id: passport-id }
      (merge passport { is-active: true })
    )
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-passport (passport-id uint))
  (map-get? material-passports { passport-id: passport-id })
)

(define-read-only (get-transfer-history (passport-id uint) (transfer-index uint))
  (map-get? ownership-history { passport-id: passport-id, transfer-index: transfer-index })
)

(define-read-only (get-transfer-count (passport-id uint))
  (default-to { count: u0 } (map-get? transfer-counts { passport-id: passport-id }))
)

(define-read-only (get-owner-passport-count (owner principal))
  (default-to { count: u0 } (map-get? owner-passport-count { owner: owner }))
)

(define-read-only (get-current-nonce)
  (ok (var-get passport-nonce))
)

(define-read-only (is-passport-owner (passport-id uint) (address principal))
  (match (map-get? material-passports { passport-id: passport-id })
    passport (ok (is-eq address (get current-owner passport)))
    (ok false)
  )
)

;; title: material-passport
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

