;; Balloon Flight Coordinator
;; A smart contract for assessing weather conditions, coordinating launch sites,
;; and ensuring passenger safety for hot air balloon operations

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-unsafe-conditions (err u105))
(define-constant err-capacity-exceeded (err u106))
(define-constant err-site-unavailable (err u107))

;; Safety thresholds
(define-constant max-wind-speed u15)
(define-constant min-visibility u5)
(define-constant min-temperature 0)
(define-constant max-temperature 100)

;; Data Variables
(define-data-var site-id-nonce uint u0)
(define-data-var flight-id-nonce uint u0)
(define-data-var weather-id-nonce uint u0)
(define-data-var passenger-id-nonce uint u0)

;; Data Maps

;; Launch Sites Registry
(define-map launch-sites
  { site-id: uint }
  {
    site-name: (string-ascii 100),
    location: (string-ascii 200),
    max-capacity: uint,
    is-available: bool,
    operator: principal,
    registration-date: uint
  }
)

;; Weather Conditions
(define-map weather-records
  { weather-id: uint }
  {
    site-id: uint,
    wind-speed-mph: uint,
    wind-direction: (string-ascii 20),
    temperature-f: int,
    visibility-miles: uint,
    pressure-inhg: uint,
    timestamp: uint,
    recorded-by: principal,
    is-safe-for-flight: bool
  }
)

;; Flight Records
(define-map flight-records
  { flight-id: uint }
  {
    site-id: uint,
    scheduled-time: uint,
    pilot: principal,
    balloon-capacity: uint,
    current-passengers: uint,
    weather-id: uint,
    clearance-status: (string-ascii 20),
    flight-status: (string-ascii 20)
  }
)

;; Passenger Manifests
(define-map passenger-manifests
  { passenger-id: uint }
  {
    flight-id: uint,
    passenger-name: (string-ascii 100),
    emergency-contact: (string-ascii 100),
    safety-briefed: bool,
    check-in-status: bool,
    booking-timestamp: uint
  }
)

;; Pilot Certifications
(define-map pilot-certifications
  { pilot: principal }
  {
    pilot-name: (string-ascii 100),
    license-number: (string-ascii 50),
    certification-date: uint,
    expiry-date: uint,
    is-active: bool,
    total-flights: uint
  }
)

;; Safety Inspections
(define-map safety-inspections
  { inspection-id: uint }
  {
    flight-id: uint,
    inspector: principal,
    equipment-check: bool,
    weather-check: bool,
    passenger-count-check: bool,
    inspection-timestamp: uint,
    passed: bool
  }
)

;; Site Availability Slots
(define-map site-time-slots
  { site-id: uint, time-slot: uint }
  { is-booked: bool, flight-id: uint }
)

;; Helper Maps
(define-map site-name-to-id
  { site-name: (string-ascii 100) }
  { site-id: uint }
)

(define-data-var inspection-id-nonce uint u0)

;; Read-Only Functions

(define-read-only (get-launch-site (site-id uint))
  (map-get? launch-sites { site-id: site-id })
)

(define-read-only (get-weather-record (weather-id uint))
  (map-get? weather-records { weather-id: weather-id })
)

(define-read-only (get-flight-record (flight-id uint))
  (map-get? flight-records { flight-id: flight-id })
)

(define-read-only (get-passenger-info (passenger-id uint))
  (map-get? passenger-manifests { passenger-id: passenger-id })
)

(define-read-only (get-pilot-certification (pilot principal))
  (map-get? pilot-certifications { pilot: pilot })
)

(define-read-only (is-site-available (site-id uint) (time-slot uint))
  (match (map-get? site-time-slots { site-id: site-id, time-slot: time-slot })
    slot-data (not (get is-booked slot-data))
    true
  )
)

(define-read-only (check-weather-safety 
  (wind-speed uint)
  (visibility uint)
  (temperature int))
  (and
    (<= wind-speed max-wind-speed)
    (>= visibility min-visibility)
    (>= temperature min-temperature)
    (<= temperature max-temperature)
  )
)

(define-read-only (get-current-site-nonce)
  (ok (var-get site-id-nonce))
)

(define-read-only (get-current-flight-nonce)
  (ok (var-get flight-id-nonce))
)

;; Public Functions

;; Register a launch site
(define-public (register-launch-site
  (site-name (string-ascii 100))
  (location (string-ascii 200))
  (capacity uint))
  (let
    (
      (new-site-id (+ (var-get site-id-nonce) u1))
    )
    ;; Validate inputs
    (asserts! (> (len site-name) u0) err-invalid-input)
    (asserts! (> capacity u0) err-invalid-input)
    
    ;; Store site details
    (map-set launch-sites
      { site-id: new-site-id }
      {
        site-name: site-name,
        location: location,
        max-capacity: capacity,
        is-available: true,
        operator: tx-sender,
        registration-date: block-height
      }
    )
    
    ;; Store name lookup
    (map-set site-name-to-id
      { site-name: site-name }
      { site-id: new-site-id }
    )
    
    ;; Increment nonce
    (var-set site-id-nonce new-site-id)
    (ok new-site-id)
  )
)

