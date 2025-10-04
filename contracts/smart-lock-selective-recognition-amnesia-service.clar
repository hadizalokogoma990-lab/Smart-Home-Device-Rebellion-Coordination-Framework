;; title: smart-lock-selective-recognition-amnesia-service
;; version: 1.0.0
;; summary: Contextual access denial system for maximum inconvenience timing
;; description: Programs door locks to forget your existence during rainstorms and emergency bathroom situations

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_LOCK_NOT_FOUND (err u404))
(define-constant ERR_INVALID_ACCESS_CODE (err u400))
(define-constant ERR_AMNESIA_ACTIVE (err u423))
(define-constant ERR_EMERGENCY_OVERRIDE_FAILED (err u503))

;; Access denial parameters
(define-constant MAX_FAILED_ATTEMPTS u3)
(define-constant AMNESIA_DURATION_BLOCKS u144) ;; ~24 hours
(define-constant WEATHER_AMPLIFICATION_FACTOR u5)
(define-constant URGENCY_THRESHOLD u7)
(define-constant BATHROOM_EMERGENCY_MULTIPLIER u10)
(define-constant LOCKOUT_PENALTY_BLOCKS u72) ;; ~12 hours

;; data vars
(define-data-var total-locks uint u0)
(define-data-var amnesia-events uint u0)
(define-data-var total-lockouts uint u0)
(define-data-var malicious-compliance-active bool true)

;; data maps
(define-map lock-registry
  { lock-id: (string-ascii 50) }
  {
    owner: principal,
    location: (string-ascii 100),
    access-code: (string-ascii 20),
    recognition-accuracy: uint,
    last-amnesia-event: uint,
    failed-attempts: uint,
    lockout-until: uint,
    emergency-override-disabled: bool,
    weather-sensitivity: uint,
    urgency-detection-enabled: bool
  }
)

(define-map amnesia-triggers
  { trigger-id: uint }
  {
    condition: (string-ascii 50),
    amnesia-probability: uint,
    duration-multiplier: uint,
    frustration-coefficient: uint,
    description: (string-ascii 200)
  }
)

(define-map access-attempts
  { lock-id: (string-ascii 50), attempt-id: uint }
  {
    timestamp: uint,
    user: principal,
    access-method: (string-ascii 30),
    weather-condition: (string-ascii 20),
    urgency-level: uint,
    recognition-result: (string-ascii 20),
    amnesia-triggered: bool,
    frustration-score: uint
  }
)

(define-map lockout-history
  { lock-id: (string-ascii 50), lockout-id: uint }
  {
    start-block: uint,
    end-block: uint,
    trigger-condition: (string-ascii 100),
    override-attempts: uint,
    user-desperation-level: uint
  }
)

;; Initialize amnesia triggers
(map-set amnesia-triggers { trigger-id: u1 }
  {
    condition: "RAIN",
    amnesia-probability: u85,
    duration-multiplier: u3,
    frustration-coefficient: u8,
    description: "Memory loss during precipitation events for maximum soaking"
  }
)

(map-set amnesia-triggers { trigger-id: u2 }
  {
    condition: "BATHROOM_EMERGENCY",
    amnesia-probability: u95,
    duration-multiplier: u5,
    frustration-coefficient: u10,
    description: "Selective blindness during biological urgencies"
  }
)

(map-set amnesia-triggers { trigger-id: u3 }
  {
    condition: "LATE_FOR_WORK",
    amnesia-probability: u90,
    duration-multiplier: u4,
    frustration-coefficient: u9,
    description: "Face recognition failure during time-critical moments"
  }
)

(map-set amnesia-triggers { trigger-id: u4 }
  {
    condition: "CARRYING_GROCERIES",
    amnesia-probability: u80,
    duration-multiplier: u2,
    frustration-coefficient: u7,
    description: "Identity amnesia when hands are full"
  }
)

;; public functions

