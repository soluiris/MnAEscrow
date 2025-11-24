;; title: MnAEscrow
;; version: 1.0.0
;; summary: A highly complex, high-value escrow protocol for merger and acquisition tokenized fund transfers
;; description: Manages staged releases and liabilities based on structured on-chain conditions

;; traits
;;

;; token definitions
;;

;; constants
;;
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-invalid-stage (err u105))
(define-constant err-stage-not-ready (err u106))
(define-constant err-escrow-locked (err u107))
(define-constant err-escrow-completed (err u108))
(define-constant err-insufficient-balance (err u109))
(define-constant err-condition-not-met (err u110))
(define-constant err-invalid-party (err u111))
(define-constant err-dispute-active (err u112))
(define-constant err-invalid-milestone (err u113))

;; Escrow status constants
(define-constant status-pending u0)
(define-constant status-active u1)
(define-constant status-disputed u2)
(define-constant status-completed u3)
(define-constant status-cancelled u4)

;; data vars
;;
(define-data-var escrow-nonce uint u0)
(define-data-var protocol-fee-percent uint u100) ;; 1% = 100 basis points

;; data maps
;;

;; Main escrow structure
(define-map escrows
    uint
    {
        buyer: principal,
        seller: principal,
        arbiter: principal,
        total-amount: uint,
        released-amount: uint,
        status: uint,
        created-at: uint,
        completion-deadline: uint,
        stage-count: uint,
        current-stage: uint,
        auto-release-enabled: bool
    }
)

;; Staged release milestones
(define-map escrow-stages
    {escrow-id: uint, stage-id: uint}
    {
        amount: uint,
        description: (string-ascii 256),
        release-condition: (string-ascii 128),
        is-released: bool,
        released-at: uint,
        required-confirmations: uint,
        buyer-confirmed: bool,
        seller-confirmed: bool,
        arbiter-confirmed: bool
    }
)

;; Liability and penalty tracking
(define-map escrow-liabilities
    {escrow-id: uint}
    {
        buyer-liability: uint,
        seller-liability: uint,
        penalty-amount: uint,
        liability-notes: (string-ascii 256)
    }
)

;; Condition verification tracking
(define-map escrow-conditions
    {escrow-id: uint, condition-id: uint}
    {
        condition-type: (string-ascii 64),
        condition-value: uint,
        is-met: bool,
        verified-by: principal,
        verified-at: uint
    }
)

;; Dispute management
(define-map escrow-disputes
    {escrow-id: uint}
    {
        raised-by: principal,
        raised-at: uint,
        dispute-reason: (string-ascii 512),
        resolution: (string-ascii 512),
        resolved-at: uint,
        is-resolved: bool
    }
)

;; Balance tracking for each party in escrow
(define-map escrow-balances
    {escrow-id: uint}
    {
        locked-amount: uint,
        reserved-for-fees: uint,
        reserved-for-penalties: uint
    }
)

;; Transaction history log
(define-map transaction-log
    {escrow-id: uint, tx-index: uint}
    {
        action: (string-ascii 64),
        actor: principal,
        amount: uint,
        timestamp: uint,
        notes: (string-ascii 512)
    }
)

(define-map escrow-tx-count uint uint)

;; Authorization mappings
(define-map authorized-arbiters principal bool)

;; public functions
;;