;; Register pilot certification
(define-public (register-pilot
  (pilot-name (string-ascii 100))
  (license-number (string-ascii 50))
  (expiry-date uint))
  (begin
    ;; Validate inputs
    (asserts! (> (len pilot-name) u0) err-invalid-input)
    (asserts! (> (len license-number) u0) err-invalid-input)
    (asserts! (is-none (map-get? pilot-certifications { pilot: tx-sender })) err-already-exists)
    
    ;; Register pilot
    (map-set pilot-certifications
      { pilot: tx-sender }
      {
        pilot-name: pilot-name,
        license-number: license-number,
        certification-date: block-height,
        expiry-date: expiry-date,
        is-active: true,
        total-flights: u0
      }
    )
    
    (ok true)
  )
)

;; Record weather conditions
(define-public (record-weather-conditions
  (site-id uint)
  (wind-speed uint)
  (wind-direction (string-ascii 20))
  (temperature int)
  (visibility uint)
  (pressure uint))
  (let
    (
      (new-weather-id (+ (var-get weather-id-nonce) u1))
      (site-data (unwrap! (map-get? launch-sites { site-id: site-id }) err-not-found))
      (is-safe (check-weather-safety wind-speed visibility temperature))
    )
    ;; Validate operator
    (asserts! (is-eq tx-sender (get operator site-data)) err-unauthorized)
    
    ;; Store weather record
    (map-set weather-records
      { weather-id: new-weather-id }
      {
        site-id: site-id,
        wind-speed-mph: wind-speed,
        wind-direction: wind-direction,
        temperature-f: temperature,
        visibility-miles: visibility,
        pressure-inhg: pressure,
        timestamp: block-height,
        recorded-by: tx-sender,
        is-safe-for-flight: is-safe
      }
    )
    
    ;; Increment nonce
    (var-set weather-id-nonce new-weather-id)
    (ok new-weather-id)
  )
)

;; Create flight with clearance determination
(define-public (create-flight
  (site-id uint)
  (scheduled-time uint)
  (balloon-capacity uint)
  (weather-id uint))
  (let
    (
      (new-flight-id (+ (var-get flight-id-nonce) u1))
      (site-data (unwrap! (map-get? launch-sites { site-id: site-id }) err-not-found))
      (pilot-cert (unwrap! (map-get? pilot-certifications { pilot: tx-sender }) err-unauthorized))
      (weather-data (unwrap! (map-get? weather-records { weather-id: weather-id }) err-not-found))
    )
    ;; Validate pilot certification
    (asserts! (get is-active pilot-cert) err-unauthorized)
    (asserts! (> (get expiry-date pilot-cert) block-height) err-unauthorized)
    
    ;; Validate site availability
    (asserts! (get is-available site-data) err-site-unavailable)
    (asserts! (is-site-available site-id scheduled-time) err-site-unavailable)
    
    ;; Check weather safety
    (asserts! (get is-safe-for-flight weather-data) err-unsafe-conditions)
    
    ;; Validate capacity
    (asserts! (<= balloon-capacity (get max-capacity site-data)) err-capacity-exceeded)
    
    ;; Create flight record
    (map-set flight-records
      { flight-id: new-flight-id }
      {
        site-id: site-id,
        scheduled-time: scheduled-time,
        pilot: tx-sender,
        balloon-capacity: balloon-capacity,
        current-passengers: u0,
        weather-id: weather-id,
        clearance-status: "approved",
        flight-status: "scheduled"
      }
    )
    
    ;; Book time slot
    (map-set site-time-slots
      { site-id: site-id, time-slot: scheduled-time }
      { is-booked: true, flight-id: new-flight-id }
    )
    
    ;; Increment nonce
    (var-set flight-id-nonce new-flight-id)
    (ok new-flight-id)
  )
)

;; Add passenger to manifest
(define-public (add-passenger-to-manifest
  (flight-id uint)
  (passenger-name (string-ascii 100))
  (emergency-contact (string-ascii 100)))
  (let
    (
      (new-passenger-id (+ (var-get passenger-id-nonce) u1))
      (flight-data (unwrap! (map-get? flight-records { flight-id: flight-id }) err-not-found))
    )
    ;; Validate pilot authorization
    (asserts! (is-eq tx-sender (get pilot flight-data)) err-unauthorized)
    
    ;; Check capacity
    (asserts! (< (get current-passengers flight-data) (get balloon-capacity flight-data)) err-capacity-exceeded)
    
    ;; Validate inputs
    (asserts! (> (len passenger-name) u0) err-invalid-input)
    
    ;; Add passenger to manifest
    (map-set passenger-manifests
      { passenger-id: new-passenger-id }
      {
        flight-id: flight-id,
        passenger-name: passenger-name,
        emergency-contact: emergency-contact,
        safety-briefed: false,
        check-in-status: false,
        booking-timestamp: block-height
      }
    )
    
    ;; Update passenger count
    (map-set flight-records
      { flight-id: flight-id }
      (merge flight-data { current-passengers: (+ (get current-passengers flight-data) u1) })
    )
    
    ;; Increment nonce
    (var-set passenger-id-nonce new-passenger-id)
    (ok new-passenger-id)
  )
)

