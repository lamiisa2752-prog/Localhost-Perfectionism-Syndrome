;; title: deploy-button-hover-count
;; version: 1.0.0
;; summary: Track deploy button hover events and feature addition decisions
;; description: A smart contract that records the number of times developers hover over 
;;              the deploy button only to retreat and add "just one more feature". 
;;              Maintains historical records, timestamps, and provides analytics.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-hover (err u101))
(define-constant err-invalid-reason (err u102))
(define-constant err-not-found (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-timestamp (err u105))
(define-constant err-invalid-reset (err u106))

(define-constant max-reason-length u500)
(define-constant max-features-tracked u100)

;; Data Variables
(define-data-var total-global-hovers uint u0)
(define-data-var total-developers uint u0)
(define-data-var contract-paused bool false)

;; Data Maps
;; Main developer hover tracking
(define-map developer-hover-stats
  principal
  {
    total-hovers: uint,
    first-hover-timestamp: uint,
    last-hover-timestamp: uint,
    total-features-added: uint,
    deployment-streak: uint,
    longest-procrastination-days: uint
  }
)

;; Individual hover event records
(define-map hover-events
  { developer: principal, event-id: uint }
  {
    timestamp: uint,
    reason: (string-utf8 500),
    feature-count: uint,
    block-height: uint
  }
)

;; Developer event counter
(define-map developer-event-count
  principal
  uint
)

;; Feature addition reasons categorized
(define-map feature-reasons
  { developer: principal, reason-id: uint }
  (string-utf8 500)
)

;; Monthly statistics per developer
(define-map monthly-stats
  { developer: principal, year: uint, month: uint }
  {
    hovers: uint,
    features-added: uint,
    avg-procrastination: uint
  }
)

;; Leaderboard - top procrastinators
(define-map leaderboard-rank
  principal
  uint
)

;; Public Functions

;; Initialize a developer's profile
(define-public (initialize-developer)
  (let
    (
      (developer tx-sender)
      (current-time stacks-block-height)
    )
    (asserts! (not (var-get contract-paused)) err-owner-only)
    (asserts! (is-none (map-get? developer-hover-stats developer)) err-already-exists)
    
    (map-set developer-hover-stats
      developer
      {
        total-hovers: u0,
        first-hover-timestamp: current-time,
        last-hover-timestamp: current-time,
        total-features-added: u0,
        deployment-streak: u0,
        longest-procrastination-days: u0
      }
    )
    
    (map-set developer-event-count developer u0)
    (var-set total-developers (+ (var-get total-developers) u1))
    (ok true)
  )
)

;; Record a hover event with reason
(define-public (record-hover-event (reason (string-utf8 500)))
  (let
    (
      (developer tx-sender)
      (current-time stacks-block-height)
      (current-height stacks-block-height)
      (stats (unwrap! (map-get? developer-hover-stats developer) err-not-found))
      (event-count (default-to u0 (map-get? developer-event-count developer)))
      (new-event-id (+ event-count u1))
      (new-total-hovers (+ (get total-hovers stats) u1))
    )
    (asserts! (not (var-get contract-paused)) err-owner-only)
    (asserts! (> (len reason) u0) err-invalid-reason)
    (asserts! (<= (len reason) max-reason-length) err-invalid-reason)
    
    ;; Update hover statistics
    (map-set developer-hover-stats
      developer
      (merge stats {
        total-hovers: new-total-hovers,
        last-hover-timestamp: current-time,
        total-features-added: (+ (get total-features-added stats) u1)
      })
    )
    
    ;; Record individual event
    (map-set hover-events
      { developer: developer, event-id: new-event-id }
      {
        timestamp: current-time,
        reason: reason,
        feature-count: u1,
        block-height: current-height
      }
    )
    
    ;; Update event count
    (map-set developer-event-count developer new-event-id)
    
    ;; Update global counter
    (var-set total-global-hovers (+ (var-get total-global-hovers) u1))
    
    (ok new-event-id)
  )
)

;; Increment hover count without reason (quick tracking)
(define-public (quick-hover-increment)
  (record-hover-event u"Quick hover - no specific reason provided")
)

;; Reset developer statistics (fresh start)
(define-public (reset-developer-stats)
  (let
    (
      (developer tx-sender)
      (current-time stacks-block-height)
    )
    (asserts! (is-some (map-get? developer-hover-stats developer)) err-not-found)
    
    (map-set developer-hover-stats
      developer
      {
        total-hovers: u0,
        first-hover-timestamp: current-time,
        last-hover-timestamp: current-time,
        total-features-added: u0,
        deployment-streak: u0,
        longest-procrastination-days: u0
      }
    )
    
    (ok true)
  )
)

;; Update deployment streak (when finally deployed)
(define-public (record-successful-deployment)
  (let
    (
      (developer tx-sender)
      (stats (unwrap! (map-get? developer-hover-stats developer) err-not-found))
      (new-streak (+ (get deployment-streak stats) u1))
    )
    (map-set developer-hover-stats
      developer
      (merge stats {
        deployment-streak: new-streak
      })
    )
    (ok new-streak)
  )
)

;; Admin function to pause contract
(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused true)
    (ok true)
  )
)

;; Admin function to resume contract
(define-public (resume-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused false)
    (ok true)
  )
)

;; Read-only Functions

;; Get developer statistics
(define-read-only (get-developer-stats (developer principal))
  (ok (map-get? developer-hover-stats developer))
)

;; Get total hover count for a developer
(define-read-only (get-hover-count (developer principal))
  (ok (get total-hovers (default-to 
    { total-hovers: u0, first-hover-timestamp: u0, last-hover-timestamp: u0, 
      total-features-added: u0, deployment-streak: u0, longest-procrastination-days: u0 }
    (map-get? developer-hover-stats developer)
  )))
)

;; Get specific hover event
(define-read-only (get-hover-event (developer principal) (event-id uint))
  (ok (map-get? hover-events { developer: developer, event-id: event-id }))
)

;; Get total global hovers
(define-read-only (get-global-hover-count)
  (ok (var-get total-global-hovers))
)

;; Get total developers tracked
(define-read-only (get-total-developers)
  (ok (var-get total-developers))
)

;; Get contract paused status
(define-read-only (get-contract-paused)
  (ok (var-get contract-paused))
)

;; Check if developer is registered
(define-read-only (is-developer-registered (developer principal))
  (ok (is-some (map-get? developer-hover-stats developer)))
)

;; Get developer's total events
(define-read-only (get-developer-event-count (developer principal))
  (ok (default-to u0 (map-get? developer-event-count developer)))
)

;; Get deployment streak
(define-read-only (get-deployment-streak (developer principal))
  (ok (get deployment-streak (default-to 
    { total-hovers: u0, first-hover-timestamp: u0, last-hover-timestamp: u0, 
      total-features-added: u0, deployment-streak: u0, longest-procrastination-days: u0 }
    (map-get? developer-hover-stats developer)
  )))
)

;; Calculate days since last hover
(define-read-only (get-days-since-last-hover (developer principal))
  (let
    (
      (stats (map-get? developer-hover-stats developer))
    )
    (match stats
      stat-data
        (let
          (
            (last-timestamp (get last-hover-timestamp stat-data))
            (blocks-elapsed (- stacks-block-height last-timestamp))
            (days-elapsed (/ blocks-elapsed u144))
          )
          (ok days-elapsed)
        )
      (ok u0)
    )
  )
)

;; Private Functions

;; Calculate procrastination score (private utility)
(define-private (calculate-procrastination-score (hovers uint) (features uint))
  (if (is-eq features u0)
    u0
    (/ (* hovers u100) features)
  )
)

