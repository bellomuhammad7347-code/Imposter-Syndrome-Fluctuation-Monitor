;; title: semicolon-hunt-duration-timer
;; version: 1.0.0
;; summary: Records time wasted looking for typos that make you question your career
;; description: A smart contract to track debugging sessions spent hunting trivial syntax errors.
;;              Developers can log their struggles, view statistics, and find solace knowing they're not alone.

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-DURATION (err u101))
(define-constant ERR-INVALID-MOOD (err u102))
(define-constant ERR-SESSION-NOT-FOUND (err u103))
(define-constant ERR-INVALID-TYPO-TYPE (err u104))
(define-constant ERR-ALREADY-RESOLVED (err u105))

;; Mood states (0-10 scale)
(define-constant MOOD-DEFEATED u0)
(define-constant MOOD-FRUSTRATED u3)
(define-constant MOOD-NEUTRAL u5)
(define-constant MOOD-HOPEFUL u7)
(define-constant MOOD-CONFIDENT u10)

;; Typo type constants
(define-constant TYPO-SEMICOLON u1)
(define-constant TYPO-BRACKET u2)
(define-constant TYPO-QUOTE u3)
(define-constant TYPO-PARENTHESIS u4)
(define-constant TYPO-COMMA u5)
(define-constant TYPO-COLON u6)
(define-constant TYPO-OTHER u7)

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Data variables
(define-data-var total-sessions uint u0)
(define-data-var total-time-wasted uint u0)
(define-data-var highest-single-hunt uint u0)
(define-data-var most-common-typo uint u1)

;; Data maps
;; Track individual debugging sessions
(define-map debugging-sessions
  { session-id: uint }
  {
    developer: principal,
    duration: uint,
    typo-type: uint,
    mood-before: uint,
    mood-after: uint,
    timestamp: uint,
    resolved: bool
  }
)

;; Track developer statistics
(define-map developer-stats
  { developer: principal }
  {
    total-hunts: uint,
    total-duration: uint,
    average-duration: uint,
    longest-hunt: uint,
    mood-swings: uint,
    semicolon-count: uint,
    bracket-count: uint,
    quote-count: uint,
    other-count: uint
  }
)

;; Track typo type frequency globally
(define-map typo-frequency
  { typo-type: uint }
  { count: uint }
)

;; Track daily wasted time
(define-map daily-waste
  { day: uint }
  { total-duration: uint, session-count: uint }
)

;; Public functions

;; Record a new debugging hunt session
(define-public (record-hunt (duration uint) (typo-type uint) (mood-before uint) (mood-after uint))
  (let
    (
      (session-id (+ (var-get total-sessions) u1))
      (current-time stacks-block-height)
      (developer tx-sender)
    )
    ;; Validate inputs
    (asserts! (> duration u0) ERR-INVALID-DURATION)
    (asserts! (and (<= mood-before u10) (<= mood-after u10)) ERR-INVALID-MOOD)
    (asserts! (and (>= typo-type u1) (<= typo-type u7)) ERR-INVALID-TYPO-TYPE)
    
    ;; Store session data
    (map-set debugging-sessions
      { session-id: session-id }
      {
        developer: developer,
        duration: duration,
        typo-type: typo-type,
        mood-before: mood-before,
        mood-after: mood-after,
        timestamp: current-time,
        resolved: true
      }
    )
    
    ;; Update developer stats
    (update-developer-stats developer duration typo-type mood-before mood-after)
    
    ;; Update global statistics
    (var-set total-sessions session-id)
    (var-set total-time-wasted (+ (var-get total-time-wasted) duration))
    
    ;; Update highest single hunt if necessary
    (if (> duration (var-get highest-single-hunt))
      (var-set highest-single-hunt duration)
      true
    )
    
    ;; Update typo frequency
    (update-typo-frequency typo-type)
    
    ;; Update daily waste
    (update-daily-waste current-time duration)
    
    (ok session-id)
  )
)

