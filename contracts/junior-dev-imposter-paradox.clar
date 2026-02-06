;; title: junior-dev-imposter-paradox
;; version: 1.0.0
;; summary: Measures how seniors with 10 YOE still Google 'how to reverse array'
;; description: A smart contract documenting the paradox that experience doesn't mean remembering everything.
;;              Track searches, experience levels, and find comfort in knowing everyone Googles the basics.

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-EXPERIENCE (err u201))
(define-constant ERR-SEARCH-TOO-LONG (err u202))
(define-constant ERR-QUERY-NOT-FOUND (err u203))
(define-constant ERR-INVALID-CONFIDENCE (err u204))
(define-constant ERR-ALREADY-EXISTS (err u205))

;; Experience level constants (in years)
(define-constant EXP-JUNIOR u0)      ;; 0-2 years
(define-constant EXP-MID u1)         ;; 3-5 years
(define-constant EXP-SENIOR u2)      ;; 6-10 years
(define-constant EXP-PRINCIPAL u3)   ;; 10+ years

;; Search category constants
(define-constant CAT-SYNTAX u1)      ;; Basic syntax
(define-constant CAT-ALGORITHM u2)   ;; Common algorithms
(define-constant CAT-DATATYPE u3)    ;; Data types/structures
(define-constant CAT-FRAMEWORK u4)   ;; Framework basics
(define-constant CAT-TOOL u5)        ;; Tool usage
(define-constant CAT-OTHER u6)       ;; Other searches

;; Maximum search query length
(define-constant MAX-QUERY-LENGTH u200)

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; Data variables
(define-data-var total-searches uint u0)
(define-data-var total-developers uint u0)
(define-data-var most-searched-query (string-ascii 200) "")
(define-data-var most-searched-count uint u0)

;; Data maps

;; Track individual search queries
(define-map search-logs
  { search-id: uint }
  {
    developer: principal,
    query: (string-ascii 200),
    experience-level: uint,
    category: uint,
    confidence-before: uint,
    confidence-after: uint,
    timestamp: uint,
    anonymous: bool
  }
)

;; Track developer profiles and their search history
(define-map developer-profiles
  { developer: principal }
  {
    experience-level: uint,
    total-searches: uint,
    syntax-searches: uint,
    algorithm-searches: uint,
    datatype-searches: uint,
    framework-searches: uint,
    tool-searches: uint,
    average-confidence: uint,
    total-confidence-drop: uint,
    registered-at: uint
  }
)

;; Track search query frequency (hash-based for efficiency)
(define-map query-frequency
  { query-hash: (buff 20) }
  {
    query: (string-ascii 200),
    count: uint,
    senior-count: uint,
    junior-count: uint
  }
)

;; Track experience level statistics
(define-map experience-stats
  { experience-level: uint }
  {
    total-searches: uint,
    unique-developers: uint,
    most-common-category: uint
  }
)

;; Track embarrassing search hall of fame
(define-map hall-of-shame
  { rank: uint }
  {
    query: (string-ascii 200),
    count: uint,
    avg-experience: uint
  }
)

;; Public functions

;; Register a developer profile
(define-public (register-profile (experience-level uint))
  (let
    (
      (developer tx-sender)
    )
    ;; Validate experience level
    (asserts! (<= experience-level EXP-PRINCIPAL) ERR-INVALID-EXPERIENCE)
    
    ;; Check if already registered
    (asserts! (is-none (map-get? developer-profiles { developer: developer })) ERR-ALREADY-EXISTS)
    
    ;; Create profile
    (map-set developer-profiles
      { developer: developer }
      {
        experience-level: experience-level,
        total-searches: u0,
        syntax-searches: u0,
        algorithm-searches: u0,
        datatype-searches: u0,
        framework-searches: u0,
        tool-searches: u0,
        average-confidence: u5,
        total-confidence-drop: u0,
        registered-at: stacks-block-height
      }
    )
    
    ;; Update total developers
    (var-set total-developers (+ (var-get total-developers) u1))
    
    (ok true)
  )
)

;; Log a search query
(define-public (log-search (query (string-ascii 200)) (category uint) (confidence-before uint) (confidence-after uint) (anonymous bool))
  (let
    (
      (search-id (+ (var-get total-searches) u1))
      (developer tx-sender)
      (profile (unwrap! (map-get? developer-profiles { developer: developer }) ERR-NOT-AUTHORIZED))
      (query-hash (hash160 (unwrap-panic (to-consensus-buff? query))))
    )
    ;; Validate inputs
    (asserts! (> (len query) u0) ERR-SEARCH-TOO-LONG)
    (asserts! (and (<= confidence-before u10) (<= confidence-after u10)) ERR-INVALID-CONFIDENCE)
    (asserts! (<= category CAT-OTHER) ERR-INVALID-EXPERIENCE)
    
    ;; Store search log
    (map-set search-logs
      { search-id: search-id }
      {
        developer: developer,
        query: query,
        experience-level: (get experience-level profile),
        category: category,
        confidence-before: confidence-before,
        confidence-after: confidence-after,
        timestamp: stacks-block-height,
        anonymous: anonymous
      }
    )
    
    ;; Update developer profile
    (update-developer-profile developer category confidence-before confidence-after)
    
    ;; Update query frequency
    (update-query-frequency query query-hash (get experience-level profile))
    
    ;; Update experience level stats
    (update-experience-stats (get experience-level profile) category)
    
    ;; Update global statistics
    (var-set total-searches search-id)
    
    (ok search-id)
  )
)