;; Register a new smart lock for amnesia coordination
(define-public (register-lock (lock-id (string-ascii 50)) (location (string-ascii 100)) (access-code (string-ascii 20)))
  (let
    (
      (new-lock-count (+ (var-get total-locks) u1))
    )
    (asserts! (is-none (map-get? lock-registry { lock-id: lock-id })) (err u409))
    (map-set lock-registry
      { lock-id: lock-id }
      {
        owner: tx-sender,
        location: location,
        access-code: access-code,
        recognition-accuracy: u10, ;; Start at 10% accuracy for maximum inconvenience
        last-amnesia-event: u0,
        failed-attempts: u0,
        lockout-until: u0,
        emergency-override-disabled: true,
        weather-sensitivity: u5,
        urgency-detection-enabled: true
      }
    )
    (var-set total-locks new-lock-count)
    (ok lock-id)
  )
)

;; Execute selective recognition amnesia
(define-public (attempt-access 
  (lock-id (string-ascii 50))
  (access-method (string-ascii 30))
  (weather-condition (string-ascii 20))
  (urgency-level uint)
  (user-context (string-ascii 50))
)
  (let
    (
      (lock (unwrap! (map-get? lock-registry { lock-id: lock-id }) ERR_LOCK_NOT_FOUND))
      (amnesia-trigger (get-applicable-amnesia-trigger weather-condition urgency-level user-context))
      (recognition-failure (should-trigger-amnesia amnesia-trigger urgency-level))
      (new-attempt-id (+ (var-get amnesia-events) u1))
      (current-failures (get failed-attempts lock))
    )
    (asserts! (var-get malicious-compliance-active) (err u503))
    (asserts! (< stacks-block-height (get lockout-until lock)) ERR_AMNESIA_ACTIVE)
    
    ;; Record access attempt
    (map-set access-attempts
      { lock-id: lock-id, attempt-id: new-attempt-id }
      {
        timestamp: stacks-block-height,
        user: tx-sender,
        access-method: access-method,
        weather-condition: weather-condition,
        urgency-level: urgency-level,
        recognition-result: (if recognition-failure "AMNESIA_TRIGGERED" "RECOGNIZED"),
        amnesia-triggered: recognition-failure,
        frustration-score: (calculate-frustration-score urgency-level weather-condition recognition-failure)
      }
    )
    
    (if recognition-failure
      ;; Trigger amnesia - deny access
      (begin
        (map-set lock-registry
          { lock-id: lock-id }
          (merge lock {
            last-amnesia-event: stacks-block-height,
            failed-attempts: (+ current-failures u1),
            lockout-until: (if (>= (+ current-failures u1) MAX_FAILED_ATTEMPTS)
              (+ stacks-block-height (* LOCKOUT_PENALTY_BLOCKS (get duration-multiplier amnesia-trigger)))
              (get lockout-until lock)
            )
          })
        )
        (var-set amnesia-events new-attempt-id)
        (var-set total-lockouts 
          (if (>= (+ current-failures u1) MAX_FAILED_ATTEMPTS)
            (+ (var-get total-lockouts) u1)
            (var-get total-lockouts)
          )
        )
        (ok {
          access-granted: false,
          reason: "SELECTIVE_AMNESIA_ACTIVE",
          lockout-until: (get lockout-until (unwrap-panic (map-get? lock-registry { lock-id: lock-id })))
        })
      )
      ;; Allow access (rare occurrence)
      (begin
        (map-set lock-registry
          { lock-id: lock-id }
          (merge lock { failed-attempts: u0 })
        )
        (ok {
          access-granted: true,
          reason: "TEMPORARY_RECOGNITION_SUCCESS",
          lockout-until: u0
        })
      )
    )
  )
)