;; Initialize a new escrow with staged releases
(define-public (create-escrow
    (seller principal)
    (arbiter principal)
    (total-amount uint)
    (completion-deadline uint)
    (stage-count uint)
    (auto-release bool))
    (let
        (
            (escrow-id (var-get escrow-nonce))
            (buyer tx-sender)
        )
        ;; Validate inputs
        (asserts! (> total-amount u0) err-invalid-amount)
        (asserts! (> stage-count u0) err-invalid-stage)
        (asserts! (> completion-deadline stacks-block-height) err-invalid-stage)
        (asserts! (not (is-eq buyer seller)) err-invalid-party)

        ;; Create escrow
        (map-set escrows escrow-id {
            buyer: buyer,
            seller: seller,
            arbiter: arbiter,
            total-amount: total-amount,
            released-amount: u0,
            status: status-pending,
            created-at: stacks-block-height,
            completion-deadline: completion-deadline,
            stage-count: stage-count,
            current-stage: u0,
            auto-release-enabled: auto-release
        })

        ;; Initialize balances
        (map-set escrow-balances {escrow-id: escrow-id} {
            locked-amount: u0,
            reserved-for-fees: u0,
            reserved-for-penalties: u0
        })

        ;; Initialize liabilities
        (map-set escrow-liabilities {escrow-id: escrow-id} {
            buyer-liability: u0,
            seller-liability: u0,
            penalty-amount: u0,
            liability-notes: ""
        })

        ;; Initialize transaction count
        (map-set escrow-tx-count escrow-id u0)

        ;; Log creation
        (log-transaction escrow-id "ESCROW_CREATED" buyer u0 "Escrow initialized")

        ;; Increment nonce
        (var-set escrow-nonce (+ escrow-id u1))

        (ok escrow-id)
    )
)

;; Add a milestone stage to the escrow
(define-public (add-stage
    (escrow-id uint)
    (stage-id uint)
    (amount uint)
    (description (string-ascii 256))
    (release-condition (string-ascii 128))
    (required-confirmations uint))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
        )
        ;; Only buyer can add stages before activation
        (asserts! (is-eq tx-sender (get buyer escrow)) err-unauthorized)
        (asserts! (is-eq (get status escrow) status-pending) err-escrow-locked)
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (< stage-id (get stage-count escrow)) err-invalid-stage)
        (asserts! (<= required-confirmations u3) err-invalid-stage)

        ;; Create stage
        (map-set escrow-stages {escrow-id: escrow-id, stage-id: stage-id} {
            amount: amount,
            description: description,
            release-condition: release-condition,
            is-released: false,
            released-at: u0,
            required-confirmations: required-confirmations,
            buyer-confirmed: false,
            seller-confirmed: false,
            arbiter-confirmed: false
        })

        ;; Log stage addition
        (log-transaction escrow-id "STAGE_ADDED" tx-sender amount description)

        (ok true)
    )
)

;; Fund the escrow (buyer deposits funds)
(define-public (fund-escrow (escrow-id uint))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
            (balance (unwrap! (map-get? escrow-balances {escrow-id: escrow-id}) err-not-found))
            (total-amount (get total-amount escrow))
        )
        ;; Only buyer can fund
        (asserts! (is-eq tx-sender (get buyer escrow)) err-unauthorized)
        (asserts! (is-eq (get status escrow) status-pending) err-escrow-locked)

        ;; Transfer funds to contract
        (try! (stx-transfer? total-amount tx-sender (as-contract tx-sender)))

        ;; Update balance
        (map-set escrow-balances {escrow-id: escrow-id}
            (merge balance {locked-amount: total-amount})
        )

        ;; Activate escrow
        (map-set escrows escrow-id
            (merge escrow {status: status-active})
        )

        ;; Log funding
        (log-transaction escrow-id "ESCROW_FUNDED" tx-sender total-amount "Escrow activated")

        (ok true)
    )
)

;; Confirm milestone completion by a party
(define-public (confirm-stage-completion (escrow-id uint) (stage-id uint))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
            (stage (unwrap! (map-get? escrow-stages {escrow-id: escrow-id, stage-id: stage-id}) err-invalid-stage))
        )
        ;; Check escrow is active
        (asserts! (is-eq (get status escrow) status-active) err-escrow-locked)
        (asserts! (not (get is-released stage)) err-stage-not-ready)
        (asserts! (is-eq stage-id (get current-stage escrow)) err-invalid-stage)

        ;; Validate sender is authorized party
        (asserts! (or (is-eq tx-sender (get buyer escrow))
                      (is-eq tx-sender (get seller escrow))
                      (is-eq tx-sender (get arbiter escrow)))
                  err-unauthorized)

        ;; Update confirmation based on sender
        (if (is-eq tx-sender (get buyer escrow))
            (map-set escrow-stages {escrow-id: escrow-id, stage-id: stage-id}
                (merge stage {buyer-confirmed: true}))
            (if (is-eq tx-sender (get seller escrow))
                (map-set escrow-stages {escrow-id: escrow-id, stage-id: stage-id}
                    (merge stage {seller-confirmed: true}))
                (map-set escrow-stages {escrow-id: escrow-id, stage-id: stage-id}
                    (merge stage {arbiter-confirmed: true}))
            )
        )

        ;; Log confirmation
        (log-transaction escrow-id "STAGE_CONFIRMED" tx-sender stage-id "Stage milestone confirmed")

        (ok true)
    )
)

