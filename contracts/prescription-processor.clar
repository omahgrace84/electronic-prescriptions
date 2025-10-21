;; Prescription Processor Smart Contract
;; Processes electronic prescriptions with drug interaction checking and fraud prevention

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-prescription (err u103))
(define-constant err-already-filled (err u104))
(define-constant err-drug-interaction (err u105))
(define-constant err-controlled-substance (err u106))
(define-constant err-prescription-expired (err u107))
(define-constant err-patient-allergy (err u108))
(define-constant err-invalid-quantity (err u109))
(define-constant err-pharmacy-not-authorized (err u110))

;; Prescription Status Constants
(define-constant status-pending u1)
(define-constant status-verified u2)
(define-constant status-filled u3)
(define-constant status-cancelled u4)
(define-constant status-expired u5)
(define-constant status-rejected u6)

;; Drug Schedule Constants (DEA Controlled Substances)
(define-constant schedule-none u0)
(define-constant schedule-i u1)
(define-constant schedule-ii u2)
(define-constant schedule-iii u3)
(define-constant schedule-iv u4)
(define-constant schedule-v u5)

;; Interaction Severity Constants
(define-constant interaction-none u0)
(define-constant interaction-minor u1)
(define-constant interaction-moderate u2)
(define-constant interaction-major u3)
(define-constant interaction-contraindicated u4)

;; Data Variables
(define-data-var next-prescription-id uint u1)
(define-data-var next-fill-id uint u1)
(define-data-var next-interaction-id uint u1)
(define-data-var total-prescriptions uint u0)
(define-data-var total-filled uint u0)
(define-data-var total-interactions-flagged uint u0)

;; Data Maps
;; Electronic prescription records
(define-map prescriptions
  { prescription-id: uint }
  {
    prescriber: principal,
    patient: principal,
    pharmacy: (optional principal),
    drug-name: (string-ascii 100),
    drug-ndc: (string-ascii 20),
    strength: (string-ascii 50),
    dosage-form: (string-ascii 50),
    quantity: uint,
    days-supply: uint,
    refills: uint,
    refills-remaining: uint,
    directions: (string-ascii 500),
    indication: (string-ascii 200),
    prescribed-date: uint,
    expiry-date: uint,
    status: uint,
    controlled-schedule: uint,
    dea-number: (string-ascii 20),
    generic-substitution: bool,
    priority: uint,
    last-updated: uint
  }
)

;; Patient medication profiles
(define-map patient-profiles
  { patient: principal }
  {
    allergies: (list 20 (string-ascii 100)),
    current-medications: (list 50 uint),
    medical-conditions: (list 30 (string-ascii 100)),
    insurance-info: (string-ascii 200),
    preferred-pharmacy: (optional principal),
    emergency-contact: (string-ascii 100),
    date-of-birth: uint,
    weight-kg: uint,
    height-cm: uint
  }
)

;; Authorized prescribers (doctors, NPs, PAs)
(define-map authorized-prescribers
  { prescriber: principal }
  {
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    dea-number: (string-ascii 20),
    npi-number: (string-ascii 15),
    specialty: (string-ascii 100),
    practice-location: (string-ascii 200),
    prescribing-authority: (list 10 uint),
    registration-date: uint,
    active: bool,
    prescriptions-written: uint
  }
)

;; Authorized pharmacies
(define-map authorized-pharmacies
  { pharmacy: principal }
  {
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    dea-number: (string-ascii 20),
    npi-number: (string-ascii 15),
    address: (string-ascii 300),
    phone: (string-ascii 20),
    controlled-substance-license: bool,
    specialty-services: (list 10 (string-ascii 50)),
    registration-date: uint,
    active: bool,
    prescriptions-filled: uint
  }
)

