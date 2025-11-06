;; title: batching-engine
;; version: 1.0.0
;; summary: Batches micro-decisions into a single daily review
;; description: Smart contract that aggregates small decisions into batches for efficient
;;              processing, reducing cognitive load and decision fatigue.

;; Error constants
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_NOT_FOUND (err u201))
(define-constant ERR_INVALID_INPUT (err u202))
(define-constant ERR_BATCH_NOT_FOUND (err u203))
(define-constant ERR_EMPTY_QUEUE (err u204))
(define-constant ERR_BATCH_ALREADY_PROCESSED (err u205))
(define-constant ERR_DECISION_NOT_FOUND (err u206))
(define-constant ERR_INVALID_STATUS (err u207))

;; Contract constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant MAX_DECISION_LENGTH u500)
(define-constant MAX_BATCH_SIZE u50)
(define-constant MAX_DESCRIPTION_LENGTH u200)
(define-constant MAX_NOTES_LENGTH u300)

;; Decision status constants
(define-constant STATUS_PENDING "pending")
(define-constant STATUS_APPROVED "approved")
(define-constant STATUS_REJECTED "rejected")
(define-constant STATUS_DEFERRED "deferred")

;; Data variables
(define-data-var decision-counter uint u0)
(define-data-var batch-counter uint u0)
(define-data-var total-decisions-processed uint u0)
(define-data-var total-batches-created uint u0)

;; Map for storing queued decisions
(define-map decision-queue
  { decision-id: uint }
  {
    user: principal,
    decision-text: (string-ascii 500),
    category: (string-ascii 100),
    priority: uint,
    created-at: uint,
    status: (string-ascii 20),
    batch-id: (optional uint),
    notes: (string-ascii 300)
  }
)

;; Map for storing batch sessions
(define-map batch-sessions
  { batch-id: uint }
  {
    user: principal,
    created-at: uint,
    processed-at: (optional uint),
    decision-count: uint,
    decisions-approved: uint,
    decisions-rejected: uint,
    decisions-deferred: uint,
    status: (string-ascii 20),
    description: (string-ascii 200)
  }
)

;; Map to track user's pending decisions
(define-map user-pending-decisions
  { user: principal }
  { decision-ids: (list 100 uint), count: uint }
)

;; Map to track user's batches
(define-map user-batches
  { user: principal }
  { batch-ids: (list 50 uint), total-batches: uint }
)

;; Map to track batch decisions
(define-map batch-decision-list
  { batch-id: uint }
  { decision-ids: (list 50 uint) }
)

;; Map for user statistics
(define-map user-batch-stats
  { user: principal }
  {
    total-decisions: uint,
    total-batches: uint,
    last-batch-at: uint,
    pending-decisions: uint,
    processed-decisions: uint
  }
)

;; Public function to queue a new decision
(define-public (queue-decision (decision-text (string-ascii 500))
                              (category (string-ascii 100))
                              (priority uint)
                              (notes (string-ascii 300)))
  (let
    (
      (caller tx-sender)
      (new-decision-id (+ (var-get decision-counter) u1))
      (current-block burn-block-height)
    )
    ;; Input validation
    (asserts! (> (len decision-text) u0) ERR_INVALID_INPUT)
    (asserts! (<= (len decision-text) MAX_DECISION_LENGTH) ERR_INVALID_INPUT)
    (asserts! (<= (len category) u100) ERR_INVALID_INPUT)
    (asserts! (<= (len notes) MAX_NOTES_LENGTH) ERR_INVALID_INPUT)
    (asserts! (and (>= priority u1) (<= priority u10)) ERR_INVALID_INPUT)
    
    ;; Create the decision entry
    (map-set decision-queue
      { decision-id: new-decision-id }
      {
        user: caller,
        decision-text: decision-text,
        category: category,
        priority: priority,
        created-at: current-block,
        status: STATUS_PENDING,
        batch-id: none,
        notes: notes
      }
    )
    
    ;; Update user's pending decisions list
    (update-user-pending-list caller new-decision-id)
    
    ;; Update user statistics
    (update-user-stats-on-queue caller)
    
    ;; Increment counter
    (var-set decision-counter new-decision-id)
    
    (ok new-decision-id)
  )
)

;; Public function to create a new batch session
(define-public (create-batch (description (string-ascii 200)))
  (let
    (
      (caller tx-sender)
      (new-batch-id (+ (var-get batch-counter) u1))
      (current-block burn-block-height)
      (pending-decisions (get-user-pending-decisions caller))
    )
    ;; Validate user has pending decisions
    (asserts! (> (get count pending-decisions) u0) ERR_EMPTY_QUEUE)
    (asserts! (<= (len description) MAX_DESCRIPTION_LENGTH) ERR_INVALID_INPUT)
    
    ;; Create batch session
    (map-set batch-sessions
      { batch-id: new-batch-id }
      {
        user: caller,
        created-at: current-block,
        processed-at: none,
        decision-count: (get count pending-decisions),
        decisions-approved: u0,
        decisions-rejected: u0,
        decisions-deferred: u0,
        status: STATUS_PENDING,
        description: description
      }
    )
    
    ;; Assign pending decisions to this batch
    (assign-decisions-to-batch caller new-batch-id (get decision-ids pending-decisions))
    
    ;; Update user batches
    (update-user-batch-list caller new-batch-id)
    
    ;; Increment counter
    (var-set batch-counter new-batch-id)
    (var-set total-batches-created (+ (var-get total-batches-created) u1))
    
    (ok new-batch-id)
  )
)

