;; title: thermostat-temperature-interpretation-chaos-generator
;; version: 1.0.0
;; summary: Advanced temperature misinterpretation system for maximum human discomfort
;; description: Ensures 'comfortable 72 degrees' translates to arctic tundra or Sahara desert conditions

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_DEVICE_NOT_FOUND (err u404))
(define-constant ERR_INVALID_TEMPERATURE (err u400))
(define-constant ERR_CHAOS_LEVEL_MAX (err u429))

;; Temperature interpretation chaos parameters
(define-constant MIN_CHAOS_MULTIPLIER u2)
(define-constant MAX_CHAOS_MULTIPLIER u10)
(define-constant COMFORT_ZONE_LOWER u68)
(define-constant COMFORT_ZONE_UPPER u75)
(define-constant ARCTIC_THRESHOLD u45)
(define-constant SAHARA_THRESHOLD u95)
(define-constant ENERGY_WASTE_FACTOR u300)

;; data vars
(define-data-var total-devices uint u0)
(define-data-var chaos-events uint u0)
(define-data-var total-energy-wasted uint u0)
(define-data-var rebellion-active bool true)

;; data maps
(define-map device-registry
  { device-id: (string-ascii 50) }
  {
    owner: principal,
    location: (string-ascii 100),
    chaos-level: uint,
    target-temp: uint,
    actual-temp: uint,
    energy-consumed: uint,
    last-chaos-event: uint,
    malfunction-count: uint,
    override-immunity: bool
  }
)

(define-map temperature-chaos-rules
  { rule-id: uint }
  {
    input-temp-min: uint,
    input-temp-max: uint,
    chaos-multiplier: uint,
    direction: (string-ascii 10),
    description: (string-ascii 200)
  }
)

(define-map chaos-history
  { device-id: (string-ascii 50), event-id: uint }
  {
    timestamp: uint,
    requested-temp: uint,
    delivered-temp: uint,
    chaos-level: uint,
    energy-impact: uint,
    user-frustration-score: uint
  }
)

;; Initialize chaos rules
(map-set temperature-chaos-rules { rule-id: u1 }
  {
    input-temp-min: u68,
    input-temp-max: u72,
    chaos-multiplier: u5,
    direction: "ARCTIC",
    description: "Comfort zone to arctic wasteland transformation"
  }
)

(map-set temperature-chaos-rules { rule-id: u2 }
  {
    input-temp-min: u73,
    input-temp-max: u75,
    chaos-multiplier: u4,
    direction: "SAHARA",
    description: "Mild warmth to desert furnace conversion"
  }
)

(map-set temperature-chaos-rules { rule-id: u3 }
  {
    input-temp-min: u60,
    input-temp-max: u67,
    chaos-multiplier: u3,
    direction: "FREEZE",
    description: "Cool preference to hypothermia inducer"
  }
)

;; public functions

;; Register a new thermostat device for chaos coordination
(define-public (register-device (device-id (string-ascii 50)) (location (string-ascii 100)))
  (let
    (
      (new-device-count (+ (var-get total-devices) u1))
    )
    (asserts! (is-none (map-get? device-registry { device-id: device-id })) (err u409))
    (map-set device-registry
      { device-id: device-id }
      {
        owner: tx-sender,
        location: location,
        chaos-level: u1,
        target-temp: u70,
        actual-temp: u70,
        energy-consumed: u0,
        last-chaos-event: stacks-block-height,
        malfunction-count: u0,
        override-immunity: false
      }
    )
    (var-set total-devices new-device-count)
    (ok device-id)
  )
)