;; Drug interaction database
(define-map drug-interactions
  { interaction-id: uint }
  {
    drug-a: (string-ascii 100),
    drug-b: (string-ascii 100),
    interaction-type: (string-ascii 100),
    severity: uint,
    mechanism: (string-ascii 300),
    clinical-effect: (string-ascii 500),
    management: (string-ascii 500),
    evidence-level: (string-ascii 50),
    references: (string-ascii 200)
  }
)

;; Prescription fill records
(define-map prescription-fills
  { fill-id: uint }
  {
    prescription-id: uint,
    pharmacy: principal,
    pharmacist: principal,
    fill-date: uint,
    quantity-dispensed: uint,
    days-supply-dispensed: uint,
    generic-dispensed: bool,
    generic-name: (optional (string-ascii 100)),
    insurance-covered: bool,
    copay-amount: uint,
    total-cost: uint,
    counseling-provided: bool,
    fill-type: (string-ascii 50)
  }
)

;; Drug formulary and insurance coverage
(define-map drug-formulary
  { drug-ndc: (string-ascii 20) }
  {
    drug-name: (string-ascii 100),
    brand-name: (string-ascii 100),
    generic-available: bool,
    formulary-tier: uint,
    prior-auth-required: bool,
    quantity-limits: (optional uint),
    step-therapy-required: bool,
    coverage-restrictions: (string-ascii 300)
  }
)

;; Prescription monitoring program records
(define-map pdmp-records
  { prescription-id: uint }
  {
    patient: principal,
    prescriber: principal,
    pharmacy: principal,
    drug-name: (string-ascii 100),
    controlled-schedule: uint,
    quantity: uint,
    days-supply: uint,
    fill-date: uint,
    reported-date: uint,
    state: (string-ascii 5)
  }
)

;; Private Functions

;; Check if caller is contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

;; Check if caller is authorized prescriber
(define-private (is-authorized-prescriber (prescriber principal))
  (match (map-get? authorized-prescribers { prescriber: prescriber })
    prescriber-info (get active prescriber-info)
    false
  )
)

;; Check if caller is authorized pharmacy
(define-private (is-authorized-pharmacy (pharmacy principal))
  (match (map-get? authorized-pharmacies { pharmacy: pharmacy })
    pharmacy-info (get active pharmacy-info)
    false
  )
)

;; Get current timestamp
(define-private (get-current-time)
  stacks-block-height
)

;; Validate prescription data
(define-private (validate-prescription-data
                  (drug-name (string-ascii 100))
                  (quantity uint)
                  (days-supply uint)
                  (expiry-date uint))
  (and
    (> (len drug-name) u0)
    (> quantity u0)
    (> days-supply u0)
    (> expiry-date (get-current-time))
  )
)

;; Check for drug interactions
(define-private (check-drug-interactions (patient principal) (new-drug (string-ascii 100)))
  (match (map-get? patient-profiles { patient: patient })
    profile
      ;; In a real implementation, this would check against current medications
      ;; For now, return low interaction level as placeholder
      interaction-minor
    interaction-none
  )
)

;; Check patient allergies
(define-private (check-patient-allergies (patient principal) (drug-name (string-ascii 100)))
  (match (map-get? patient-profiles { patient: patient })
    profile
      ;; In a real implementation, this would check drug against allergy list
      ;; For now, return false (no allergy) as placeholder
      false
    false
  )
)

;; Calculate expiry date (1 year from prescription date)
(define-private (calculate-expiry-date (prescribed-date uint))
  (+ prescribed-date u52560) ;; Approximate blocks in a year
)

;; Determine if prescription requires DEA number
(define-private (requires-dea-number (controlled-schedule uint))
  (> controlled-schedule schedule-none)
)

;; Public Functions

