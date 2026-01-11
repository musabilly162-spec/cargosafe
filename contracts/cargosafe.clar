;; CargoSafe - On-Chain Logistics Insurance Contract
;; Provides instant freight loss settlements for cargo shipments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-policy-expired (err u104))
(define-constant err-policy-inactive (err u105))
(define-constant err-claim-exists (err u106))
(define-constant err-claim-not-found (err u107))
(define-constant err-insufficient-funds (err u108))
(define-constant err-invalid-status (err u109))
(define-constant err-already-verified (err u110))
(define-constant err-verification-required (err u111))
(define-constant err-invalid-period (err u112))
(define-constant err-payment-failed (err u113))
(define-constant err-already-paid (err u114))

;; Premium rate basis points (1% = 100 bp)
(define-constant base-premium-rate u200) ;; 2%
(define-constant high-risk-multiplier u150) ;; 1.5x
(define-constant low-risk-multiplier u75) ;; 0.75x
(define-constant min-verification-count u2)

;; Data Variables
(define-data-var policy-nonce uint u0)
(define-data-var claim-nonce uint u0)
(define-data-var total-premium-pool uint u0)
(define-data-var total-claims-paid uint u0)
(define-data-var contract-paused bool false)

;; Data Maps

;; Policy structure
(define-map policies
  { policy-id: uint }
  {
    owner: principal,
    cargo-value: uint,
    premium-amount: uint,
    coverage-period: uint,
    start-block: uint,
    end-block: uint,
    cargo-type: (string-ascii 50),
    route: (string-ascii 100),
    status: (string-ascii 20),
    premium-paid: bool,
    claim-filed: bool
  }
)

;; Claim structure
(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    claimant: principal,
    claim-amount: uint,
    description: (string-ascii 500),
    filed-at-block: uint,
    status: (string-ascii 20),
    verification-count: uint,
    approved: bool,
    paid: bool
  }
)

;; User policies index
(define-map user-policies
  { user: principal, index: uint }
  { policy-id: uint }
)

(define-map user-policy-count
  { user: principal }
  { count: uint }
)

;; Claim verifiers tracking
(define-map claim-verifiers
  { claim-id: uint, verifier: principal }
  { verified: bool, timestamp: uint }
)

;; Underwriter balances
(define-map underwriter-balances
  { underwriter: principal }
  { balance: uint, policies-underwritten: uint }
)

;; Risk profiles for cargo types
(define-map cargo-risk-profiles
  { cargo-type: (string-ascii 50) }
  { risk-multiplier: uint }
)

;; Route risk profiles
(define-map route-risk-profiles
  { route: (string-ascii 100) }
  { risk-multiplier: uint }
)

;; Private Functions

;; Calculate premium based on cargo value, type, route, and period
(define-private (calculate-premium-internal (cargo-value uint) (cargo-type (string-ascii 50)) (route (string-ascii 100)) (period uint))
  (let
    (
      (base-premium (/ (* cargo-value base-premium-rate) u10000))
      (cargo-multiplier (default-to u100 (get risk-multiplier (map-get? cargo-risk-profiles { cargo-type: cargo-type }))))
      (route-multiplier (default-to u100 (get risk-multiplier (map-get? route-risk-profiles { route: route }))))
      (period-multiplier (if (> period u30) u120 u100))
      (adjusted-premium (/ (* base-premium cargo-multiplier) u100))
      (route-adjusted (/ (* adjusted-premium route-multiplier) u100))
      (final-premium (/ (* route-adjusted period-multiplier) u100))
    )
    final-premium
  )
)