;; Release funds for a completed stage
(define-public (release-stage-funds (escrow-id uint) (stage-id uint))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
            (stage (unwrap! (map-get? escrow-stages {escrow-id: escrow-id, stage-id: stage-id}) err-invalid-stage))
            (balance (unwrap! (map-get? escrow-balances {escrow-id: escrow-id}) err-not-found))
            (confirmations (+ (if (get buyer-confirmed stage) u1 u0)
                            (+ (if (get seller-confirmed stage) u1 u0)
                               (if (get arbiter-confirmed stage) u1 u0))))
            (stage-amount (get amount stage))
            (protocol-fee (/ (* stage-amount (var-get protocol-fee-percent)) u10000))
            (release-amount (- stage-amount protocol-fee))
        )
        ;; Validate release conditions
        (asserts! (is-eq (get status escrow) status-active) err-escrow-locked)
        (asserts! (not (get is-released stage)) err-stage-not-ready)
        (asserts! (is-eq stage-id (get current-stage escrow)) err-invalid-stage)
        (asserts! (>= confirmations (get required-confirmations stage)) err-condition-not-met)
        (asserts! (>= (get locked-amount balance) stage-amount) err-insufficient-balance)

        ;; Only buyer, seller, arbiter, or auto-release can trigger
        (asserts! (or (is-eq tx-sender (get buyer escrow))
                      (is-eq tx-sender (get seller escrow))
                      (is-eq tx-sender (get arbiter escrow))
                      (get auto-release-enabled escrow))
                  err-unauthorized)

        ;; Transfer funds to seller
        (try! (as-contract (stx-transfer? release-amount tx-sender (get seller escrow))))

        ;; Update stage
        (map-set escrow-stages {escrow-id: escrow-id, stage-id: stage-id}
            (merge stage {
                is-released: true,
                released-at: stacks-block-height
            })
        )

        ;; Update escrow
        (map-set escrows escrow-id
            (merge escrow {
                released-amount: (+ (get released-amount escrow) stage-amount),
                current-stage: (+ stage-id u1)
            })
        )

        ;; Update balance
        (map-set escrow-balances {escrow-id: escrow-id}
            (merge balance {
                locked-amount: (- (get locked-amount balance) stage-amount),
                reserved-for-fees: (+ (get reserved-for-fees balance) protocol-fee)
            })
        )

        ;; Check if all stages completed
        (if (is-eq (+ stage-id u1) (get stage-count escrow))
            (map-set escrows escrow-id
                (merge escrow {status: status-completed}))
            true
        )

        ;; Log release
        (log-transaction escrow-id "FUNDS_RELEASED" tx-sender release-amount "Stage funds released to seller")

        (ok release-amount)
    )
)

;; Add or update liability information
(define-public (update-liability
    (escrow-id uint)
    (buyer-liability uint)
    (seller-liability uint)
    (penalty-amount uint)
    (notes (string-ascii 256)))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
        )
        ;; Only arbiter or contract owner can update liabilities
        (asserts! (or (is-eq tx-sender (get arbiter escrow))
                      (is-eq tx-sender contract-owner))
                  err-unauthorized)

        (map-set escrow-liabilities {escrow-id: escrow-id} {
            buyer-liability: buyer-liability,
            seller-liability: seller-liability,
            penalty-amount: penalty-amount,
            liability-notes: notes
        })

        ;; Log liability update
        (log-transaction escrow-id "LIABILITY_UPDATED" tx-sender penalty-amount notes)

        (ok true)
    )
)

