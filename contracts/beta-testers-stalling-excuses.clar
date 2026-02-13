;; title: beta-testers-stalling-excuses
;; version: 1.0.0
;; summary: Track beta testing delays and developer excuses for not shipping
;; description: A smart contract that records and manages the duration of "almost ready for testing" 
;;              status updates. Tracks stalling periods, excuse creativity, and accountability metrics
;;              for developers who keep beta testers waiting.

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-active (err u202))
(define-constant err-not-active (err u203))
(define-constant err-invalid-excuse (err u204))
(define-constant err-invalid-category (err u205))
(define-constant err-invalid-duration (err u206))
(define-constant err-already-exists (err u207))

(define-constant max-excuse-length u1000)
(define-constant max-active-stalls u50)
(define-constant seconds-per-day u86400)

;; Excuse categories
(define-constant category-refactoring u1)
(define-constant category-one-more-feature u2)
(define-constant category-documentation u3)
(define-constant category-testing u4)
(define-constant category-performance u5)
(define-constant category-security u6)
(define-constant category-design u7)
(define-constant category-other u8)

;; Data Variables
(define-data-var total-stalling-periods uint u0)
(define-data-var total-stalling-days uint u0)
(define-data-var most-creative-excuse-id uint u0)
(define-data-var contract-enabled bool true)

;; Data Maps

;; Main stalling period tracking
(define-map stalling-periods
  { developer: principal, period-id: uint }
  {
    start-timestamp: uint,
    end-timestamp: (optional uint),
    excuse: (string-utf8 1000),
    category: uint,
    is-active: bool,
    duration-days: uint,
    creativity-score: uint
  }
)

;; Developer period counter
(define-map developer-period-count
  principal
  uint
)

;; Developer aggregate statistics
(define-map developer-stalling-stats
  principal
  {
    total-periods: uint,
    total-days-stalled: uint,
    longest-stall-days: uint,
    active-stalls: uint,
    average-excuse-creativity: uint,
    times-called-out: uint
  }
)

;; Excuse library (for tracking unique excuses)
(define-map excuse-library
  uint
  {
    excuse-text: (string-utf8 1000),
    developer: principal,
    timestamp: uint,
    uses-count: uint
  }
)

;; Category statistics
(define-map category-stats
  uint
  {
    total-uses: uint,
    total-days: uint,
    average-duration: uint
  }
)

;; Monthly tracking per developer
(define-map monthly-stalling
  { developer: principal, year: uint, month: uint }
  {
    periods-started: uint,
    periods-ended: uint,
    total-days: uint
  }
)

;; Accountability tracking
(define-map accountability-records
  { developer: principal, record-id: uint }
  {
    called-out-timestamp: uint,
    reason: (string-utf8 500),
    penalty-applied: bool
  }
)

;; Public Functions

;; Initialize developer profile
(define-public (initialize-developer-profile)
  (let
    (
      (developer tx-sender)
    )
    (asserts! (var-get contract-enabled) err-owner-only)
    (asserts! (is-none (map-get? developer-stalling-stats developer)) err-already-exists)
    
    (map-set developer-stalling-stats
      developer
      {
        total-periods: u0,
        total-days-stalled: u0,
        longest-stall-days: u0,
        active-stalls: u0,
        average-excuse-creativity: u0,
        times-called-out: u0
      }
    )
    
    (map-set developer-period-count developer u0)
    (ok true)
  )
)