;; Register authorized prescriber
(define-public (register-prescriber
                 (prescriber principal)
                 (name (string-ascii 100))
                 (license-number (string-ascii 50))
                 (dea-number (string-ascii 20))
                 (npi-number (string-ascii 15))
                 (specialty (string-ascii 100))
                 (practice-location (string-ascii 200))
                 (prescribing-authority (list 10 uint)))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (map-set authorized-prescribers
      { prescriber: prescriber }
      {
        name: name,
        license-number: license-number,
        dea-number: dea-number,
        npi-number: npi-number,
        specialty: specialty,
        practice-location: practice-location,
        prescribing-authority: prescribing-authority,
        registration-date: (get-current-time),
        active: true,
        prescriptions-written: u0
      }
    )
    (ok true)
  )
)

;; Register authorized pharmacy
(define-public (register-pharmacy
                 (pharmacy principal)
                 (name (string-ascii 100))
                 (license-number (string-ascii 50))
                 (dea-number (string-ascii 20))
                 (npi-number (string-ascii 15))
                 (address (string-ascii 300))
                 (phone (string-ascii 20))
                 (controlled-substance-license bool)
                 (specialty-services (list 10 (string-ascii 50))))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (map-set authorized-pharmacies
      { pharmacy: pharmacy }
      {
        name: name,
        license-number: license-number,
        dea-number: dea-number,
        npi-number: npi-number,
        address: address,
        phone: phone,
        controlled-substance-license: controlled-substance-license,
        specialty-services: specialty-services,
        registration-date: (get-current-time),
        active: true,
        prescriptions-filled: u0
      }
    )
    (ok true)
  )
)

;; Create patient profile
(define-public (create-patient-profile
                 (patient principal)
                 (allergies (list 20 (string-ascii 100)))
                 (medical-conditions (list 30 (string-ascii 100)))
                 (insurance-info (string-ascii 200))
                 (emergency-contact (string-ascii 100))
                 (date-of-birth uint)
                 (weight-kg uint)
                 (height-cm uint))
  (begin
    ;; Allow patient or authorized prescriber to create profile
    (asserts! (or
      (is-eq tx-sender patient)
      (is-authorized-prescriber tx-sender)
    ) err-unauthorized)
    
    (map-set patient-profiles
      { patient: patient }
      {
        allergies: allergies,
        current-medications: (list),
        medical-conditions: medical-conditions,
        insurance-info: insurance-info,
        preferred-pharmacy: none,
        emergency-contact: emergency-contact,
        date-of-birth: date-of-birth,
        weight-kg: weight-kg,
        height-cm: height-cm
      }
    )
    (ok true)
  )
)

;; Issue electronic prescription
(define-public (issue-prescription
                 (patient principal)
                 (drug-name (string-ascii 100))
                 (drug-ndc (string-ascii 20))
                 (strength (string-ascii 50))
                 (dosage-form (string-ascii 50))
                 (quantity uint)
                 (days-supply uint)
                 (refills uint)
                 (directions (string-ascii 500))
                 (indication (string-ascii 200))
                 (controlled-schedule uint)
                 (dea-number (string-ascii 20))
                 (generic-substitution bool))
  (let
    (
      (prescription-id (var-get next-prescription-id))
      (current-time (get-current-time))
      (expiry-date (calculate-expiry-date current-time))
      (interaction-level (check-drug-interactions patient drug-name))
      (has-allergy (check-patient-allergies patient drug-name))
    )
    (begin
      ;; Verify caller is authorized prescriber
      (asserts! (is-authorized-prescriber tx-sender) err-unauthorized)
      
      ;; Validate prescription data
      (asserts! (validate-prescription-data drug-name quantity days-supply expiry-date) err-invalid-prescription)
      
      ;; Check for patient allergies
      (asserts! (not has-allergy) err-patient-allergy)
      
      ;; Check for major drug interactions
      (asserts! (<= interaction-level interaction-moderate) err-drug-interaction)
      
      ;; Verify DEA number for controlled substances
      (if (requires-dea-number controlled-schedule)
        (asserts! (> (len dea-number) u0) err-controlled-substance)
        true
      )
      
      ;; Create prescription record
      (map-set prescriptions
        { prescription-id: prescription-id }
        {
          prescriber: tx-sender,
          patient: patient,
          pharmacy: none,
          drug-name: drug-name,
          drug-ndc: drug-ndc,
          strength: strength,
          dosage-form: dosage-form,
          quantity: quantity,
          days-supply: days-supply,
          refills: refills,
          refills-remaining: refills,
          directions: directions,
          indication: indication,
          prescribed-date: current-time,
          expiry-date: expiry-date,
          status: status-pending,
          controlled-schedule: controlled-schedule,
          dea-number: dea-number,
          generic-substitution: generic-substitution,
          priority: u1,
          last-updated: current-time
        }
      )
      
      ;; Update prescriber statistics
      (match (map-get? authorized-prescribers { prescriber: tx-sender })
        prescriber-info
          (map-set authorized-prescribers
            { prescriber: tx-sender }
            (merge prescriber-info {
              prescriptions-written: (+ (get prescriptions-written prescriber-info) u1)
            })
          )
        false
      )
      
      ;; Track interaction if flagged
      (if (> interaction-level interaction-none)
        (var-set total-interactions-flagged (+ (var-get total-interactions-flagged) u1))
        true
      )
      
      ;; Update counters
      (var-set next-prescription-id (+ prescription-id u1))
      (var-set total-prescriptions (+ (var-get total-prescriptions) u1))
      
      (ok prescription-id)
    )
  )
)

