(define-constant contract-owner tx-sender)
(define-constant minimum-premium u1000)
(define-constant coverage-period u144)
(define-constant payout-multiplier u3)
(define-constant base-rate u100)
(define-constant max-risk-score u1000)
(define-constant renewal-discount-rate u10)
(define-constant claims-free-threshold u144)
(define-constant cancellation-refund-rate u50)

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

;; ===== POLICY STATISTICS & ANALYTICS MODULE =====

;; New Data Maps for Analytics
(define-map policy-statistics
    { period: uint }
    {
        total-policies: uint,
        total-premium: uint,
        total-coverage: uint,
        successful-claims: uint,
        failed-claims: uint,
        renewal-count: uint,
    }
)

(define-map risk-distribution
    { risk-level: (string-ascii 20) }
    {
        count: uint,
        total-coverage: uint,
    }
)

;; Analytics Error Constants
(define-constant ERR-NO-DATA u600)
(define-constant ERR-INVALID-PERIOD u601)
(define-constant ERR-DIVISION-BY-ZERO u602)

;; Analytics Functions
(define-read-only (get-average-premium (period uint))
    (let ((stats-opt (map-get? policy-statistics { period: period })))
        (if (is-none stats-opt)
            (err ERR-NO-DATA)
            (let ((stats (unwrap! stats-opt (err ERR-NO-DATA)))
                  (policy-count (get total-policies stats)))
                (if (is-eq policy-count u0)
                    (err ERR-DIVISION-BY-ZERO)
                    (ok (/ (get total-premium stats) policy-count))
                )
            )
        )
    )
)

(define-read-only (get-period-total-coverage (period uint))
    (let ((stats-opt (map-get? policy-statistics { period: period })))
        (if (is-none stats-opt)
            (err ERR-NO-DATA)
            (let ((stats (unwrap! stats-opt (err ERR-NO-DATA))))
                (ok (get total-coverage stats))
            )
        )
    )
)

(define-read-only (calculate-success-rate (period uint))
    (let ((stats-opt (map-get? policy-statistics { period: period })))
        (if (is-none stats-opt)
            (err ERR-NO-DATA)
            (let ((stats (unwrap! stats-opt (err ERR-NO-DATA)))
                  (total-claims (+ (get successful-claims stats) (get failed-claims stats))))
                (if (is-eq total-claims u0)
                    (err ERR-DIVISION-BY-ZERO)
                    (ok (/ (* (get successful-claims stats) u100) total-claims))
                )
            )
        )
    )
)

(define-read-only (get-risk-distribution-data (risk-level (string-ascii 20)))
    (ok (map-get? risk-distribution { risk-level: risk-level }))
)

(define-read-only (calculate-renewal-rate (period uint))
    (let ((stats-opt (map-get? policy-statistics { period: period })))
        (if (is-none stats-opt)
            (err ERR-NO-DATA)
            (let ((stats (unwrap! stats-opt (err ERR-NO-DATA)))
                  (policy-count (get total-policies stats)))
                (if (is-eq policy-count u0)
                    (err ERR-DIVISION-BY-ZERO)
                    (ok (/ (* (get renewal-count stats) u100) policy-count))
                )
            )
        )
    )
)

(define-read-only (get-period-statistics (period uint))
    (map-get? policy-statistics { period: period })
)

;; Public function to update statistics (called by existing policy functions)
(define-public (update-policy-statistics
        (period uint)
        (premium uint)
        (coverage uint)
        (is-renewal bool)
    )
    (let ((current-stats (default-to {
            total-policies: u0,
            total-premium: u0,
            total-coverage: u0,
            successful-claims: u0,
            failed-claims: u0,
            renewal-count: u0,
        }
            (map-get? policy-statistics { period: period })
        )))
        (ok (map-set policy-statistics { period: period } {
            total-policies: (+ (get total-policies current-stats) u1),
            total-premium: (+ (get total-premium current-stats) premium),
            total-coverage: (+ (get total-coverage current-stats) coverage),
            successful-claims: (get successful-claims current-stats),
            failed-claims: (get failed-claims current-stats),
            renewal-count: (if is-renewal
                (+ (get renewal-count current-stats) u1)
                (get renewal-count current-stats)
            ),
        }))
    )
)

;; Function to update claim statistics
(define-public (update-claim-statistics
        (period uint)
        (successful bool)
    )
    (let ((current-stats (default-to {
            total-policies: u0,
            total-premium: u0,
            total-coverage: u0,
            successful-claims: u0,
            failed-claims: u0,
            renewal-count: u0,
        }
            (map-get? policy-statistics { period: period })
        )))
        (ok (map-set policy-statistics { period: period }
            (if successful
                (merge current-stats { successful-claims: (+ (get successful-claims current-stats) u1) })
                (merge current-stats { failed-claims: (+ (get failed-claims current-stats) u1) })
            )))
    )
)

;; Function to update risk distribution
(define-public (update-risk-distribution
        (risk-level (string-ascii 20))
        (coverage uint)
    )
    (let ((current-dist (default-to {
            count: u0,
            total-coverage: u0,
        }
            (map-get? risk-distribution { risk-level: risk-level })
        )))
        (ok (map-set risk-distribution { risk-level: risk-level } {
            count: (+ (get count current-dist) u1),
            total-coverage: (+ (get total-coverage current-dist) coverage),
        }))
    )
)

(define-public (transfer-policy (to principal))
    (let (
            (policy (unwrap! (map-get? policies tx-sender) (err u700)))
            (has-claim (map-get? claims tx-sender))
        )
        (asserts! (get active policy) (err u701))
        (asserts! (is-none has-claim) (err u702))
        (asserts! (is-none (map-get? policies to)) (err u703))
        (asserts! (not (is-eq to tx-sender)) (err u704))
        (map-set policies to policy)
        (map-delete policies tx-sender)
        (let ((history-opt (map-get? renewal-history tx-sender)))
            (if (is-some history-opt)
                (let ((history-value (unwrap! history-opt (err u705))))
                    (begin
                        (map-set renewal-history to history-value)
                        (map-delete renewal-history tx-sender)
                        true
                    )
                )
                true
            )
        )
        (ok true)
    )
)

(define-public (cancel-policy)
    (let (
            (policy-opt (map-get? policies tx-sender))
            (current-height stacks-block-height)
        )
        (asserts! (is-some policy-opt) (err u800))
        (let (
                (policy (unwrap! policy-opt (err u801)))
                (start-height (get start-height policy))
                (end-height (get end-height policy))
                (premium (get premium policy))
                (duration (- end-height start-height))
                (midpoint (+ start-height (/ duration u2)))
            )
            (asserts! (get active policy) (err u802))
            (asserts! (< current-height end-height) (err u803))
            (asserts! (<= current-height midpoint) (err u804))
            (let ((refund (/ (* premium cancellation-refund-rate) u100)))
                (asserts! (> refund u0) (err u805))
                (try! (as-contract (stx-transfer? refund (as-contract tx-sender) tx-sender)))
                (var-set insurance-pool (- (var-get insurance-pool) refund))
                (map-set policies tx-sender (merge policy { active: false }))
                (ok true)
            )
        )
    )
)