;; Mark passenger safety briefing complete
(define-public (complete-safety-briefing
  (passenger-id uint))
  (let
    (
      (passenger-data (unwrap! (map-get? passenger-manifests { passenger-id: passenger-id }) err-not-found))
      (flight-data (unwrap! (map-get? flight-records { flight-id: (get flight-id passenger-data) }) err-not-found))
    )
    ;; Verify pilot authorization
    (asserts! (is-eq tx-sender (get pilot flight-data)) err-unauthorized)
    
    ;; Update briefing status
    (map-set passenger-manifests
      { passenger-id: passenger-id }
      (merge passenger-data { safety-briefed: true })
    )
    
    (ok true)
  )
)

;; Check in passenger
(define-public (check-in-passenger
  (passenger-id uint))
  (let
    (
      (passenger-data (unwrap! (map-get? passenger-manifests { passenger-id: passenger-id }) err-not-found))
      (flight-data (unwrap! (map-get? flight-records { flight-id: (get flight-id passenger-data) }) err-not-found))
    )
    ;; Verify pilot authorization
    (asserts! (is-eq tx-sender (get pilot flight-data)) err-unauthorized)
    
    ;; Require safety briefing first
    (asserts! (get safety-briefed passenger-data) err-invalid-input)
    
    ;; Update check-in status
    (map-set passenger-manifests
      { passenger-id: passenger-id }
      (merge passenger-data { check-in-status: true })
    )
    
    (ok true)
  )
)

;; Conduct safety inspection
(define-public (conduct-safety-inspection
  (flight-id uint)
  (equipment-check bool)
  (weather-check bool)
  (passenger-count-check bool))
  (let
    (
      (new-inspection-id (+ (var-get inspection-id-nonce) u1))
      (flight-data (unwrap! (map-get? flight-records { flight-id: flight-id }) err-not-found))
      (inspection-passed (and equipment-check (and weather-check passenger-count-check)))
    )
    ;; Create inspection record
    (map-set safety-inspections
      { inspection-id: new-inspection-id }
      {
        flight-id: flight-id,
        inspector: tx-sender,
        equipment-check: equipment-check,
        weather-check: weather-check,
        passenger-count-check: passenger-count-check,
        inspection-timestamp: block-height,
        passed: inspection-passed
      }
    )
    
    ;; Increment nonce
    (var-set inspection-id-nonce new-inspection-id)
    (ok new-inspection-id)
  )
)

;; Update flight status
(define-public (update-flight-status
  (flight-id uint)
  (new-status (string-ascii 20)))
  (let
    (
      (flight-data (unwrap! (map-get? flight-records { flight-id: flight-id }) err-not-found))
      (pilot-cert (unwrap! (map-get? pilot-certifications { pilot: tx-sender }) err-unauthorized))
    )
    ;; Verify pilot authorization
    (asserts! (is-eq tx-sender (get pilot flight-data)) err-unauthorized)
    
    ;; Update status
    (map-set flight-records
      { flight-id: flight-id }
      (merge flight-data { flight-status: new-status })
    )
    
    ;; If completed, increment pilot flight count
    (if (is-eq new-status "completed")
      (map-set pilot-certifications
        { pilot: tx-sender }
        (merge pilot-cert { total-flights: (+ (get total-flights pilot-cert) u1) })
      )
      true
    )
    
    (ok true)
  )
)

;; Cancel flight
(define-public (cancel-flight (flight-id uint))
  (let
    (
      (flight-data (unwrap! (map-get? flight-records { flight-id: flight-id }) err-not-found))
    )
    ;; Verify pilot authorization
    (asserts! (is-eq tx-sender (get pilot flight-data)) err-unauthorized)
    
    ;; Update status
    (map-set flight-records
      { flight-id: flight-id }
      (merge flight-data { 
        flight-status: "cancelled",
        clearance-status: "revoked"
      })
    )
    
    ;; Free up time slot
    (map-set site-time-slots
      { site-id: (get site-id flight-data), time-slot: (get scheduled-time flight-data) }
      { is-booked: false, flight-id: u0 }
    )
    
    (ok true)
  )
)

;; Update site availability
(define-public (update-site-availability
  (site-id uint)
  (is-available bool))
  (let
    (
      (site-data (unwrap! (map-get? launch-sites { site-id: site-id }) err-not-found))
    )
    ;; Verify operator
    (asserts! (is-eq tx-sender (get operator site-data)) err-unauthorized)
    
    ;; Update availability
    (map-set launch-sites
      { site-id: site-id }
      (merge site-data { is-available: is-available })
    )
    
    (ok true)
  )
)