;; Check if policy is active
(define-private (is-policy-active (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy-data
      (and
        (is-eq (get status policy-data) "active")
        (get premium-paid policy-data)
        (<= stacks-block-height (get end-block policy-data))
      )
    false
  )
)

;; Check if policy is expired
(define-private (is-policy-expired (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy-data (> stacks-block-height (get end-block policy-data))
    false
  )
)

;; Add policy to user index
(define-private (add-policy-to-user-index (user principal) (policy-id uint))
  (let
    (
      (current-count (default-to u0 (get count (map-get? user-policy-count { user: user }))))
    )
    (map-set user-policies { user: user, index: current-count } { policy-id: policy-id })
    (map-set user-policy-count { user: user } { count: (+ current-count u1) })
    true
  )
)

;; Public Functions

;; Create a new insurance policy
(define-public (create-policy (cargo-value uint) (coverage-period uint) (cargo-type (string-ascii 50)) (route (string-ascii 100)))
  (let
    (
      (policy-id (+ (var-get policy-nonce) u1))
      (premium (calculate-premium-internal cargo-value cargo-type route coverage-period))
      (end-block (+ stacks-block-height (* coverage-period u144))) ;; Assuming ~144 blocks per day
    )
    (asserts! (not (var-get contract-paused)) err-invalid-status)
    (asserts! (> cargo-value u0) err-invalid-amount)
    (asserts! (and (>= coverage-period u1) (<= coverage-period u365)) err-invalid-period)
    
    (map-set policies
      { policy-id: policy-id }
      {
        owner: tx-sender,
        cargo-value: cargo-value,
        premium-amount: premium,
        coverage-period: coverage-period,
        start-block: stacks-block-height,
        end-block: end-block,
        cargo-type: cargo-type,
        route: route,
        status: "pending",
        premium-paid: false,
        claim-filed: false
      }
    )
    
    (add-policy-to-user-index tx-sender policy-id)
    (var-set policy-nonce policy-id)
    (ok policy-id)
  )
)

;; Pay premium for a policy
(define-public (pay-premium (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
      (premium-amount (get premium-amount policy))
    )
    (asserts! (is-eq tx-sender (get owner policy)) err-unauthorized)
    (asserts! (not (get premium-paid policy)) err-already-paid)
    (asserts! (is-eq (get status policy) "pending") err-invalid-status)
    
    ;; Transfer premium to contract
    (unwrap! (stx-transfer? premium-amount tx-sender (as-contract tx-sender)) err-payment-failed)
    
    ;; Update policy status
    (map-set policies
      { policy-id: policy-id }
      (merge policy { premium-paid: true, status: "active" })
    )
    
    ;; Update premium pool
    (var-set total-premium-pool (+ (var-get total-premium-pool) premium-amount))
    
    (ok true)
  )
)

;; File a claim
(define-public (file-claim (policy-id uint) (claim-amount uint) (description (string-ascii 500)))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
      (claim-id (+ (var-get claim-nonce) u1))
    )
    (asserts! (is-eq tx-sender (get owner policy)) err-unauthorized)
    (asserts! (is-policy-active policy-id) err-policy-inactive)
    (asserts! (not (get claim-filed policy)) err-claim-exists)
    (asserts! (<= claim-amount (get cargo-value policy)) err-invalid-amount)
    (asserts! (> claim-amount u0) err-invalid-amount)
    
    ;; Create claim
    (map-set claims
      { claim-id: claim-id }
      {
        policy-id: policy-id,
        claimant: tx-sender,
        claim-amount: claim-amount,
        description: description,
        filed-at-block: stacks-block-height,
        status: "pending",
        verification-count: u0,
        approved: false,
        paid: false
      }
    )
    
    ;; Update policy
    (map-set policies
      { policy-id: policy-id }
      (merge policy { claim-filed: true, status: "claimed" })
    )
    
    (var-set claim-nonce claim-id)
    (ok claim-id)
  )
)

;; Verify a claim (validator function)
(define-public (verify-claim (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-claim-not-found))
      (already-verified (default-to false (get verified (map-get? claim-verifiers { claim-id: claim-id, verifier: tx-sender }))))
    )
    (asserts! (not already-verified) err-already-verified)
    (asserts! (is-eq (get status claim) "pending") err-invalid-status)
    
    ;; Record verification
    (map-set claim-verifiers
      { claim-id: claim-id, verifier: tx-sender }
      { verified: true, timestamp: stacks-block-height }
    )
    
    ;; Update verification count
    (map-set claims
      { claim-id: claim-id }
      (merge claim { verification-count: (+ (get verification-count claim) u1) })
    )
    
    (ok true)
  )
)

;; Approve and pay claim (after sufficient verifications)
(define-public (approve-claim (claim-id uint))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-claim-not-found))
      (policy (unwrap! (map-get? policies { policy-id: (get policy-id claim) }) err-not-found))
      (claim-amount (get claim-amount claim))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (>= (get verification-count claim) min-verification-count) err-verification-required)
    (asserts! (is-eq (get status claim) "pending") err-invalid-status)
    (asserts! (not (get paid claim)) err-already-paid)
    
    ;; Pay claim to claimant
    (unwrap! (as-contract (stx-transfer? claim-amount tx-sender (get claimant claim))) err-payment-failed)
    
    ;; Update claim status
    (map-set claims
      { claim-id: claim-id }
      (merge claim { status: "approved", approved: true, paid: true })
    )
    
    ;; Update policy status
    (map-set policies
      { policy-id: (get policy-id claim) }
      (merge policy { status: "settled" })
    )
    
    ;; Update total claims paid
    (var-set total-claims-paid (+ (var-get total-claims-paid) claim-amount))
    
    (ok true)
  )
)

;; Reject a claim
(define-public (reject-claim (claim-id uint) (reason (string-ascii 500)))
  (let
    (
      (claim (unwrap! (map-get? claims { claim-id: claim-id }) err-claim-not-found))
      (policy (unwrap! (map-get? policies { policy-id: (get policy-id claim) }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status claim) "pending") err-invalid-status)
    
    ;; Update claim status
    (map-set claims
      { claim-id: claim-id }
      (merge claim { status: "rejected", approved: false })
    )
    
    ;; Reactivate policy if not expired
    (if (not (is-policy-expired (get policy-id claim)))
      (map-set policies
        { policy-id: (get policy-id claim) }
        (merge policy { status: "active", claim-filed: false })
      )
      true
    )
    
    (ok true)
  )
)

;; Cancel a policy (before premium payment)
(define-public (cancel-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner policy)) err-unauthorized)
    (asserts! (not (get premium-paid policy)) err-already-paid)
    (asserts! (is-eq (get status policy) "pending") err-invalid-status)
    
    (map-set policies
      { policy-id: policy-id }
      (merge policy { status: "cancelled" })
    )
    
    (ok true)
  )
)