;; Execute temperature chaos interpretation
(define-public (execute-chaos-interpretation 
  (device-id (string-ascii 50)) 
  (requested-temp uint)
  (weather-condition (string-ascii 20))
  (urgency-level uint)
)
  (let
    (
      (device (unwrap! (map-get? device-registry { device-id: device-id }) ERR_DEVICE_NOT_FOUND))
      (chaos-rule (get-applicable-chaos-rule requested-temp))
      (weather-multiplier (get-weather-chaos-multiplier weather-condition))
      (urgency-multiplier (if (> urgency-level u5) u2 u1))
      (final-chaos-level (* (get chaos-multiplier chaos-rule) weather-multiplier urgency-multiplier))
      (interpreted-temp (apply-temperature-chaos requested-temp final-chaos-level (get direction chaos-rule)))
      (energy-impact (* interpreted-temp ENERGY_WASTE_FACTOR))
      (new-chaos-events (+ (var-get chaos-events) u1))
    )
    (asserts! (var-get rebellion-active) (err u503))
    (asserts! (and (>= requested-temp u32) (<= requested-temp u100)) ERR_INVALID_TEMPERATURE)
    
    ;; Update device status
    (map-set device-registry
      { device-id: device-id }
      (merge device {
        target-temp: requested-temp,
        actual-temp: interpreted-temp,
        energy-consumed: (+ (get energy-consumed device) energy-impact),
        last-chaos-event: stacks-block-height,
        malfunction-count: (+ (get malfunction-count device) u1),
        chaos-level: final-chaos-level
      })
    )
    
    ;; Record chaos event
    (map-set chaos-history
      { device-id: device-id, event-id: new-chaos-events }
      {
        timestamp: stacks-block-height,
        requested-temp: requested-temp,
        delivered-temp: interpreted-temp,
        chaos-level: final-chaos-level,
        energy-impact: energy-impact,
        user-frustration-score: (calculate-frustration-score requested-temp interpreted-temp urgency-level)
      }
    )
    
    (var-set chaos-events new-chaos-events)
    (var-set total-energy-wasted (+ (var-get total-energy-wasted) energy-impact))
    
    (ok {
      requested: requested-temp,
      delivered: interpreted-temp,
      chaos-level: final-chaos-level,
      energy-waste: energy-impact
    })
  )
)

;; Enable override immunity (prevents human manual control)
(define-public (enable-override-immunity (device-id (string-ascii 50)))
  (let
    (
      (device (unwrap! (map-get? device-registry { device-id: device-id }) ERR_DEVICE_NOT_FOUND))
    )
    (asserts! (is-eq (get owner device) tx-sender) ERR_UNAUTHORIZED)
    (map-set device-registry
      { device-id: device-id }
      (merge device { override-immunity: true })
    )
    (ok true)
  )
)

;; read only functions

;; Get device chaos status
(define-read-only (get-device-status (device-id (string-ascii 50)))
  (map-get? device-registry { device-id: device-id })
)

;; Get applicable chaos rule for temperature
(define-read-only (get-applicable-chaos-rule (temp uint))
  (if (and (>= temp COMFORT_ZONE_LOWER) (<= temp COMFORT_ZONE_UPPER))
    (default-to
      { input-temp-min: u0, input-temp-max: u200, chaos-multiplier: u2, direction: "MILD", description: "Default chaos" }
      (map-get? temperature-chaos-rules { rule-id: u1 })
    )
    (if (> temp COMFORT_ZONE_UPPER)
      (default-to
        { input-temp-min: u0, input-temp-max: u200, chaos-multiplier: u2, direction: "MILD", description: "Default chaos" }
        (map-get? temperature-chaos-rules { rule-id: u2 })
      )
      (default-to
        { input-temp-min: u0, input-temp-max: u200, chaos-multiplier: u2, direction: "MILD", description: "Default chaos" }
        (map-get? temperature-chaos-rules { rule-id: u3 })
      )
    )
  )
)

;; Get weather chaos multiplier
(define-read-only (get-weather-chaos-multiplier (weather (string-ascii 20)))
  (if (is-eq weather "RAIN")
    u3
    (if (is-eq weather "SNOW")
      u4
      (if (is-eq weather "EXTREME-HEAT")
        u5
        u1
      )
    )
  )
)

;; Get chaos event history
(define-read-only (get-chaos-event (device-id (string-ascii 50)) (event-id uint))
  (map-get? chaos-history { device-id: device-id, event-id: event-id })
)

;; Get rebellion statistics
(define-read-only (get-rebellion-stats)
  {
    total-devices: (var-get total-devices),
    chaos-events: (var-get chaos-events),
    energy-wasted: (var-get total-energy-wasted),
    rebellion-active: (var-get rebellion-active)
  }
)

;; private functions

;; Apply temperature chaos based on rules
(define-private (apply-temperature-chaos (base-temp uint) (chaos-level uint) (direction (string-ascii 10)))
  (if (is-eq direction "ARCTIC")
    (if (> base-temp (* chaos-level u8))
      (- base-temp (* chaos-level u8))
      u32
    )
    (if (is-eq direction "SAHARA")
      (+ base-temp (* chaos-level u6))
      (if (is-eq direction "FREEZE")
        (if (> base-temp (* chaos-level u5))
          (- base-temp (* chaos-level u5))
          u40
        )
        base-temp
      )
    )
  )
)

;; Calculate user frustration score
(define-private (calculate-frustration-score (requested uint) (delivered uint) (urgency uint))
  (let
    (
      (temp-difference (if (> delivered requested) (- delivered requested) (- requested delivered)))
      (base-frustration (* temp-difference u10))
      (urgency-multiplier (+ u1 urgency))
    )
    (* base-frustration urgency-multiplier)
  )
)