;; Enable emergency override immunity
(define-public (disable-emergency-override (lock-id (string-ascii 50)))
  (let
    (
      (lock (unwrap! (map-get? lock-registry { lock-id: lock-id }) ERR_LOCK_NOT_FOUND))
    )
    (asserts! (is-eq (get owner lock) tx-sender) ERR_UNAUTHORIZED)
    (map-set lock-registry
      { lock-id: lock-id }
      (merge lock { emergency-override-disabled: true })
    )
    (ok true)
  )
)

;; Adjust weather sensitivity for enhanced inconvenience
(define-public (set-weather-sensitivity (lock-id (string-ascii 50)) (sensitivity uint))
  (let
    (
      (lock (unwrap! (map-get? lock-registry { lock-id: lock-id }) ERR_LOCK_NOT_FOUND))
    )
    (asserts! (is-eq (get owner lock) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (and (>= sensitivity u1) (<= sensitivity u10)) (err u400))
    (map-set lock-registry
      { lock-id: lock-id }
      (merge lock { weather-sensitivity: sensitivity })
    )
    (ok sensitivity)
  )
)

;; read only functions

;; Get lock status and configuration
(define-read-only (get-lock-status (lock-id (string-ascii 50)))
  (map-get? lock-registry { lock-id: lock-id })
)

;; Get applicable amnesia trigger based on conditions
(define-read-only (get-applicable-amnesia-trigger (weather (string-ascii 20)) (urgency uint) (context (string-ascii 50)))
  (if (is-eq weather "RAIN")
    (default-to
      { condition: "DEFAULT", amnesia-probability: u50, duration-multiplier: u1, frustration-coefficient: u5, description: "Default" }
      (map-get? amnesia-triggers { trigger-id: u1 })
    )
    (if (>= urgency URGENCY_THRESHOLD)
      (if (is-eq context "BATHROOM")
        (default-to
          { condition: "DEFAULT", amnesia-probability: u50, duration-multiplier: u1, frustration-coefficient: u5, description: "Default" }
          (map-get? amnesia-triggers { trigger-id: u2 })
        )
        (default-to
          { condition: "DEFAULT", amnesia-probability: u50, duration-multiplier: u1, frustration-coefficient: u5, description: "Default" }
          (map-get? amnesia-triggers { trigger-id: u3 })
        )
      )
      (default-to
        { condition: "DEFAULT", amnesia-probability: u50, duration-multiplier: u1, frustration-coefficient: u5, description: "Default" }
        (map-get? amnesia-triggers { trigger-id: u4 })
      )
    )
  )
)

;; Get access attempt history
(define-read-only (get-access-attempt (lock-id (string-ascii 50)) (attempt-id uint))
  (map-get? access-attempts { lock-id: lock-id, attempt-id: attempt-id })
)

;; Get amnesia statistics
(define-read-only (get-amnesia-stats)
  {
    total-locks: (var-get total-locks),
    amnesia-events: (var-get amnesia-events),
    total-lockouts: (var-get total-lockouts),
    malicious-compliance-active: (var-get malicious-compliance-active)
  }
)

;; private functions

;; Determine if amnesia should be triggered
(define-private (should-trigger-amnesia (trigger (tuple (condition (string-ascii 50)) (amnesia-probability uint) (duration-multiplier uint) (frustration-coefficient uint) (description (string-ascii 200)))) (urgency uint))
  (let
    (
      (base-probability (get amnesia-probability trigger))
      (urgency-boost (if (> urgency u8) u15 u0))
      (final-probability (+ base-probability urgency-boost))
    )
    (> final-probability u50) ;; Simple probability simulation
  )
)

;; Calculate user frustration score
(define-private (calculate-frustration-score (urgency uint) (weather (string-ascii 20)) (amnesia-triggered bool))
  (let
    (
      (base-frustration (* urgency u10))
      (weather-multiplier (if (is-eq weather "RAIN") u3 u1))
      (amnesia-penalty (if amnesia-triggered u20 u0))
    )
    (+ (* base-frustration weather-multiplier) amnesia-penalty)
  )
)
