(define-constant contract-owner tx-sender)
(define-constant minimum-premium u1000)
(define-constant coverage-period u144)
(define-constant payout-multiplier u3)
(define-constant base-rate u100)
(define-constant max-risk-score u1000)
(define-constant renewal-discount-rate u10)
(define-constant claims-free-threshold u144)

(define-data-var insurance-pool uint u0)
(define-data-var total-policies uint u0)
(define-data-var oracle-address principal 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
(define-data-var total-renewals uint u0)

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

(define-map renewal-history
    principal
    {
        renewal-count: uint,
        last-renewal-height: uint,
        claims-free-periods: uint,
        total-renewals: uint,
    }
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

(define-public (calculate-renewal-premium
        (policy-owner principal)
        (coverage-amount uint)
        (crop-type (string-ascii 24))
        (location (string-ascii 50))
    )
    (let (
            (base-premium (unwrap! (calculate-premium coverage-amount crop-type location)
                (err u11)
            ))
            (renewal-record (default-to {
                renewal-count: u0,
                last-renewal-height: u0,
                claims-free-periods: u0,
                total-renewals: u0,
            }
                (map-get? renewal-history policy-owner)
            ))
            (claims-free-periods (get claims-free-periods renewal-record))
            (discount-amount (if (> claims-free-periods u0)
                (/ (* base-premium renewal-discount-rate) u100)
                u0
            ))
            (discounted-premium (if (> discount-amount u0)
                (- base-premium discount-amount)
                base-premium
            ))
        )
        (ok (if (> discounted-premium minimum-premium)
            discounted-premium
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

(define-public (renew-policy)
    (let (
            (current-policy (unwrap! (map-get? policies tx-sender) (err u14)))
            (current-height stacks-block-height)
            (renewal-premium (unwrap!
                (calculate-renewal-premium tx-sender
                    (get coverage-amount current-policy)
                    (get crop-type current-policy)
                    (get location current-policy)
                )
                (err u15)
            ))
            (current-renewal-record (default-to {
                renewal-count: u0,
                last-renewal-height: u0,
                claims-free-periods: u0,
                total-renewals: u0,
            }
                (map-get? renewal-history tx-sender)
            ))
            (policy-end-height (get end-height current-policy))
            (grace-period-end (+ policy-end-height u10))
            (has-claim (is-some (map-get? claims tx-sender)))
            (claim-status (if has-claim
                (get claim-status (unwrap! (map-get? claims tx-sender) (err u16)))
                "NONE"
            ))
            (is-claims-free (or (is-eq claim-status "NONE") (is-eq claim-status "REJECTED")))
            (new-claims-free-periods (if is-claims-free
                (+ (get claims-free-periods current-renewal-record) u1)
                u0
            ))
        )
        (asserts! (get active current-policy) (err u17))
        (asserts! (<= current-height grace-period-end) (err u18))
        (asserts! (>= current-height (get end-height current-policy)) (err u19))
        (try! (stx-transfer? renewal-premium tx-sender (as-contract tx-sender)))
        (var-set insurance-pool (+ (var-get insurance-pool) renewal-premium))
        (var-set total-renewals (+ (var-get total-renewals) u1))
        (map-set policies tx-sender
            (merge current-policy {
                premium: renewal-premium,
                start-height: current-height,
                end-height: (+ current-height coverage-period),
            })
        )
        (map-set renewal-history tx-sender {
            renewal-count: (+ (get renewal-count current-renewal-record) u1),
            last-renewal-height: current-height,
            claims-free-periods: new-claims-free-periods,
            total-renewals: (+ (get total-renewals current-renewal-record) u1),
        })
        (if has-claim
            (map-delete claims tx-sender)
            true
        )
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

(define-read-only (get-renewal-history (policy-owner principal))
    (map-get? renewal-history policy-owner)
)

(define-read-only (get-total-renewals)
    (var-get total-renewals)
)
