;; Defender Caseload Coordinator
;; Manages case assignments, attorney workload tracking, and court appearance coordination

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-not-found (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-workload-exceeded (err u105))
(define-constant err-conflict-exists (err u106))
(define-constant err-case-closed (err u107))

;; Data Variables
(define-data-var case-counter uint u0)
(define-data-var attorney-counter uint u0)
(define-data-var appearance-counter uint u0)
(define-data-var outcome-counter uint u0)

;; Data Maps

;; Case Registry
(define-map cases
    { case-id: uint }
    {
        case-number: (string-ascii 50),
        defendant-id: (string-ascii 100),
        defendant-name: (string-ascii 200),
        charge-description: (string-ascii 500),
        case-type: (string-ascii 50),
        severity-level: uint,
        filing-date: uint,
        assigned-attorney: (optional principal),
        court-location: (string-ascii 100),
        status: (string-ascii 30),
        is-active: bool,
        complexity-score: uint,
        created-at: uint,
        created-by: principal
    }
)

;; Attorney Profiles
(define-map attorneys
    { attorney-id: principal }
    {
        attorney-name: (string-ascii 200),
        bar-number: (string-ascii 50),
        specializations: (string-ascii 300),
        experience-level: uint,
        max-caseload: uint,
        current-caseload: uint,
        total-cases-handled: uint,
        is-active: bool,
        certification-date: uint,
        office-location: (string-ascii 100)
    }
)

;; Court Appearances
(define-map court-appearances
    { appearance-id: uint }
    {
        case-id: uint,
        attorney-id: principal,
        appearance-date: uint,
        appearance-time: uint,
        court-room: (string-ascii 50),
        appearance-type: (string-ascii 100),
        status: (string-ascii 30),
        is-covered: bool,
        coverage-attorney: (optional principal),
        continuance-requested: bool,
        notes: (string-ascii 500)
    }
)

;; Case Outcomes
(define-map case-outcomes
    { outcome-id: uint }
    {
        case-id: uint,
        attorney-id: principal,
        disposition: (string-ascii 100),
        disposition-date: uint,
        plea-type: (optional (string-ascii 50)),
        sentence: (optional (string-ascii 300)),
        appeal-filed: bool,
        client-satisfaction: (optional uint),
        case-duration-days: uint,
        outcome-type: (string-ascii 50)
    }
)

;; Attorney Workload Tracking
(define-map workload-metrics
    { attorney-id: principal, period: uint }
    {
        total-cases: uint,
        felony-cases: uint,
        misdemeanor-cases: uint,
        juvenile-cases: uint,
        appeal-cases: uint,
        complexity-total: uint,
        court-appearances: uint,
        cases-closed: uint,
        updated-at: uint
    }
)

;; Case Assignment History
(define-map assignment-history
    { case-id: uint, sequence: uint }
    {
        attorney-id: principal,
        assigned-date: uint,
        reason: (string-ascii 200),
        assigned-by: principal,
        is-current: bool
    }
)

;; Conflict Registry
(define-map conflicts
    { attorney-id: principal, case-id: uint }
    { 
        conflict-type: (string-ascii 100),
        reported-date: uint,
        reported-by: principal,
        resolved: bool
    }
)

;; Authorization
(define-map authorized-users
    { user: principal }
    { 
        authorized: bool,
        role: (string-ascii 30)
    }
)

;; Case Type Configuration
(define-map case-type-config
    { case-type: (string-ascii 50) }
    {
        base-complexity: uint,
        max-per-attorney: uint,
        requires-specialization: bool,
        specialization-required: (string-ascii 100)
    }
)

;; Read-only functions

(define-read-only (get-case (case-id uint))
    (map-get? cases { case-id: case-id })
)

(define-read-only (get-attorney (attorney-id principal))
    (map-get? attorneys { attorney-id: attorney-id })
)

(define-read-only (get-court-appearance (appearance-id uint))
    (map-get? court-appearances { appearance-id: appearance-id })
)

(define-read-only (get-case-outcome (outcome-id uint))
    (map-get? case-outcomes { outcome-id: outcome-id })
)

(define-read-only (get-workload-metrics (attorney-id principal) (period uint))
    (map-get? workload-metrics { attorney-id: attorney-id, period: period })
)

(define-read-only (get-assignment-history (case-id uint) (sequence uint))
    (map-get? assignment-history { case-id: case-id, sequence: sequence })
)

(define-read-only (has-conflict (attorney-id principal) (case-id uint))
    (is-some (map-get? conflicts { attorney-id: attorney-id, case-id: case-id }))
)

(define-read-only (is-authorized (user principal))
    (default-to false (get authorized (map-get? authorized-users { user: user })))
)

(define-read-only (check-attorney-capacity (attorney-id principal))
    (match (get-attorney attorney-id)
        attorney 
            (< (get current-caseload attorney) (get max-caseload attorney))
        false
    )
)

(define-read-only (calculate-attorney-workload (attorney-id principal))
    (match (get-attorney attorney-id)
        attorney (get current-caseload attorney)
        u0
    )
)

