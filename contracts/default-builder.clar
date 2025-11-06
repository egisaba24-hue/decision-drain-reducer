;; title: default-builder
;; version: 1.0.0
;; summary: Creates sensible defaults for routine actions
;; description: Smart contract that manages user default preferences for recurring decisions,
;;              helping eliminate decision fatigue by automating routine choices.

;; Error constants
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_INPUT (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_EMPTY_CATEGORY (err u104))
(define-constant ERR_EMPTY_VALUE (err u105))

;; Contract constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant MAX_CATEGORY_LENGTH u100)
(define-constant MAX_VALUE_LENGTH u500)
(define-constant MAX_DESCRIPTION_LENGTH u200)

;; Data variables
(define-data-var default-counter uint u0)
(define-data-var category-counter uint u0)
(define-data-var total-users uint u0)

;; Data maps for storing defaults
(define-map user-defaults
  { user: principal, category: (string-ascii 100) }
  {
    value: (string-ascii 500),
    priority: uint,
    created-at: uint,
    updated-at: uint,
    description: (string-ascii 200),
    active: bool
  }
)

;; Map to track categories and their metadata
(define-map decision-categories
  { category: (string-ascii 100) }
  {
    total-users: uint,
    created-at: uint,
    description: (string-ascii 200),
    category-type: (string-ascii 50)
  }
)

;; Map to track user's default categories list
(define-map user-default-categories
  { user: principal }
  { categories: (list 100 (string-ascii 100)), count: uint }
)

;; Map to track user statistics
(define-map user-stats
  { user: principal }
  {
    total-defaults: uint,
    created-at: uint,
    last-activity: uint,
    active-defaults: uint
  }
)

;; Public function to create a new default preference
(define-public (create-default (category (string-ascii 100)) 
                              (value (string-ascii 500))
                              (priority uint)
                              (description (string-ascii 200)))
  (let 
    (
      (caller tx-sender)
      (current-block-height burn-block-height)
      (existing-default (map-get? user-defaults { user: caller, category: category }))
    )
    ;; Input validation
    (asserts! (> (len category) u0) ERR_EMPTY_CATEGORY)
    (asserts! (> (len value) u0) ERR_EMPTY_VALUE)
    (asserts! (<= (len category) MAX_CATEGORY_LENGTH) ERR_INVALID_INPUT)
    (asserts! (<= (len value) MAX_VALUE_LENGTH) ERR_INVALID_INPUT)
    (asserts! (<= (len description) MAX_DESCRIPTION_LENGTH) ERR_INVALID_INPUT)
    (asserts! (and (>= priority u1) (<= priority u10)) ERR_INVALID_INPUT)
    
    ;; Check if default already exists
    (asserts! (is-none existing-default) ERR_ALREADY_EXISTS)
    
    ;; Create the default
    (map-set user-defaults
      { user: caller, category: category }
      {
        value: value,
        priority: priority,
        created-at: current-block-height,
        updated-at: current-block-height,
        description: description,
        active: true
      }
    )
    
    ;; Update category metadata
    (update-category-stats category)
    
    ;; Update user category list
    (update-user-categories caller category)
    
    ;; Update user stats
    (update-user-stats caller)
    
    ;; Increment counters
    (var-set default-counter (+ (var-get default-counter) u1))
    
    (ok true)
  )
)

;; Public function to update existing default
(define-public (update-default (category (string-ascii 100))
                              (new-value (string-ascii 500))
                              (new-priority uint)
                              (new-description (string-ascii 200)))
  (let
    (
      (caller tx-sender)
      (existing-default (unwrap! (map-get? user-defaults { user: caller, category: category }) ERR_NOT_FOUND))
      (current-block-height burn-block-height)
    )
    ;; Input validation
    (asserts! (> (len new-value) u0) ERR_EMPTY_VALUE)
    (asserts! (<= (len new-value) MAX_VALUE_LENGTH) ERR_INVALID_INPUT)
    (asserts! (<= (len new-description) MAX_DESCRIPTION_LENGTH) ERR_INVALID_INPUT)
    (asserts! (and (>= new-priority u1) (<= new-priority u10)) ERR_INVALID_INPUT)
    
    ;; Update the default
    (map-set user-defaults
      { user: caller, category: category }
      (merge existing-default {
        value: new-value,
        priority: new-priority,
        updated-at: current-block-height,
        description: new-description
      })
    )
    
    ;; Update user last activity
    (update-user-last-activity caller)
    
    (ok true)
  )
)

;; Public function to toggle default active status
(define-public (toggle-default (category (string-ascii 100)))
  (let
    (
      (caller tx-sender)
      (existing-default (unwrap! (map-get? user-defaults { user: caller, category: category }) ERR_NOT_FOUND))
    )
    (map-set user-defaults
      { user: caller, category: category }
      (merge existing-default {
        active: (not (get active existing-default)),
        updated-at: burn-block-height
      })
    )
    
    (update-user-last-activity caller)
    (ok (not (get active existing-default)))
  )
)

