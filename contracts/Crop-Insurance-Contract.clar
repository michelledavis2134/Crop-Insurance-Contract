(define-constant contract-owner tx-sender)
(define-constant minimum-premium u1000)
(define-constant coverage-period u144)
(define-constant payout-multiplier u3)
(define-constant base-rate u100)
(define-constant max-risk-score u1000)

(define-data-var insurance-pool uint u0)
(define-data-var total-policies uint u0)
(define-data-var oracle-address principal 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)

(define-map policies
    principal
    {
        premium: uint,
        coverage-amount: uint,
        start-height: uint,
        end-height: uint,
        crop-type: (string-ascii 24),
        location: (string-ascii 50),
        active: bool,
    }
)

(define-map claims
    principal
    {
        claim-id: uint,
        policy-owner: principal,
        claim-amount: uint,
        claim-status: (string-ascii 10),
        verification-data: (string-ascii 100),
    }
)

(define-map risk-scores
    (string-ascii 24)
    uint
)

(define-map location-risk-scores
    (string-ascii 50)
    uint
)

(define-public (calculate-premium
        (coverage-amount uint)
        (crop-type (string-ascii 24))
        (location (string-ascii 50))
    )
    (let (
            (crop-risk (default-to u500 (map-get? risk-scores crop-type)))
            (location-risk (default-to u500 (map-get? location-risk-scores location)))
            (total-risk (+ crop-risk location-risk))
            (risk-factor (/ total-risk max-risk-score))
            (calculated-premium (/ (* coverage-amount base-rate risk-factor) u10000))
        )
        (ok (if (> calculated-premium minimum-premium)
            calculated-premium
            minimum-premium
        ))
    )
)

(define-public (purchase-insurance-with-amount
        (coverage-amount uint)
        (crop-type (string-ascii 24))
        (location (string-ascii 50))
    )
    (let (
            (current-height stacks-block-height)
            (premium (unwrap! (calculate-premium coverage-amount crop-type location)
                (err u11)
            ))
        )
        (asserts! (>= coverage-amount (* minimum-premium payout-multiplier))
            (err u12)
        )
        (asserts! (is-none (map-get? policies tx-sender)) (err u2))
        (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
        (var-set insurance-pool (+ (var-get insurance-pool) premium))
        (var-set total-policies (+ (var-get total-policies) u1))
        (map-set policies tx-sender {
            premium: premium,
            coverage-amount: coverage-amount,
            start-height: current-height,
            end-height: (+ current-height coverage-period),
            crop-type: crop-type,
            location: location,
            active: true,
        })
        (ok true)
    )
)

(define-public (purchase-insurance
        (premium uint)
        (crop-type (string-ascii 24))
        (location (string-ascii 50))
    )
    (let (
            (current-height stacks-block-height)
            (coverage (* premium payout-multiplier))
        )
        (asserts! (>= premium minimum-premium) (err u1))
        (asserts! (is-none (map-get? policies tx-sender)) (err u2))
        (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
        (var-set insurance-pool (+ (var-get insurance-pool) premium))
        (var-set total-policies (+ (var-get total-policies) u1))
        (map-set policies tx-sender {
            premium: premium,
            coverage-amount: coverage,
            start-height: current-height,
            end-height: (+ current-height coverage-period),
            crop-type: crop-type,
            location: location,
            active: true,
        })
        (ok true)
    )
)

(define-public (submit-claim (verification-data (string-ascii 100)))
    (let (
            (policy (unwrap! (map-get? policies tx-sender) (err u3)))
            (current-height stacks-block-height)
        )
        (asserts! (get active policy) (err u4))
        (asserts! (<= current-height (get end-height policy)) (err u5))
        (map-set claims tx-sender {
            claim-id: (var-get total-policies),
            policy-owner: tx-sender,
            claim-amount: (get coverage-amount policy),
            claim-status: "PENDING",
            verification-data: verification-data,
        })
        (ok true)
    )
)

(define-public (verify-claim
        (policy-owner principal)
        (status (string-ascii 10))
    )
    (let (
            (claim (unwrap! (map-get? claims policy-owner) (err u6)))
            (policy (unwrap! (map-get? policies policy-owner) (err u7)))
        )
        (asserts! (is-eq tx-sender (var-get oracle-address)) (err u8))
        (if (is-eq status "APPROVED")
            (begin
                (try! (as-contract (stx-transfer? (get claim-amount claim) (as-contract tx-sender)
                    policy-owner
                )))
                (map-set policies policy-owner (merge policy { active: false }))
                (map-set claims policy-owner
                    (merge claim { claim-status: "APPROVED" })
                )
                (ok true)
            )
            (begin
                (map-set claims policy-owner
                    (merge claim { claim-status: "REJECTED" })
                )
                (ok true)
            )
        )
    )
)

(define-public (update-risk-score
        (crop-type (string-ascii 24))
        (score uint)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get oracle-address)) (err u9))
        (map-set risk-scores crop-type score)
        (ok true)
    )
)

(define-public (update-location-risk-score
        (location (string-ascii 50))
        (score uint)
    )
    (begin
        (asserts! (is-eq tx-sender (var-get oracle-address)) (err u13))
        (map-set location-risk-scores location score)
        (ok true)
    )
)

(define-read-only (get-policy (owner principal))
    (map-get? policies owner)
)

(define-read-only (get-claim (owner principal))
    (map-get? claims owner)
)

(define-read-only (get-risk-score (crop-type (string-ascii 24)))
    (map-get? risk-scores crop-type)
)

(define-read-only (get-location-risk-score (location (string-ascii 50)))
    (map-get? location-risk-scores location)
)

(define-public (update-oracle-address (new-address principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) (err u10))
        (var-set oracle-address new-address)
        (ok true)
    )
)

(define-read-only (get-insurance-pool-balance)
    (var-get insurance-pool)
)

(define-read-only (get-total-policies)
    (var-get total-policies)
)