;; Public function to process a decision in a batch
(define-public (process-decision (decision-id uint) 
                                (decision-status (string-ascii 20))
                                (notes (string-ascii 300)))
  (let
    (
      (caller tx-sender)
      (decision-data (unwrap! (map-get? decision-queue { decision-id: decision-id }) ERR_DECISION_NOT_FOUND))
    )
    ;; Validate caller owns this decision
    (asserts! (is-eq caller (get user decision-data)) ERR_UNAUTHORIZED)
    
    ;; Validate decision is pending
    (asserts! (is-eq (get status decision-data) STATUS_PENDING) ERR_BATCH_ALREADY_PROCESSED)
    
    ;; Validate status
    (asserts! (or (is-eq decision-status STATUS_APPROVED)
                  (or (is-eq decision-status STATUS_REJECTED)
                      (is-eq decision-status STATUS_DEFERRED))) ERR_INVALID_STATUS)
    
    ;; Update decision status
    (map-set decision-queue
      { decision-id: decision-id }
      (merge decision-data {
        status: decision-status,
        notes: notes
      })
    )
    
    ;; Update batch statistics if decision belongs to a batch
    (match (get batch-id decision-data)
      some-batch-id (update-batch-decision-stats some-batch-id decision-status)
      true
    )
    
    ;; Update global counter
    (var-set total-decisions-processed (+ (var-get total-decisions-processed) u1))
    
    (ok true)
  )
)

;; Public function to complete a batch session
(define-public (complete-batch (batch-id uint))
  (let
    (
      (caller tx-sender)
      (batch-data (unwrap! (map-get? batch-sessions { batch-id: batch-id }) ERR_BATCH_NOT_FOUND))
    )
    ;; Validate ownership
    (asserts! (is-eq caller (get user batch-data)) ERR_UNAUTHORIZED)
    
    ;; Validate batch is still pending
    (asserts! (is-eq (get status batch-data) STATUS_PENDING) ERR_BATCH_ALREADY_PROCESSED)
    
    ;; Mark batch as completed
    (map-set batch-sessions
      { batch-id: batch-id }
      (merge batch-data {
        processed-at: (some burn-block-height),
        status: "completed"
      })
    )
    
    ;; Update user statistics
    (update-user-stats-on-batch-complete caller)
    
    (ok true)
  )
)

;; Public function to update decision notes
(define-public (update-decision-notes (decision-id uint) (new-notes (string-ascii 300)))
  (let
    (
      (caller tx-sender)
      (decision-data (unwrap! (map-get? decision-queue { decision-id: decision-id }) ERR_DECISION_NOT_FOUND))
    )
    ;; Validate ownership
    (asserts! (is-eq caller (get user decision-data)) ERR_UNAUTHORIZED)
    (asserts! (<= (len new-notes) MAX_NOTES_LENGTH) ERR_INVALID_INPUT)
    
    ;; Update notes
    (map-set decision-queue
      { decision-id: decision-id }
      (merge decision-data { notes: new-notes })
    )
    
    (ok true)
  )
)

;; Read-only function to get decision details
(define-read-only (get-decision (decision-id uint))
  (map-get? decision-queue { decision-id: decision-id })
)

;; Read-only function to get batch details
(define-read-only (get-batch (batch-id uint))
  (map-get? batch-sessions { batch-id: batch-id })
)

;; Read-only function to get user's pending decisions
(define-read-only (get-user-pending-decisions (user principal))
  (default-to { decision-ids: (list), count: u0 } (map-get? user-pending-decisions { user: user }))
)

;; Read-only function to get user's batches
(define-read-only (get-user-batches (user principal))
  (default-to { batch-ids: (list), total-batches: u0 } (map-get? user-batches { user: user }))
)

;; Read-only function to get batch decision list
(define-read-only (get-batch-decisions (batch-id uint))
  (default-to { decision-ids: (list) } (map-get? batch-decision-list { batch-id: batch-id }))
)

;; Read-only function to get user batch statistics
(define-read-only (get-user-batch-stats (user principal))
  (map-get? user-batch-stats { user: user })
)

;; Read-only function to get pending count for user
(define-read-only (get-pending-count (user principal))
  (get count (get-user-pending-decisions user))
)

;; Read-only function to get contract statistics
(define-read-only (get-contract-stats)
  {
    total-decisions: (var-get decision-counter),
    total-batches: (var-get batch-counter),
    decisions-processed: (var-get total-decisions-processed),
    batches-created: (var-get total-batches-created)
  }
)

