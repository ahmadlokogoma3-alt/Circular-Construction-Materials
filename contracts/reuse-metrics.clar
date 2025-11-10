;; Reuse Metrics Smart Contract
;; Tracks material flows, diversion from landfills, and circularity calculations

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-not-found (err u301))
(define-constant err-unauthorized (err u302))
(define-constant err-invalid-data (err u303))
(define-constant err-already-recorded (err u304))

;; Data Variables
(define-data-var metric-nonce uint u0)
(define-data-var project-nonce uint u0)

;; Data Maps
(define-map material-flows
  { flow-id: uint }
  {
    material-type: (string-ascii 100),
    source-project: (string-ascii 100),
    destination-project: (string-ascii 100),
    weight-kg: uint,
    flow-type: (string-ascii 50),
    flow-date: uint,
    recorder: principal,
    verified: bool
  }
)

(define-map diversion-records
  { record-id: uint }
  {
    material-type: (string-ascii 100),
    diverted-weight: uint,
    landfill-avoided: uint,
    virgin-displaced: uint,
    diversion-date: uint,
    facility: (string-ascii 100),
    recorder: principal
  }
)

(define-map project-circularity
  { project-id: uint }
  {
    project-name: (string-ascii 100),
    project-manager: principal,
    total-materials: uint,
    recycled-content: uint,
    reused-materials: uint,
    virgin-materials: uint,
    waste-generated: uint,
    waste-diverted: uint,
    circularity-score: uint,
    start-date: uint,
    end-date: uint
  }
)

(define-map material-lifecycle-tracking
  { material-id: uint, lifecycle-stage: uint }
  {
    stage-name: (string-ascii 50),
    location: (string-ascii 100),
    timestamp: uint,
    weight-kg: uint,
    condition-rating: uint,
    notes: (string-ascii 200)
  }
)

(define-map aggregate-metrics
  { metric-type: (string-ascii 50) }
  {
    total-value: uint,
    last-updated: uint,
    data-points: uint
  }
)

;; Private Functions
(define-private (calculate-circularity-score
  (recycled uint)
  (reused uint)
  (virgin uint)
  (waste-diverted uint)
  (total-waste uint)
)
  (let (
    (circular-materials (+ recycled reused))
    (total-materials (+ circular-materials virgin))
    (diversion-rate (if (> total-waste u0)
      (/ (* waste-diverted u100) total-waste)
      u0
    ))
    (circular-rate (if (> total-materials u0)
      (/ (* circular-materials u100) total-materials)
      u0
    ))
  )
    (/ (+ circular-rate diversion-rate) u2)
  )
)

(define-private (update-aggregate-metric-internal (metric-type (string-ascii 50)) (value uint))
  (let (
    (current-metric (default-to
      { total-value: u0, last-updated: u0, data-points: u0 }
      (map-get? aggregate-metrics { metric-type: metric-type })
    ))
  )
    (map-set aggregate-metrics
      { metric-type: metric-type }
      {
        total-value: (+ (get total-value current-metric) value),
        last-updated: stacks-block-height,
        data-points: (+ (get data-points current-metric) u1)
      }
    )
  )
)

;; Public Functions
(define-public (record-material-flow
  (material-type (string-ascii 100))
  (source-project (string-ascii 100))
  (destination-project (string-ascii 100))
  (weight-kg uint)
  (flow-type (string-ascii 50))
)
  (let (
    (flow-id (var-get metric-nonce))
  )
    (asserts! (> weight-kg u0) err-invalid-data)
    
    (map-set material-flows
      { flow-id: flow-id }
      {
        material-type: material-type,
        source-project: source-project,
        destination-project: destination-project,
        weight-kg: weight-kg,
        flow-type: flow-type,
        flow-date: stacks-block-height,
        recorder: tx-sender,
        verified: false
      }
    )
    
    (var-set metric-nonce (+ flow-id u1))
    (ok flow-id)
  )
)

(define-public (record-diversion
  (material-type (string-ascii 100))
  (diverted-weight uint)
  (landfill-avoided uint)
  (virgin-displaced uint)
  (facility (string-ascii 100))
)
  (let (
    (record-id (var-get metric-nonce))
  )
    (asserts! (> diverted-weight u0) err-invalid-data)
    (asserts! (>= diverted-weight landfill-avoided) err-invalid-data)
    
    (map-set diversion-records
      { record-id: record-id }
      {
        material-type: material-type,
        diverted-weight: diverted-weight,
        landfill-avoided: landfill-avoided,
        virgin-displaced: virgin-displaced,
        diversion-date: stacks-block-height,
        facility: facility,
        recorder: tx-sender
      }
    )
    
    (update-aggregate-metric-internal "total-diverted" diverted-weight)
    (update-aggregate-metric-internal "landfill-avoided" landfill-avoided)
    (update-aggregate-metric-internal "virgin-displaced" virgin-displaced)
    
    (var-set metric-nonce (+ record-id u1))
    (ok record-id)
  )
)