;; Update developer experience level
(define-public (update-experience-level (new-level uint))
  (let
    (
      (developer tx-sender)
      (profile (unwrap! (map-get? developer-profiles { developer: developer }) ERR-NOT-AUTHORIZED))
    )
    (asserts! (<= new-level EXP-PRINCIPAL) ERR-INVALID-EXPERIENCE)
    
    (map-set developer-profiles
      { developer: developer }
      (merge profile { experience-level: new-level })
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get search details by ID
(define-read-only (get-search (search-id uint))
  (map-get? search-logs { search-id: search-id })
)

;; Get developer profile
(define-read-only (get-developer-profile (developer principal))
  (map-get? developer-profiles { developer: developer })
)

;; Get query frequency by hash
(define-read-only (get-query-frequency (query (string-ascii 200)))
  (let
    (
      (query-hash (hash160 (unwrap-panic (to-consensus-buff? query))))
    )
    (default-to
      { query: "", count: u0, senior-count: u0, junior-count: u0 }
      (map-get? query-frequency { query-hash: query-hash })
    )
  )
)

;; Get experience level statistics
(define-read-only (get-experience-stats (experience-level uint))
  (map-get? experience-stats { experience-level: experience-level })
)

;; Get global statistics
(define-read-only (get-global-stats)
  (ok {
    total-searches: (var-get total-searches),
    total-developers: (var-get total-developers),
    most-searched-query: (var-get most-searched-query),
    most-searched-count: (var-get most-searched-count)
  })
)

;; Get hall of shame entry
(define-read-only (get-hall-of-shame (rank uint))
  (map-get? hall-of-shame { rank: rank })
)

;; Calculate imposter score (higher = more imposter syndrome)
(define-read-only (calculate-imposter-score (developer principal))
  (match (map-get? developer-profiles { developer: developer })
    profile
      (ok {
        score: (+ 
          (* (get total-searches profile) u10)
          (* (get total-confidence-drop profile) u5)
          (if (is-eq (get experience-level profile) EXP-PRINCIPAL) u50 u0)
        ),
        level: (if (>= (get total-searches profile) u100) "Master Imposter" 
               (if (>= (get total-searches profile) u50) "Senior Imposter" 
               (if (>= (get total-searches profile) u20) "Intermediate Imposter" 
               "Novice Imposter")))
      })
    ERR-NOT-AUTHORIZED
  )
)

;; Private functions

;; Update developer profile statistics
(define-private (update-developer-profile (developer principal) (category uint) (confidence-before uint) (confidence-after uint))
  (let
    (
      (profile (unwrap-panic (map-get? developer-profiles { developer: developer })))
      (confidence-drop (if (> confidence-before confidence-after) (- confidence-before confidence-after) u0))
      (new-total-searches (+ (get total-searches profile) u1))
    )
    (map-set developer-profiles
      { developer: developer }
      {
        experience-level: (get experience-level profile),
        total-searches: new-total-searches,
        syntax-searches: (if (is-eq category CAT-SYNTAX) (+ (get syntax-searches profile) u1) (get syntax-searches profile)),
        algorithm-searches: (if (is-eq category CAT-ALGORITHM) (+ (get algorithm-searches profile) u1) (get algorithm-searches profile)),
        datatype-searches: (if (is-eq category CAT-DATATYPE) (+ (get datatype-searches profile) u1) (get datatype-searches profile)),
        framework-searches: (if (is-eq category CAT-FRAMEWORK) (+ (get framework-searches profile) u1) (get framework-searches profile)),
        tool-searches: (if (is-eq category CAT-TOOL) (+ (get tool-searches profile) u1) (get tool-searches profile)),
        average-confidence: (/ (+ (* (get average-confidence profile) (get total-searches profile)) confidence-after) new-total-searches),
        total-confidence-drop: (+ (get total-confidence-drop profile) confidence-drop),
        registered-at: (get registered-at profile)
      }
    )
  )
)

;; Update query frequency tracking
(define-private (update-query-frequency (query (string-ascii 200)) (query-hash (buff 20)) (experience-level uint))
  (let
    (
      (current-freq (default-to
        { query: query, count: u0, senior-count: u0, junior-count: u0 }
        (map-get? query-frequency { query-hash: query-hash })
      ))
      (new-count (+ (get count current-freq) u1))
      (is-senior (>= experience-level EXP-SENIOR))
    )
    (map-set query-frequency
      { query-hash: query-hash }
      {
        query: query,
        count: new-count,
        senior-count: (if is-senior (+ (get senior-count current-freq) u1) (get senior-count current-freq)),
        junior-count: (if is-senior (get junior-count current-freq) (+ (get junior-count current-freq) u1))
      }
    )
    
    ;; Update most searched if necessary
    (if (> new-count (var-get most-searched-count))
      (begin
        (var-set most-searched-query query)
        (var-set most-searched-count new-count)
      )
      true
    )
  )
)

;; Update experience level statistics
(define-private (update-experience-stats (experience-level uint) (category uint))
  (let
    (
      (current-stats (default-to
        { total-searches: u0, unique-developers: u0, most-common-category: u1 }
        (map-get? experience-stats { experience-level: experience-level })
      ))
    )
    (map-set experience-stats
      { experience-level: experience-level }
      {
        total-searches: (+ (get total-searches current-stats) u1),
        unique-developers: (get unique-developers current-stats),
        most-common-category: category
      }
    )
  )
)