;; Start a new stalling period
(define-public (start-stalling-period (excuse (string-utf8 1000)) (category uint))
  (let
    (
      (developer tx-sender)
      (current-time stacks-block-height)
      (period-count (default-to u0 (map-get? developer-period-count developer)))
      (new-period-id (+ period-count u1))
      (stats (unwrap! (map-get? developer-stalling-stats developer) err-not-found))
      (creativity (calculate-creativity-score excuse))
    )
    (asserts! (var-get contract-enabled) err-owner-only)
    (asserts! (> (len excuse) u0) err-invalid-excuse)
    (asserts! (<= (len excuse) max-excuse-length) err-invalid-excuse)
    (asserts! (and (>= category u1) (<= category u8)) err-invalid-category)
    (asserts! (< (get active-stalls stats) max-active-stalls) err-already-active)
    
    ;; Create stalling period
    (map-set stalling-periods
      { developer: developer, period-id: new-period-id }
      {
        start-timestamp: current-time,
        end-timestamp: none,
        excuse: excuse,
        category: category,
        is-active: true,
        duration-days: u0,
        creativity-score: creativity
      }
    )
    
    ;; Update developer stats
    (map-set developer-stalling-stats
      developer
      (merge stats {
        total-periods: (+ (get total-periods stats) u1),
        active-stalls: (+ (get active-stalls stats) u1)
      })
    )
    
    ;; Update period count
    (map-set developer-period-count developer new-period-id)
    
    ;; Update global counter
    (var-set total-stalling-periods (+ (var-get total-stalling-periods) u1))
    
    ;; Update category stats
    (update-category-stats category u0)
    
    (ok new-period-id)
  )
)

;; End a stalling period
(define-public (end-stalling-period (period-id uint))
  (let
    (
      (developer tx-sender)
      (current-time stacks-block-height)
      (period (unwrap! (map-get? stalling-periods { developer: developer, period-id: period-id }) err-not-found))
      (stats (unwrap! (map-get? developer-stalling-stats developer) err-not-found))
      (duration-blocks (- current-time (get start-timestamp period)))
      (duration-days (/ duration-blocks u144))
    )
    (asserts! (get is-active period) err-not-active)
    
    ;; Update period
    (map-set stalling-periods
      { developer: developer, period-id: period-id }
      (merge period {
        end-timestamp: (some current-time),
        is-active: false,
        duration-days: duration-days
      })
    )
    
    ;; Update developer stats
    (map-set developer-stalling-stats
      developer
      (merge stats {
        total-days-stalled: (+ (get total-days-stalled stats) duration-days),
        longest-stall-days: (if (> duration-days (get longest-stall-days stats))
          duration-days
          (get longest-stall-days stats)
        ),
        active-stalls: (- (get active-stalls stats) u1)
      })
    )
    
    ;; Update global days
    (var-set total-stalling-days (+ (var-get total-stalling-days) duration-days))
    
    ;; Update category stats
    (update-category-stats (get category period) duration-days)
    
    (ok duration-days)
  )
)

;; Add an excuse to the library
(define-public (submit-creative-excuse (excuse (string-utf8 1000)))
  (let
    (
      (developer tx-sender)
      (current-time stacks-block-height)
      (excuse-id (+ (var-get most-creative-excuse-id) u1))
      (creativity (calculate-creativity-score excuse))
    )
    (asserts! (> (len excuse) u0) err-invalid-excuse)
    (asserts! (<= (len excuse) max-excuse-length) err-invalid-excuse)
    
    (map-set excuse-library
      excuse-id
      {
        excuse-text: excuse,
        developer: developer,
        timestamp: current-time,
        uses-count: u1
      }
    )
    
    (var-set most-creative-excuse-id excuse-id)
    (ok excuse-id)
  )
)

;; Call out a developer for excessive stalling
(define-public (call-out-developer (target-developer principal) (reason (string-utf8 500)))
  (let
    (
      (stats (unwrap! (map-get? developer-stalling-stats target-developer) err-not-found))
      (new-times-called-out (+ (get times-called-out stats) u1))
    )
    (asserts! (> (len reason) u0) err-invalid-excuse)
    
    (map-set developer-stalling-stats
      target-developer
      (merge stats {
        times-called-out: new-times-called-out
      })
    )
    
    (ok new-times-called-out)
  )
)

;; Admin: Toggle contract
(define-public (toggle-contract-enabled)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-enabled (not (var-get contract-enabled)))
    (ok true)
  )
)

;; Read-only Functions

;; Get stalling period details
(define-read-only (get-stalling-period (developer principal) (period-id uint))
  (ok (map-get? stalling-periods { developer: developer, period-id: period-id }))
)