;; Public function to delete a default
(define-public (delete-default (category (string-ascii 100)))
  (let
    (
      (caller tx-sender)
      (existing-default (unwrap! (map-get? user-defaults { user: caller, category: category }) ERR_NOT_FOUND))
    )
    ;; Remove the default
    (map-delete user-defaults { user: caller, category: category })
    
    ;; Update user stats
    (update-user-stats-on-delete caller)
    
    (ok true)
  )
)

;; Read-only function to get user's default for a category
(define-read-only (get-default (user principal) (category (string-ascii 100)))
  (map-get? user-defaults { user: user, category: category })
)

;; Read-only function to get active default for a category
(define-read-only (get-active-default (user principal) (category (string-ascii 100)))
  (let
    (
      (default-data (map-get? user-defaults { user: user, category: category }))
    )
    (match default-data
      some-default
        (if (get active some-default)
          (some some-default)
          none
        )
      none
    )
  )
)

;; Read-only function to get user categories
(define-read-only (get-user-categories (user principal))
  (default-to { categories: (list), count: u0 } (map-get? user-default-categories { user: user }))
)

;; Read-only function to get user statistics
(define-read-only (get-user-stats (user principal))
  (map-get? user-stats { user: user })
)

;; Read-only function to get category information
(define-read-only (get-category-info (category (string-ascii 100)))
  (map-get? decision-categories { category: category })
)

;; Read-only function to get contract statistics
(define-read-only (get-contract-stats)
  {
    total-defaults: (var-get default-counter),
    total-categories: (var-get category-counter),
    total-users: (var-get total-users)
  }
)

;; Read-only function to check if user has defaults
(define-read-only (user-has-defaults (user principal))
  (is-some (map-get? user-stats { user: user }))
)

;; Private function to update category statistics
(define-private (update-category-stats (category (string-ascii 100)))
  (let
    (
      (existing-category (map-get? decision-categories { category: category }))
    )
    (match existing-category
      some-category
        (map-set decision-categories
          { category: category }
          (merge some-category { total-users: (+ (get total-users some-category) u1) })
        )
      ;; Create new category
      (begin
        (map-set decision-categories
          { category: category }
          {
            total-users: u1,
            created-at: burn-block-height,
            description: "",
            category-type: "user-defined"
          }
        )
        (var-set category-counter (+ (var-get category-counter) u1))
      )
    )
  )
)

;; Private function to update user category list
(define-private (update-user-categories (user principal) (category (string-ascii 100)))
  (let
    (
      (existing-categories (map-get? user-default-categories { user: user }))
    )
    (match existing-categories
      some-categories
        (if (is-none (index-of? (get categories some-categories) category))
          (map-set user-default-categories
            { user: user }
            {
              categories: (unwrap-panic (as-max-len? (append (get categories some-categories) category) u100)),
              count: (+ (get count some-categories) u1)
            }
          )
          false ;; Category already exists
        )
      ;; Create new entry for user
      (map-set user-default-categories
        { user: user }
        {
          categories: (list category),
          count: u1
        }
      )
    )
  )
)

;; Private function to update user statistics
(define-private (update-user-stats (user principal))
  (let
    (
      (existing-stats (map-get? user-stats { user: user }))
    )
    (match existing-stats
      some-stats
        (map-set user-stats
          { user: user }
          (merge some-stats {
            total-defaults: (+ (get total-defaults some-stats) u1),
            last-activity: burn-block-height,
            active-defaults: (+ (get active-defaults some-stats) u1)
          })
        )
      ;; Create new user stats
      (begin
        (map-set user-stats
          { user: user }
          {
            total-defaults: u1,
            created-at: burn-block-height,
            last-activity: burn-block-height,
            active-defaults: u1
          }
        )
        (var-set total-users (+ (var-get total-users) u1))
      )
    )
  )
)

;; Private function to update user statistics on delete
(define-private (update-user-stats-on-delete (user principal))
  (let
    (
      (existing-stats (unwrap-panic (map-get? user-stats { user: user })))
    )
    (map-set user-stats
      { user: user }
      (merge existing-stats {
        active-defaults: (if (> (get active-defaults existing-stats) u0)
                           (- (get active-defaults existing-stats) u1)
                           u0),
        last-activity: burn-block-height
      })
    )
  )
)

;; Private function to update user last activity
(define-private (update-user-last-activity (user principal))
  (let
    (
      (existing-stats (unwrap-panic (map-get? user-stats { user: user })))
    )
    (map-set user-stats
      { user: user }
      (merge existing-stats { last-activity: burn-block-height })
    )
  )
)
