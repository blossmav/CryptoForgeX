;; CryptoForgeX - Decentralized Orbital Mining Station Protocol
;; A sophisticated smart contract system for managing evacuation protocols 
;; and resource allocation in asteroid mining operations on the Stacks blockchain

;; Error codes
(define-constant ERR-ACCESS-DENIED (err u100))
(define-constant ERR-OPERATION-ALREADY-ACTIVE (err u101))
(define-constant ERR-OPERATION-NOT-FOUND (err u102))
(define-constant ERR-INVALID-MINER (err u103))
(define-constant ERR-EVACUATION-INITIATED (err u104))
(define-constant ERR-INSUFFICIENT-MINERALS (err u105))
(define-constant ERR-INVALID-MINING-DURATION (err u106))
(define-constant ERR-ZERO-QUOTA (err u107))
(define-constant ERR-INVALID-FOREMAN (err u108))
(define-constant ERR-INVALID-MINERAL-TYPE (err u109))
(define-constant ERR-INVALID-MINING-LOG (err u110))
(define-constant ERR-INVALID-QUOTA-RATIO (err u111))

;; Constants for validation
(define-constant VALID-MINERAL-TYPES (list 
    "TITANIUM-ORE"
    "MINING-TOOLS"
    "EXTRACTION-KIT"
    "SCANNER-ARRAYS"
    "HABITAT-DOMES"
    "RADIATION-DATA"
))

(define-constant MAX-QUOTA-RATIO u100)
(define-constant MIN-QUOTA-RATIO u1)
(define-constant MAX-MINING-DURATION u31536000) ;; 365 days in seconds
(define-constant MIN-MINING-DURATION u2592000) ;; 30 days in seconds

;; Data Maps - Core storage structures for SpaceForge operations
(define-map spaceforge-operations
    principal
    {
        mining: bool,
        mining-foreman: principal,
        last-evacuation-check: uint,
        evacuation-initiated: bool,
        total-quotas: uint
    }
)

(define-map spaceforge-miners
    { operation-leader: principal, miner: principal }
    {
        mineral-quota: uint,
        mineral-type: (string-ascii 13),
        mining-log: (optional (string-utf8 256))
    }
)

(define-map spaceforge-leader-metrics
    principal
    {
        last-station-contact: uint,
        mining-rotation: uint
    }
)

;; Define data variables
(define-data-var space-rescue principal tx-sender)
(define-data-var minimum-mining-rotation uint MIN-MINING-DURATION)
(define-data-var maximum-mining-rotation uint MAX-MINING-DURATION)

;; Private validation functions
(define-private (validate-mining-log (log (optional (string-utf8 256))))
    (match log
        mining-entry (and 
            (is-some log)
            (< (len mining-entry) u256)
            (> (len mining-entry) u0)
            (not (is-eq mining-entry u""))
        )
        true
    )
)

(define-private (validate-mineral-type (mineral (string-ascii 13)))
    (and
        (not (is-eq mineral ""))
        (is-some (index-of VALID-MINERAL-TYPES mineral))
    )
)

(define-private (validate-quota-ratio (quota uint))
    (and 
        (>= quota MIN-QUOTA-RATIO)
        (<= quota MAX-QUOTA-RATIO)
    )
)

(define-private (validate-mining-duration (mining uint))
    (and 
        (>= mining MIN-MINING-DURATION)
        (<= mining MAX-MINING-DURATION)
        (> mining u0)
    )
)

(define-private (sanitize-log (input (string-utf8 256)))
    (let 
        (
            (default-log u"INVALID")
        )
        (if (> (len input) u0)
            input
            default-log
        )
    )
)

(define-private (sanitize-mining (mining uint))
    (if (and (>= mining MIN-MINING-DURATION) (<= mining MAX-MINING-DURATION))
        mining
        MIN-MINING-DURATION
    )
)

(define-private (sanitize-quota (quota uint))
    (if (and (>= quota MIN-QUOTA-RATIO) (<= quota MAX-QUOTA-RATIO))
        quota
        MIN-QUOTA-RATIO
    )
)

;; Public functions - Core SpaceForge functionality

;; Launch new mining operation with SpaceForge protocol
(define-public (launch-operation (mining-foreman principal))
    (let
        (
            (leader tx-sender)
        )
        (asserts! (not (is-eq mining-foreman leader)) ERR-INVALID-FOREMAN)
        (asserts! (is-none (map-get? spaceforge-operations leader)) ERR-OPERATION-ALREADY-ACTIVE)
        (ok (map-set spaceforge-operations
            leader
            {
                mining: true,
                mining-foreman: mining-foreman,
                last-evacuation-check: block-height,
                evacuation-initiated: false,
                total-quotas: u0
            }
        ))
    )
)