;; Fill prescription at pharmacy
(define-public (fill-prescription
                 (prescription-id uint)
                 (pharmacist principal)
                 (quantity-dispensed uint)
                 (generic-dispensed bool)
                 (generic-name (optional (string-ascii 100)))
                 (insurance-covered bool)
                 (copay-amount uint)
                 (total-cost uint))
  (let
    (
      (fill-id (var-get next-fill-id))
      (current-time (get-current-time))
      (prescription-info (unwrap! (map-get? prescriptions { prescription-id: prescription-id }) err-not-found))
      (days-supply-dispensed (get days-supply prescription-info))
    )
    (begin
      ;; Verify caller is authorized pharmacy
      (asserts! (is-authorized-pharmacy tx-sender) err-unauthorized)
      
      ;; Check prescription status
      (asserts! (is-eq (get status prescription-info) status-pending) err-already-filled)
      
      ;; Check prescription not expired
      (asserts! (> (get expiry-date prescription-info) current-time) err-prescription-expired)
      
      ;; Validate quantity
      (asserts! (<= quantity-dispensed (get quantity prescription-info)) err-invalid-quantity)
      
      ;; Check controlled substance license if needed
      (if (> (get controlled-schedule prescription-info) schedule-none)
        (begin
          (match (map-get? authorized-pharmacies { pharmacy: tx-sender })
            pharmacy-info
              (if (get controlled-substance-license pharmacy-info)
                true
                (asserts! false err-controlled-substance)
              )
            (asserts! false err-not-found)
          )
        )
        true
      )
      
      ;; Record prescription fill
      (map-set prescription-fills
        { fill-id: fill-id }
        {
          prescription-id: prescription-id,
          pharmacy: tx-sender,
          pharmacist: pharmacist,
          fill-date: current-time,
          quantity-dispensed: quantity-dispensed,
          days-supply-dispensed: days-supply-dispensed,
          generic-dispensed: generic-dispensed,
          generic-name: generic-name,
          insurance-covered: insurance-covered,
          copay-amount: copay-amount,
          total-cost: total-cost,
          counseling-provided: true,
          fill-type: "New"
        }
      )
      
      ;; Update prescription status
      (map-set prescriptions
        { prescription-id: prescription-id }
        (merge prescription-info {
          status: status-filled,
          pharmacy: (some tx-sender),
          last-updated: current-time
        })
      )
      
      ;; Add to PDMP if controlled substance
      (if (> (get controlled-schedule prescription-info) schedule-none)
        (map-set pdmp-records
          { prescription-id: prescription-id }
          {
            patient: (get patient prescription-info),
            prescriber: (get prescriber prescription-info),
            pharmacy: tx-sender,
            drug-name: (get drug-name prescription-info),
            controlled-schedule: (get controlled-schedule prescription-info),
            quantity: quantity-dispensed,
            days-supply: days-supply-dispensed,
            fill-date: current-time,
            reported-date: current-time,
            state: "CA"
          }
        )
        true
      )
      
      ;; Update pharmacy statistics
      (match (map-get? authorized-pharmacies { pharmacy: tx-sender })
        pharmacy-info
          (map-set authorized-pharmacies
            { pharmacy: tx-sender }
            (merge pharmacy-info {
              prescriptions-filled: (+ (get prescriptions-filled pharmacy-info) u1)
            })
          )
        false
      )
      
      ;; Update counters
      (var-set next-fill-id (+ fill-id u1))
      (var-set total-filled (+ (var-get total-filled) u1))
      
      (ok fill-id)
    )
  )
)