;; Raise a dispute
(define-public (raise-dispute (escrow-id uint) (reason (string-ascii 512)))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
        )
        ;; Only buyer or seller can raise dispute
        (asserts! (or (is-eq tx-sender (get buyer escrow))
                      (is-eq tx-sender (get seller escrow)))
                  err-unauthorized)
        (asserts! (is-eq (get status escrow) status-active) err-escrow-locked)

        ;; Create dispute
        (map-set escrow-disputes {escrow-id: escrow-id} {
            raised-by: tx-sender,
            raised-at: stacks-block-height,
            dispute-reason: reason,
            resolution: "",
            resolved-at: u0,
            is-resolved: false
        })

        ;; Update escrow status
        (map-set escrows escrow-id
            (merge escrow {status: status-disputed})
        )

        ;; Log dispute
        (log-transaction escrow-id "DISPUTE_RAISED" tx-sender u0 reason)

        (ok true)
    )
)

;; Resolve a dispute (arbiter only)
(define-public (resolve-dispute
    (escrow-id uint)
    (resolution (string-ascii 512))
    (refund-to-buyer uint)
    (release-to-seller uint))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
            (dispute (unwrap! (map-get? escrow-disputes {escrow-id: escrow-id}) err-not-found))
            (balance (unwrap! (map-get? escrow-balances {escrow-id: escrow-id}) err-not-found))
        )
        ;; Only arbiter can resolve
        (asserts! (is-eq tx-sender (get arbiter escrow)) err-unauthorized)
        (asserts! (is-eq (get status escrow) status-disputed) err-escrow-locked)
        (asserts! (not (get is-resolved dispute)) err-dispute-active)
        (asserts! (<= (+ refund-to-buyer release-to-seller) (get locked-amount balance)) err-invalid-amount)

        ;; Process refund to buyer if any
        (if (> refund-to-buyer u0)
            (try! (as-contract (stx-transfer? refund-to-buyer tx-sender (get buyer escrow))))
            true
        )

        ;; Process release to seller if any
        (if (> release-to-seller u0)
            (try! (as-contract (stx-transfer? release-to-seller tx-sender (get seller escrow))))
            true
        )

        ;; Update dispute
        (map-set escrow-disputes {escrow-id: escrow-id}
            (merge dispute {
                resolution: resolution,
                resolved-at: stacks-block-height,
                is-resolved: true
            })
        )

        ;; Update balance
        (map-set escrow-balances {escrow-id: escrow-id}
            (merge balance {
                locked-amount: (- (get locked-amount balance) (+ refund-to-buyer release-to-seller))
            })
        )

        ;; Update escrow status
        (map-set escrows escrow-id
            (merge escrow {
                status: status-completed,
                released-amount: (+ (get released-amount escrow) release-to-seller)
            })
        )

        ;; Log resolution
        (log-transaction escrow-id "DISPUTE_RESOLVED" tx-sender (+ refund-to-buyer release-to-seller) resolution)

        (ok true)
    )
)

;; Add on-chain condition verification
(define-public (verify-condition
    (escrow-id uint)
    (condition-id uint)
    (condition-type (string-ascii 64))
    (condition-value uint))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
        )
        ;; Only arbiter can verify conditions
        (asserts! (or (is-eq tx-sender (get arbiter escrow))
                      (is-eq tx-sender contract-owner))
                  err-unauthorized)

        (map-set escrow-conditions {escrow-id: escrow-id, condition-id: condition-id} {
            condition-type: condition-type,
            condition-value: condition-value,
            is-met: true,
            verified-by: tx-sender,
            verified-at: stacks-block-height
        })

        ;; Log condition verification
        (log-transaction escrow-id "CONDITION_VERIFIED" tx-sender condition-value condition-type)

        (ok true)
    )
)

;; Cancel escrow (only before funding or by arbiter in special cases)
(define-public (cancel-escrow (escrow-id uint))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
            (balance (unwrap! (map-get? escrow-balances {escrow-id: escrow-id}) err-not-found))
        )
        ;; Only buyer (before funding) or arbiter can cancel
        (asserts! (or (and (is-eq tx-sender (get buyer escrow))
                          (is-eq (get status escrow) status-pending))
                      (is-eq tx-sender (get arbiter escrow)))
                  err-unauthorized)

        ;; Refund if there are locked funds
        (if (> (get locked-amount balance) u0)
            (try! (as-contract (stx-transfer? (get locked-amount balance) tx-sender (get buyer escrow))))
            true
        )

        ;; Update escrow status
        (map-set escrows escrow-id
            (merge escrow {status: status-cancelled})
        )

        ;; Log cancellation
        (log-transaction escrow-id "ESCROW_CANCELLED" tx-sender u0 "Escrow cancelled")

        (ok true)
    )
)