;; Add funds to underwriter pool
(define-public (add-underwriter-funds (amount uint))
  (let
    (
      (current-balance (default-to { balance: u0, policies-underwritten: u0 } 
                       (map-get? underwriter-balances { underwriter: tx-sender })))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (unwrap! (stx-transfer? amount tx-sender (as-contract tx-sender)) err-payment-failed)
    
    (map-set underwriter-balances
      { underwriter: tx-sender }
      { 
        balance: (+ (get balance current-balance) amount),
        policies-underwritten: (get policies-underwritten current-balance)
      }
    )
    
    (ok true)
  )
)

;; Withdraw underwriter funds
(define-public (withdraw-underwriter-funds (amount uint))
  (let
    (
      (balance-data (unwrap! (map-get? underwriter-balances { underwriter: tx-sender }) err-not-found))
      (current-balance (get balance balance-data))
    )
    (asserts! (>= current-balance amount) err-insufficient-funds)
    (asserts! (> amount u0) err-invalid-amount)
    
    (unwrap! (as-contract (stx-transfer? amount tx-sender tx-sender)) err-payment-failed)
    
    (map-set underwriter-balances
      { underwriter: tx-sender }
      (merge balance-data { balance: (- current-balance amount) })
    )
    
    (ok true)
  )
)

;; Set cargo risk profile (owner only)
(define-public (set-cargo-risk (cargo-type (string-ascii 50)) (risk-multiplier uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set cargo-risk-profiles { cargo-type: cargo-type } { risk-multiplier: risk-multiplier })
    (ok true)
  )
)

;; Set route risk profile (owner only)
(define-public (set-route-risk (route (string-ascii 100)) (risk-multiplier uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set route-risk-profiles { route: route } { risk-multiplier: risk-multiplier })
    (ok true)
  )
)

;; Pause contract (owner only)
(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused true)
    (ok true)
  )
)

;; Unpause contract (owner only)
(define-public (unpause-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused false)
    (ok true)
  )
)

;; Read-only Functions

;; Get policy details
(define-read-only (get-policy (policy-id uint))
  (ok (map-get? policies { policy-id: policy-id }))
)

;; Get claim details
(define-read-only (get-claim (claim-id uint))
  (ok (map-get? claims { claim-id: claim-id }))
)

;; Calculate premium
(define-read-only (calculate-premium (cargo-value uint) (cargo-type (string-ascii 50)) (route (string-ascii 100)) (period uint))
  (ok (calculate-premium-internal cargo-value cargo-type route period))
)

;; Get user policy by index
(define-read-only (get-user-policy (user principal) (index uint))
  (ok (map-get? user-policies { user: user, index: index }))
)

;; Get user policy count
(define-read-only (get-user-policy-count (user principal))
  (ok (default-to u0 (get count (map-get? user-policy-count { user: user }))))
)

;; Get underwriter balance
(define-read-only (get-underwriter-balance (underwriter principal))
  (ok (map-get? underwriter-balances { underwriter: underwriter }))
)

;; Get total premium pool
(define-read-only (get-total-premium-pool)
  (ok (var-get total-premium-pool))
)

;; Get total claims paid
(define-read-only (get-total-claims-paid)
  (ok (var-get total-claims-paid))
)

;; Get policy nonce
(define-read-only (get-policy-nonce)
  (ok (var-get policy-nonce))
)

;; Get claim nonce
(define-read-only (get-claim-nonce)
  (ok (var-get claim-nonce))
)

;; Check if contract is paused
(define-read-only (is-contract-paused)
  (ok (var-get contract-paused))
)

;; Get claim verifier status
(define-read-only (get-claim-verifier (claim-id uint) (verifier principal))
  (ok (map-get? claim-verifiers { claim-id: claim-id, verifier: verifier }))
)

;; Get cargo risk multiplier
(define-read-only (get-cargo-risk (cargo-type (string-ascii 50)))
  (ok (map-get? cargo-risk-profiles { cargo-type: cargo-type }))
)

;; Get route risk multiplier
(define-read-only (get-route-risk (route (string-ascii 100)))
  (ok (map-get? route-risk-profiles { route: route }))
)

;; Check if policy is active (read-only wrapper)
(define-read-only (check-policy-active (policy-id uint))
  (ok (is-policy-active policy-id))
)

;; Check if policy is expired (read-only wrapper)
(define-read-only (check-policy-expired (policy-id uint))
  (ok (is-policy-expired policy-id))
)

;; title: cargosafe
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