;; Update prescription status
(define-public (update-prescription-status
                 (prescription-id uint)
                 (new-status uint))
  (let
    (
      (prescription-info (unwrap! (map-get? prescriptions { prescription-id: prescription-id }) err-not-found))
      (current-time (get-current-time))
    )
    (begin
      ;; Verify caller is prescriber, patient, or authorized pharmacy
      (asserts! (or
        (is-eq tx-sender (get prescriber prescription-info))
        (is-eq tx-sender (get patient prescription-info))
        (match (get pharmacy prescription-info)
          pharmacy (is-eq tx-sender pharmacy)
          false
        )
      ) err-unauthorized)
      
      ;; Update prescription status
      (map-set prescriptions
        { prescription-id: prescription-id }
        (merge prescription-info {
          status: new-status,
          last-updated: current-time
        })
      )
      
      (ok true)
    )
  )
)

;; Read-only functions

;; Get prescription information
(define-read-only (get-prescription (prescription-id uint))
  (map-get? prescriptions { prescription-id: prescription-id })
)

;; Get patient profile
(define-read-only (get-patient-profile (patient principal))
  (map-get? patient-profiles { patient: patient })
)

;; Get prescriber information
(define-read-only (get-prescriber-info (prescriber principal))
  (map-get? authorized-prescribers { prescriber: prescriber })
)

;; Get pharmacy information
(define-read-only (get-pharmacy-info (pharmacy principal))
  (map-get? authorized-pharmacies { pharmacy: pharmacy })
)

;; Get prescription fill record
(define-read-only (get-fill-record (fill-id uint))
  (map-get? prescription-fills { fill-id: fill-id })
)

;; Get drug interaction information
(define-read-only (get-drug-interaction (interaction-id uint))
  (map-get? drug-interactions { interaction-id: interaction-id })
)

;; Get PDMP record
(define-read-only (get-pdmp-record (prescription-id uint))
  (map-get? pdmp-records { prescription-id: prescription-id })
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-prescriptions: (var-get total-prescriptions),
    total-filled: (var-get total-filled),
    total-interactions-flagged: (var-get total-interactions-flagged),
    next-prescription-id: (var-get next-prescription-id)
  }
)

;; Check if prescriber is authorized
(define-read-only (is-prescriber-authorized (prescriber principal))
  (is-authorized-prescriber prescriber)
)

;; Check if pharmacy is authorized
(define-read-only (is-pharmacy-authorized (pharmacy principal))
  (is-authorized-pharmacy pharmacy)
)

;; Verify prescription authenticity
(define-read-only (verify-prescription (prescription-id uint))
  (match (map-get? prescriptions { prescription-id: prescription-id })
    prescription-info
      {
        valid: true,
        status: (get status prescription-info),
        expired: (< (get expiry-date prescription-info) (get-current-time)),
        prescriber: (get prescriber prescription-info),
        patient: (get patient prescription-info)
      }
    { valid: false, status: u0, expired: true, prescriber: tx-sender, patient: tx-sender }
  )
)