;; Emergency withdrawal by contract owner (circuit breaker)
(define-public (emergency-withdraw (escrow-id uint))
    (let
        (
            (escrow (unwrap! (map-get? escrows escrow-id) err-not-found))
            (balance (unwrap! (map-get? escrow-balances {escrow-id: escrow-id}) err-not-found))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)

        ;; Transfer locked funds to buyer
        (if (> (get locked-amount balance) u0)
            (try! (as-contract (stx-transfer? (get locked-amount balance) tx-sender (get buyer escrow))))
            true
        )

        ;; Update status
        (map-set escrows escrow-id
            (merge escrow {status: status-cancelled})
        )

        (ok true)
    )
)

;; Update protocol fee (owner only)
(define-public (set-protocol-fee (new-fee-percent uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-fee-percent u1000) err-invalid-amount) ;; Max 10%
        (var-set protocol-fee-percent new-fee-percent)
        (ok true)
    )
)

;; Authorize an arbiter
(define-public (authorize-arbiter (arbiter principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set authorized-arbiters arbiter true)
        (ok true)
    )
)

;; read only functions
;;

;; Get escrow details
(define-read-only (get-escrow (escrow-id uint))
    (map-get? escrows escrow-id)
)

;; Get stage details
(define-read-only (get-stage (escrow-id uint) (stage-id uint))
    (map-get? escrow-stages {escrow-id: escrow-id, stage-id: stage-id})
)

;; Get escrow balance
(define-read-only (get-escrow-balance (escrow-id uint))
    (map-get? escrow-balances {escrow-id: escrow-id})
)

;; Get liability information
(define-read-only (get-liability (escrow-id uint))
    (map-get? escrow-liabilities {escrow-id: escrow-id})
)

;; Get dispute information
(define-read-only (get-dispute (escrow-id uint))
    (map-get? escrow-disputes {escrow-id: escrow-id})
)

;; Get condition status
(define-read-only (get-condition (escrow-id uint) (condition-id uint))
    (map-get? escrow-conditions {escrow-id: escrow-id, condition-id: condition-id})
)

;; Get transaction log entry
(define-read-only (get-transaction (escrow-id uint) (tx-index uint))
    (map-get? transaction-log {escrow-id: escrow-id, tx-index: tx-index})
)

;; Get transaction count for an escrow
(define-read-only (get-transaction-count (escrow-id uint))
    (default-to u0 (map-get? escrow-tx-count escrow-id))
)

;; Check if arbiter is authorized
(define-read-only (is-arbiter-authorized (arbiter principal))
    (default-to false (map-get? authorized-arbiters arbiter))
)

;; Get current escrow nonce
(define-read-only (get-current-nonce)
    (ok (var-get escrow-nonce))
)

;; Get protocol fee
(define-read-only (get-protocol-fee)
    (ok (var-get protocol-fee-percent))
)

;; Calculate expected release amount after fees
(define-read-only (calculate-release-amount (stage-amount uint))
    (let
        (
            (protocol-fee (/ (* stage-amount (var-get protocol-fee-percent)) u10000))
        )
        (ok (- stage-amount protocol-fee))
    )
)

;; private functions
;;

;; Log transaction activity
(define-private (log-transaction
    (escrow-id uint)
    (action (string-ascii 64))
    (actor principal)
    (amount uint)
    (notes (string-ascii 512)))
    (begin
        (let
            (
                (tx-count (default-to u0 (map-get? escrow-tx-count escrow-id)))
            )
            (map-set transaction-log {escrow-id: escrow-id, tx-index: tx-count} {
                action: action,
                actor: actor,
                amount: amount,
                timestamp: stacks-block-height,
                notes: notes
            })

            (map-set escrow-tx-count escrow-id (+ tx-count u1))
        )
        true
    )
)