(define-public (create-project-circularity-report
  (project-name (string-ascii 100))
  (total-materials uint)
  (recycled-content uint)
  (reused-materials uint)
  (virgin-materials uint)
  (waste-generated uint)
  (waste-diverted uint)
  (start-date uint)
  (end-date uint)
)
  (let (
    (project-id (var-get project-nonce))
    (circularity-score (calculate-circularity-score
      recycled-content
      reused-materials
      virgin-materials
      waste-diverted
      waste-generated
    ))
  )
    (asserts! (is-eq total-materials (+ (+ recycled-content reused-materials) virgin-materials)) err-invalid-data)
    (asserts! (<= waste-diverted waste-generated) err-invalid-data)
    (asserts! (< start-date end-date) err-invalid-data)
    
    (map-set project-circularity
      { project-id: project-id }
      {
        project-name: project-name,
        project-manager: tx-sender,
        total-materials: total-materials,
        recycled-content: recycled-content,
        reused-materials: reused-materials,
        virgin-materials: virgin-materials,
        waste-generated: waste-generated,
        waste-diverted: waste-diverted,
        circularity-score: circularity-score,
        start-date: start-date,
        end-date: end-date
      }
    )
    
    (var-set project-nonce (+ project-id u1))
    (ok { project-id: project-id, circularity-score: circularity-score })
  )
)

(define-public (track-material-lifecycle
  (material-id uint)
  (lifecycle-stage uint)
  (stage-name (string-ascii 50))
  (location (string-ascii 100))
  (weight-kg uint)
  (condition-rating uint)
  (notes (string-ascii 200))
)
  (begin
    (asserts! (<= condition-rating u100) err-invalid-data)
    (asserts! (> weight-kg u0) err-invalid-data)
    
    (map-set material-lifecycle-tracking
      { material-id: material-id, lifecycle-stage: lifecycle-stage }
      {
        stage-name: stage-name,
        location: location,
        timestamp: stacks-block-height,
        weight-kg: weight-kg,
        condition-rating: condition-rating,
        notes: notes
      }
    )
    (ok true)
  )
)

(define-public (update-aggregate-metric (metric-type (string-ascii 50)) (value uint))
  (let (
    (current-metric (default-to
      { total-value: u0, last-updated: u0, data-points: u0 }
      (map-get? aggregate-metrics { metric-type: metric-type })
    ))
  )
    (map-set aggregate-metrics
      { metric-type: metric-type }
      {
        total-value: (+ (get total-value current-metric) value),
        last-updated: stacks-block-height,
        data-points: (+ (get data-points current-metric) u1)
      }
    )
    (ok true)
  )
)

(define-public (verify-flow (flow-id uint))
  (let (
    (flow (unwrap! (map-get? material-flows { flow-id: flow-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set material-flows
      { flow-id: flow-id }
      (merge flow { verified: true })
    )
    (ok true)
  )
)

;; Read-only Functions
(define-read-only (get-material-flow (flow-id uint))
  (map-get? material-flows { flow-id: flow-id })
)

(define-read-only (get-diversion-record (record-id uint))
  (map-get? diversion-records { record-id: record-id })
)

(define-read-only (get-project-circularity (project-id uint))
  (map-get? project-circularity { project-id: project-id })
)

(define-read-only (get-lifecycle-stage (material-id uint) (lifecycle-stage uint))
  (map-get? material-lifecycle-tracking { material-id: material-id, lifecycle-stage: lifecycle-stage })
)

(define-read-only (get-aggregate-metric (metric-type (string-ascii 50)))
  (map-get? aggregate-metrics { metric-type: metric-type })
)

(define-read-only (calculate-diversion-rate (diverted uint) (total uint))
  (if (> total u0)
    (ok (/ (* diverted u100) total))
    (ok u0)
  )
)

(define-read-only (get-metric-nonce)
  (ok (var-get metric-nonce))
)

(define-read-only (get-project-nonce)
  (ok (var-get project-nonce))
)

;; title: reuse-metrics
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