;; Read-only function to get batch summary
(define-read-only (get-batch-summary (batch-id uint))
  (let
    (
      (batch-data (map-get? batch-sessions { batch-id: batch-id }))
    )
    (match batch-data
      some-batch
        (some {
          batch-id: batch-id,
          user: (get user some-batch),
          decision-count: (get decision-count some-batch),
          approved: (get decisions-approved some-batch),
          rejected: (get decisions-rejected some-batch),
          deferred: (get decisions-deferred some-batch),
          status: (get status some-batch),
          created-at: (get created-at some-batch)
        })
      none
    )
  )
)

;; Private function to update user's pending decision list
(define-private (update-user-pending-list (user principal) (decision-id uint))
  (let
    (
      (existing-list (map-get? user-pending-decisions { user: user }))
    )
    (match existing-list
      some-list
        (map-set user-pending-decisions
          { user: user }
          {
            decision-ids: (unwrap-panic (as-max-len? (append (get decision-ids some-list) decision-id) u100)),
            count: (+ (get count some-list) u1)
          }
        )
      ;; Create new list
      (map-set user-pending-decisions
        { user: user }
        {
          decision-ids: (list decision-id),
          count: u1
        }
      )
    )
  )
)

;; Private function to update user batch list
(define-private (update-user-batch-list (user principal) (batch-id uint))
  (let
    (
      (existing-batches (map-get? user-batches { user: user }))
    )
    (match existing-batches
      some-batches
        (map-set user-batches
          { user: user }
          {
            batch-ids: (unwrap-panic (as-max-len? (append (get batch-ids some-batches) batch-id) u50)),
            total-batches: (+ (get total-batches some-batches) u1)
          }
        )
      ;; Create new entry
      (map-set user-batches
        { user: user }
        {
          batch-ids: (list batch-id),
          total-batches: u1
        }
      )
    )
  )
)

;; Private function to assign decisions to batch
(define-private (assign-decisions-to-batch (user principal) (batch-id uint) (decision-ids (list 100 uint)))
  (begin
    ;; Store decision list for batch
    (map-set batch-decision-list
      { batch-id: batch-id }
      { decision-ids: (unwrap-panic (as-max-len? decision-ids u50)) }
    )
    
    ;; Update each decision with batch-id
    (map update-decision-batch-id decision-ids)
    
    ;; Clear user's pending list
    (map-set user-pending-decisions
      { user: user }
      { decision-ids: (list), count: u0 }
    )
  )
)

;; Private helper to update decision batch-id
(define-private (update-decision-batch-id (decision-id uint))
  (let
    (
      (decision-data (unwrap-panic (map-get? decision-queue { decision-id: decision-id })))
    )
    (map-set decision-queue
      { decision-id: decision-id }
      (merge decision-data { batch-id: (some (var-get batch-counter)) })
    )
  )
)

;; Private function to update batch decision statistics
(define-private (update-batch-decision-stats (batch-id uint) (decision-status (string-ascii 20)))
  (let
    (
      (batch-data (unwrap-panic (map-get? batch-sessions { batch-id: batch-id })))
    )
    (if (is-eq decision-status STATUS_APPROVED)
      (map-set batch-sessions
        { batch-id: batch-id }
        (merge batch-data { decisions-approved: (+ (get decisions-approved batch-data) u1) })
      )
      (if (is-eq decision-status STATUS_REJECTED)
        (map-set batch-sessions
          { batch-id: batch-id }
          (merge batch-data { decisions-rejected: (+ (get decisions-rejected batch-data) u1) })
        )
        (map-set batch-sessions
          { batch-id: batch-id }
          (merge batch-data { decisions-deferred: (+ (get decisions-deferred batch-data) u1) })
        )
      )
    )
  )
)

;; Private function to update user stats on queue
(define-private (update-user-stats-on-queue (user principal))
  (let
    (
      (existing-stats (map-get? user-batch-stats { user: user }))
    )
    (match existing-stats
      some-stats
        (map-set user-batch-stats
          { user: user }
          (merge some-stats {
            total-decisions: (+ (get total-decisions some-stats) u1),
            pending-decisions: (+ (get pending-decisions some-stats) u1)
          })
        )
      ;; Create new stats
      (map-set user-batch-stats
        { user: user }
        {
          total-decisions: u1,
          total-batches: u0,
          last-batch-at: u0,
          pending-decisions: u1,
          processed-decisions: u0
        }
      )
    )
  )
)

;; Private function to update user stats on batch complete
(define-private (update-user-stats-on-batch-complete (user principal))
  (let
    (
      (existing-stats (unwrap-panic (map-get? user-batch-stats { user: user })))
    )
    (map-set user-batch-stats
      { user: user }
      (merge existing-stats {
        total-batches: (+ (get total-batches existing-stats) u1),
        last-batch-at: burn-block-height
      })
    )
  )
)