;; Assign operation miner with comprehensive input validation
(define-public (assign-miner (miner principal) (quota uint) (mineral (string-ascii 13)) (log (optional (string-utf8 256))))
    (let
        (
            (leader tx-sender)
            (operation-data (unwrap! (map-get? spaceforge-operations leader) ERR-OPERATION-NOT-FOUND))
            (current-miner-data (map-get? spaceforge-miners { operation-leader: leader, miner: miner }))
            (current-quota (default-to u0 (get mineral-quota current-miner-data)))
            (sanitized-quota (sanitize-quota quota))
            (is-valid-quota (validate-quota-ratio sanitized-quota))
        )
        (asserts! (not (is-eq miner leader)) ERR-INVALID-MINER)
        (asserts! (not (get evacuation-initiated operation-data)) ERR-EVACUATION-INITIATED)
        (asserts! is-valid-quota ERR-ZERO-QUOTA)
        (asserts! (validate-mineral-type mineral) ERR-INVALID-MINERAL-TYPE)
        (asserts! (validate-mining-log log) ERR-INVALID-MINING-LOG)
        (asserts! (<= (- (+ (get total-quotas operation-data) sanitized-quota) current-quota) MAX-QUOTA-RATIO) ERR-INVALID-QUOTA-RATIO)
        
        ;; Update total quotas in operation
        (map-set spaceforge-operations
            leader
            (merge operation-data { 
                total-quotas: (- (+ (get total-quotas operation-data) sanitized-quota) current-quota), 
                last-evacuation-check: block-height
            })
        )
        
        ;; Set miner data
        (ok (map-set spaceforge-miners
            { operation-leader: leader, miner: miner }
            {
                mineral-quota: sanitized-quota,
                mineral-type: mineral,
                mining-log: log
            }
        ))
    )
)

;; Submit station contact report with enhanced rotation validation
(define-public (submit-station-report (optional-rotation (optional uint)))
    (let
        (
            (leader tx-sender)
            (current-time block-height)
            (raw-rotation (match optional-rotation
                rotation rotation
                (var-get minimum-mining-rotation)
            ))
            (sanitized-rotation (sanitize-mining raw-rotation))
        )
        (asserts! (validate-mining-duration sanitized-rotation) ERR-INVALID-MINING-DURATION)
        
        (ok (map-set spaceforge-leader-metrics
            leader
            {
                last-station-contact: current-time,
                mining-rotation: sanitized-rotation
            }
        ))
    )
)

;; Execute SpaceForge evacuation protocol
(define-public (execute-evacuation-protocol (operation-leader principal))
    (let
        (
            (foreman tx-sender)
            (operation-data (unwrap! (map-get? spaceforge-operations operation-leader) ERR-OPERATION-NOT-FOUND))
            (metrics-data (unwrap! (map-get? spaceforge-leader-metrics operation-leader) ERR-OPERATION-NOT-FOUND))
        )
        (asserts! (is-eq foreman (get mining-foreman operation-data)) ERR-ACCESS-DENIED)
        (asserts! (get mining operation-data) ERR-ACCESS-DENIED)
        (asserts! (not (get evacuation-initiated operation-data)) ERR-EVACUATION-INITIATED)
        (asserts! (> block-height (+ (get last-station-contact metrics-data) (get mining-rotation metrics-data))) ERR-ACCESS-DENIED)
        (asserts! (> (get total-quotas operation-data) u0) ERR-INVALID-MINER)
        
        (ok (map-set spaceforge-operations
            operation-leader
            (merge operation-data { 
                evacuation-initiated: true,
                mining: false,
                last-evacuation-check: block-height
            })
        ))
    )
)

;; Dock operation from SpaceForge network
(define-public (dock-operation)
    (let
        (
            (leader tx-sender)
            (operation-data (unwrap! (map-get? spaceforge-operations leader) ERR-OPERATION-NOT-FOUND))
        )
        (asserts! (not (get evacuation-initiated operation-data)) ERR-EVACUATION-INITIATED)
        (ok (map-set spaceforge-operations
            leader
            (merge operation-data { 
                mining: false,
                last-evacuation-check: block-height
            })
        ))
    )
)

;; Update mining foreman in SpaceForge system
(define-public (update-mining-foreman (new-foreman principal))
    (let
        (
            (leader tx-sender)
            (operation-data (unwrap! (map-get? spaceforge-operations leader) ERR-OPERATION-NOT-FOUND))
        )
        (asserts! (not (is-eq new-foreman leader)) ERR-INVALID-FOREMAN)
        (asserts! (not (get evacuation-initiated operation-data)) ERR-EVACUATION-INITIATED)
        (ok (map-set spaceforge-operations
            leader
            (merge operation-data { 
                mining-foreman: new-foreman,
                last-evacuation-check: block-height
            })
        ))
    )
)

;; Read-only functions - SpaceForge data access

;; Get operation details from SpaceForge registry
(define-read-only (get-operation (leader principal))
    (map-get? spaceforge-operations leader)
)

;; Get miner details from SpaceForge system
(define-read-only (get-miner (operation-leader principal) (miner principal))
    (map-get? spaceforge-miners { operation-leader: operation-leader, miner: miner })
)

;; Check if operation is mining in SpaceForge network
(define-read-only (is-operation-mining (leader principal))
    (match (map-get? spaceforge-operations leader)
        operation-data (and (get mining operation-data) (not (get evacuation-initiated operation-data)))
        false
    )
)

;; Get leader metrics from SpaceForge monitoring
(define-read-only (get-leader-metrics (leader principal))
    (map-get? spaceforge-leader-metrics leader)
)

;; Get valid mineral types supported by SpaceForge
(define-read-only (get-valid-mineral-types)
    VALID-MINERAL-TYPES
)

;; Calculate time since last station contact
(define-private (time-since-last-station-contact (leader principal))
    (match (map-get? spaceforge-leader-metrics leader)
        metrics-data (- block-height  (get last-station-contact metrics-data))
        u0
    )
)