;; Public functions

;; Register attorney
(define-public (register-attorney
    (attorney-id principal)
    (attorney-name (string-ascii 200))
    (bar-number (string-ascii 50))
    (specializations (string-ascii 300))
    (experience-level uint)
    (max-caseload uint)
    (office-location (string-ascii 100))
    (certification-date uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-none (get-attorney attorney-id)) err-already-exists)
        
        (ok (map-set attorneys
            { attorney-id: attorney-id }
            {
                attorney-name: attorney-name,
                bar-number: bar-number,
                specializations: specializations,
                experience-level: experience-level,
                max-caseload: max-caseload,
                current-caseload: u0,
                total-cases-handled: u0,
                is-active: true,
                certification-date: certification-date,
                office-location: office-location
            }
        ))
    )
)

;; Register new case
(define-public (register-case
    (case-number (string-ascii 50))
    (defendant-id (string-ascii 100))
    (defendant-name (string-ascii 200))
    (charge-description (string-ascii 500))
    (case-type (string-ascii 50))
    (severity-level uint)
    (filing-date uint)
    (court-location (string-ascii 100))
    (complexity-score uint))
    (let
        (
            (new-case-id (+ (var-get case-counter) u1))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        
        (map-set cases
            { case-id: new-case-id }
            {
                case-number: case-number,
                defendant-id: defendant-id,
                defendant-name: defendant-name,
                charge-description: charge-description,
                case-type: case-type,
                severity-level: severity-level,
                filing-date: filing-date,
                assigned-attorney: none,
                court-location: court-location,
                status: "pending-assignment",
                is-active: true,
                complexity-score: complexity-score,
                created-at: filing-date,
                created-by: tx-sender
            }
        )
        
        (var-set case-counter new-case-id)
        (ok new-case-id)
    )
)

;; Assign case to attorney
(define-public (assign-case-to-attorney
    (case-id uint)
    (attorney-id principal)
    (reason (string-ascii 200)))
    (let
        (
            (case-data (unwrap! (get-case case-id) err-not-found))
            (attorney-data (unwrap! (get-attorney attorney-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        (asserts! (get is-active case-data) err-case-closed)
        (asserts! (get is-active attorney-data) err-not-authorized)
        (asserts! (not (has-conflict attorney-id case-id)) err-conflict-exists)
        (asserts! (< (get current-caseload attorney-data) (get max-caseload attorney-data)) err-workload-exceeded)
        
        ;; Update case with attorney assignment
        (map-set cases
            { case-id: case-id }
            (merge case-data { 
                assigned-attorney: (some attorney-id),
                status: "active"
            })
        )
        
        ;; Update attorney caseload
        (map-set attorneys
            { attorney-id: attorney-id }
            (merge attorney-data { 
                current-caseload: (+ (get current-caseload attorney-data) u1),
                total-cases-handled: (+ (get total-cases-handled attorney-data) u1)
            })
        )
        
        ;; Record assignment history
        (map-set assignment-history
            { case-id: case-id, sequence: u1 }
            {
                attorney-id: attorney-id,
                assigned-date: block-height,
                reason: reason,
                assigned-by: tx-sender,
                is-current: true
            }
        )
        
        (ok true)
    )
)

;; Schedule court appearance
(define-public (schedule-court-appearance
    (case-id uint)
    (attorney-id principal)
    (appearance-date uint)
    (appearance-time uint)
    (court-room (string-ascii 50))
    (appearance-type (string-ascii 100)))
    (let
        (
            (new-appearance-id (+ (var-get appearance-counter) u1))
            (case-data (unwrap! (get-case case-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        (asserts! (get is-active case-data) err-case-closed)
        
        (map-set court-appearances
            { appearance-id: new-appearance-id }
            {
                case-id: case-id,
                attorney-id: attorney-id,
                appearance-date: appearance-date,
                appearance-time: appearance-time,
                court-room: court-room,
                appearance-type: appearance-type,
                status: "scheduled",
                is-covered: false,
                coverage-attorney: none,
                continuance-requested: false,
                notes: ""
            }
        )
        
        (var-set appearance-counter new-appearance-id)
        (ok new-appearance-id)
    )
)

;; Request coverage for court appearance
(define-public (request-coverage
    (appearance-id uint)
    (coverage-attorney principal)
    (notes (string-ascii 500)))
    (let
        (
            (appearance (unwrap! (get-court-appearance appearance-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        (asserts! (not (has-conflict coverage-attorney (get case-id appearance))) err-conflict-exists)
        
        (ok (map-set court-appearances
            { appearance-id: appearance-id }
            (merge appearance {
                is-covered: true,
                coverage-attorney: (some coverage-attorney),
                notes: notes
            })
        ))
    )
)

;; Update case status
(define-public (update-case-status
    (case-id uint)
    (new-status (string-ascii 30)))
    (let
        (
            (case-data (unwrap! (get-case case-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        
        (ok (map-set cases
            { case-id: case-id }
            (merge case-data { status: new-status })
        ))
    )
)

;; Record case outcome
(define-public (record-case-outcome
    (case-id uint)
    (disposition (string-ascii 100))
    (disposition-date uint)
    (plea-type (optional (string-ascii 50)))
    (sentence (optional (string-ascii 300)))
    (appeal-filed bool)
    (client-satisfaction (optional uint))
    (outcome-type (string-ascii 50)))
    (let
        (
            (case-data (unwrap! (get-case case-id) err-not-found))
            (attorney-id (unwrap! (get assigned-attorney case-data) err-not-found))
            (attorney-data (unwrap! (get-attorney attorney-id) err-not-found))
            (new-outcome-id (+ (var-get outcome-counter) u1))
            (case-duration (- disposition-date (get filing-date case-data)))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        
        ;; Record outcome
        (map-set case-outcomes
            { outcome-id: new-outcome-id }
            {
                case-id: case-id,
                attorney-id: attorney-id,
                disposition: disposition,
                disposition-date: disposition-date,
                plea-type: plea-type,
                sentence: sentence,
                appeal-filed: appeal-filed,
                client-satisfaction: client-satisfaction,
                case-duration-days: case-duration,
                outcome-type: outcome-type
            }
        )
        
        ;; Update case status
        (map-set cases
            { case-id: case-id }
            (merge case-data { 
                status: "closed",
                is-active: false
            })
        )
        
        ;; Update attorney caseload
        (map-set attorneys
            { attorney-id: attorney-id }
            (merge attorney-data { 
                current-caseload: (- (get current-caseload attorney-data) u1)
            })
        )
        
        (var-set outcome-counter new-outcome-id)
        (ok new-outcome-id)
    )
)

;; Report conflict of interest
(define-public (report-conflict
    (attorney-id principal)
    (case-id uint)
    (conflict-type (string-ascii 100)))
    (begin
        (asserts! (is-authorized tx-sender) err-not-authorized)
        
        (ok (map-set conflicts
            { attorney-id: attorney-id, case-id: case-id }
            {
                conflict-type: conflict-type,
                reported-date: block-height,
                reported-by: tx-sender,
                resolved: false
            }
        ))
    )
)

;; Reassign case
(define-public (reassign-case
    (case-id uint)
    (new-attorney-id principal)
    (reason (string-ascii 200)))
    (let
        (
            (case-data (unwrap! (get-case case-id) err-not-found))
            (old-attorney-id (unwrap! (get assigned-attorney case-data) err-not-found))
            (old-attorney-data (unwrap! (get-attorney old-attorney-id) err-not-found))
            (new-attorney-data (unwrap! (get-attorney new-attorney-id) err-not-found))
        )
        (asserts! (is-authorized tx-sender) err-not-authorized)
        (asserts! (get is-active case-data) err-case-closed)
        (asserts! (not (has-conflict new-attorney-id case-id)) err-conflict-exists)
        (asserts! (< (get current-caseload new-attorney-data) (get max-caseload new-attorney-data)) err-workload-exceeded)
        
        ;; Update case assignment
        (map-set cases
            { case-id: case-id }
            (merge case-data { assigned-attorney: (some new-attorney-id) })
        )
        
        ;; Decrease old attorney caseload
        (map-set attorneys
            { attorney-id: old-attorney-id }
            (merge old-attorney-data { 
                current-caseload: (- (get current-caseload old-attorney-data) u1)
            })
        )
        
        ;; Increase new attorney caseload
        (map-set attorneys
            { attorney-id: new-attorney-id }
            (merge new-attorney-data { 
                current-caseload: (+ (get current-caseload new-attorney-data) u1),
                total-cases-handled: (+ (get total-cases-handled new-attorney-data) u1)
            })
        )
        
        ;; Mark old assignment as not current
        (map-set assignment-history
            { case-id: case-id, sequence: u1 }
            (merge (unwrap! (get-assignment-history case-id u1) err-not-found) { is-current: false })
        )
        
        ;; Record new assignment
        (map-set assignment-history
            { case-id: case-id, sequence: u2 }
            {
                attorney-id: new-attorney-id,
                assigned-date: block-height,
                reason: reason,
                assigned-by: tx-sender,
                is-current: true
            }
        )
        
        (ok true)
    )
)

;; Configure case type
(define-public (configure-case-type
    (case-type (string-ascii 50))
    (base-complexity uint)
    (max-per-attorney uint)
    (requires-specialization bool)
    (specialization-required (string-ascii 100)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (ok (map-set case-type-config
            { case-type: case-type }
            {
                base-complexity: base-complexity,
                max-per-attorney: max-per-attorney,
                requires-specialization: requires-specialization,
                specialization-required: specialization-required
            }
        ))
    )
)

;; Authorize user
(define-public (authorize-user (user principal) (role (string-ascii 30)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set authorized-users 
            { user: user } 
            { authorized: true, role: role }
        ))
    )
)

;; Revoke user authorization
(define-public (revoke-user (user principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (map-set authorized-users 
            { user: user } 
            { authorized: false, role: "" }
        ))
    )
)


;; title: defender-caseload-coordinator
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