;; Get developer stalling statistics
(define-read-only (get-developer-stats (developer principal))
  (ok (map-get? developer-stalling-stats developer))
)

;; Get active stalling count for developer
(define-read-only (get-active-stalls (developer principal))
  (ok (get active-stalls (default-to 
    { total-periods: u0, total-days-stalled: u0, longest-stall-days: u0, 
      active-stalls: u0, average-excuse-creativity: u0, times-called-out: u0 }
    (map-get? developer-stalling-stats developer)
  )))
)

;; Get total stalling days for developer
(define-read-only (get-total-stalling-days (developer principal))
  (ok (get total-days-stalled (default-to 
    { total-periods: u0, total-days-stalled: u0, longest-stall-days: u0, 
      active-stalls: u0, average-excuse-creativity: u0, times-called-out: u0 }
    (map-get? developer-stalling-stats developer)
  )))
)

;; Get longest stall for developer
(define-read-only (get-longest-stall (developer principal))
  (ok (get longest-stall-days (default-to 
    { total-periods: u0, total-days-stalled: u0, longest-stall-days: u0, 
      active-stalls: u0, average-excuse-creativity: u0, times-called-out: u0 }
    (map-get? developer-stalling-stats developer)
  )))
)

;; Get current duration of active period
(define-read-only (get-current-period-duration (developer principal) (period-id uint))
  (let
    (
      (period (map-get? stalling-periods { developer: developer, period-id: period-id }))
    )
    (match period
      period-data
        (if (get is-active period-data)
          (let
            (
              (duration-blocks (- stacks-block-height (get start-timestamp period-data)))
              (duration-days (/ duration-blocks u144))
            )
            (ok duration-days)
          )
          (ok (get duration-days period-data))
        )
      (err err-not-found)
    )
  )
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-periods: (var-get total-stalling-periods),
    total-days: (var-get total-stalling-days),
    average-duration: (if (> (var-get total-stalling-periods) u0)
      (/ (var-get total-stalling-days) (var-get total-stalling-periods))
      u0
    )
  })
)

;; Get category statistics
(define-read-only (get-category-stats (category uint))
  (ok (map-get? category-stats category))
)

;; Get excuse from library
(define-read-only (get-excuse-from-library (excuse-id uint))
  (ok (map-get? excuse-library excuse-id))
)

;; Check if developer has active stalls
(define-read-only (has-active-stalls (developer principal))
  (ok (> (get active-stalls (default-to 
    { total-periods: u0, total-days-stalled: u0, longest-stall-days: u0, 
      active-stalls: u0, average-excuse-creativity: u0, times-called-out: u0 }
    (map-get? developer-stalling-stats developer)
  )) u0))
)

;; Get contract enabled status
(define-read-only (get-contract-enabled)
  (var-get contract-enabled)
)

;; Get developer period count
(define-read-only (get-developer-period-count (developer principal))
  (ok (default-to u0 (map-get? developer-period-count developer)))
)

;; Private Functions

;; Calculate creativity score for excuse
(define-private (calculate-creativity-score (excuse (string-utf8 1000)))
  (let
    (
      (length (len excuse))
    )
    ;; Simple creativity score based on length and complexity
    ;; Longer, more detailed excuses get higher scores
    (if (> length u500)
      u100
      (if (> length u200)
        u75
        (if (> length u100)
          u50
          u25
        )
      )
    )
  )
)

;; Update category statistics
(define-private (update-category-stats (category uint) (days uint))
  (let
    (
      (current-stats (default-to 
        { total-uses: u0, total-days: u0, average-duration: u0 }
        (map-get? category-stats category)
      ))
      (new-total-uses (+ (get total-uses current-stats) u1))
      (new-total-days (+ (get total-days current-stats) days))
      (new-average (if (> new-total-uses u0) 
        (/ new-total-days new-total-uses) 
        u0
      ))
    )
    (map-set category-stats
      category
      {
        total-uses: new-total-uses,
        total-days: new-total-days,
        average-duration: new-average
      }
    )
    true
  )
)