;; Update a session to mark it as resolved
(define-public (mark-session-resolved (session-id uint))
  (let
    (
      (session (unwrap! (map-get? debugging-sessions { session-id: session-id }) ERR-SESSION-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get developer session)) ERR-NOT-AUTHORIZED)
    (asserts! (not (get resolved session)) ERR-ALREADY-RESOLVED)
    
    (map-set debugging-sessions
      { session-id: session-id }
      (merge session { resolved: true })
    )
    (ok true)
  )
)

;; Read-only functions

;; Get session details by ID
(define-read-only (get-session (session-id uint))
  (map-get? debugging-sessions { session-id: session-id })
)

;; Get developer statistics
(define-read-only (get-developer-stats (developer principal))
  (map-get? developer-stats { developer: developer })
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-sessions: (var-get total-sessions),
    total-time-wasted: (var-get total-time-wasted),
    highest-single-hunt: (var-get highest-single-hunt),
    average-hunt-duration: (if (> (var-get total-sessions) u0)
      (/ (var-get total-time-wasted) (var-get total-sessions))
      u0
    )
  })
)

;; Get typo frequency
(define-read-only (get-typo-frequency (typo-type uint))
  (default-to { count: u0 } (map-get? typo-frequency { typo-type: typo-type }))
)

;; Get daily waste statistics
(define-read-only (get-daily-waste (day uint))
  (map-get? daily-waste { day: day })
)

;; Check if developer has sessions
(define-read-only (has-sessions (developer principal))
  (match (map-get? developer-stats { developer: developer })
    stats (> (get total-hunts stats) u0)
    false
  )
)

;; Private functions

;; Update developer statistics
(define-private (update-developer-stats (developer principal) (duration uint) (typo-type uint) (mood-before uint) (mood-after uint))
  (let
    (
      (current-stats (default-to
        {
          total-hunts: u0,
          total-duration: u0,
          average-duration: u0,
          longest-hunt: u0,
          mood-swings: u0,
          semicolon-count: u0,
          bracket-count: u0,
          quote-count: u0,
          other-count: u0
        }
        (map-get? developer-stats { developer: developer })
      ))
      (new-total-hunts (+ (get total-hunts current-stats) u1))
      (new-total-duration (+ (get total-duration current-stats) duration))
      (mood-swing (if (> mood-before mood-after) (- mood-before mood-after) u0))
    )
    (map-set developer-stats
      { developer: developer }
      {
        total-hunts: new-total-hunts,
        total-duration: new-total-duration,
        average-duration: (/ new-total-duration new-total-hunts),
        longest-hunt: (if (> duration (get longest-hunt current-stats)) duration (get longest-hunt current-stats)),
        mood-swings: (+ (get mood-swings current-stats) mood-swing),
        semicolon-count: (if (is-eq typo-type TYPO-SEMICOLON) (+ (get semicolon-count current-stats) u1) (get semicolon-count current-stats)),
        bracket-count: (if (is-eq typo-type TYPO-BRACKET) (+ (get bracket-count current-stats) u1) (get bracket-count current-stats)),
        quote-count: (if (is-eq typo-type TYPO-QUOTE) (+ (get quote-count current-stats) u1) (get quote-count current-stats)),
        other-count: (if (> typo-type TYPO-QUOTE) (+ (get other-count current-stats) u1) (get other-count current-stats))
      }
    )
  )
)

;; Update typo frequency tracking
(define-private (update-typo-frequency (typo-type uint))
  (let
    (
      (current-freq (default-to { count: u0 } (map-get? typo-frequency { typo-type: typo-type })))
    )
    (map-set typo-frequency
      { typo-type: typo-type }
      { count: (+ (get count current-freq) u1) }
    )
  )
)

;; Update daily waste statistics
(define-private (update-daily-waste (timestamp uint) (duration uint))
  (let
    (
      (day (/ timestamp u144)) ;; Approximate blocks per day
      (current-waste (default-to { total-duration: u0, session-count: u0 } (map-get? daily-waste { day: day })))
    )
    (map-set daily-waste
      { day: day }
      {
        total-duration: (+ (get total-duration current-waste) duration),
        session-count: (+ (get session-count current-waste) u1)
      }
    )
  )
)
