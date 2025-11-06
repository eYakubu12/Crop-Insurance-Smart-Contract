(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-policy-expired (err u105))
(define-constant err-policy-not-active (err u106))
(define-constant err-claim-already-processed (err u107))
(define-constant err-invalid-weather-data (err u108))
(define-constant err-unauthorized-oracle (err u109))

(define-constant err-transfer-not-found (err u115))
(define-constant err-transfer-expired (err u116))
(define-constant err-self-transfer (err u117))

(define-constant err-invalid-risk-score (err u111))
(define-constant err-risk-data-not-found (err u112))

(define-constant err-insufficient-approvals (err u118))
(define-constant err-already-approved (err u119))
(define-constant err-not-co-insurer (err u120))
(define-constant err-max-co-insurers (err u121))

(define-constant err-invalid-tier (err u110))

(define-constant err-endorsement-not-found (err u122))
(define-constant err-endorsement-already-processed (err u123))
(define-constant err-invalid-endorsement (err u124))

(define-data-var next-endorsement-id uint u1)

(define-data-var next-policy-id uint u1)
(define-data-var contract-balance uint u0)
(define-data-var oracle-address principal contract-owner)

(define-map policies
  { policy-id: uint }
  {
    farmer: principal,
    premium-paid: uint,
    coverage-amount: uint,
    start-block: uint,
    end-block: uint,
    crop-type: (string-ascii 50),
    location: (string-ascii 100),
    is-active: bool,
    claim-processed: bool
  }
)

(define-map weather-events
  { event-id: uint }
  {
    event-type: (string-ascii 20),
    location: (string-ascii 100),
    severity: uint,
    block-height: uint,
    verified: bool
  }
)

(define-map farmer-policies
  { farmer: principal }
  { policy-ids: (list 50 uint) }
)

(define-data-var next-event-id uint u1)

(define-public (create-policy (premium uint) (coverage-amount uint) (duration-blocks uint) (crop-type (string-ascii 50)) (location (string-ascii 100)))
  (let
    (
      (policy-id (var-get next-policy-id))
      (current-block stacks-block-height)
      (end-block (+ current-block duration-blocks))
    )
    (asserts! (> premium u0) err-invalid-amount)
    (asserts! (> coverage-amount u0) err-invalid-amount)
    (asserts! (>= coverage-amount (* premium u2)) err-invalid-amount)
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    (map-set policies
      { policy-id: policy-id }
      {
        farmer: tx-sender,
        premium-paid: premium,
        coverage-amount: coverage-amount,
        start-block: current-block,
        end-block: end-block,
        crop-type: crop-type,
        location: location,
        is-active: true,
        claim-processed: false
      }
    )
    (let
      (
        (current-policies (default-to { policy-ids: (list) } (map-get? farmer-policies { farmer: tx-sender })))
        (updated-policies (unwrap! (as-max-len? (append (get policy-ids current-policies) policy-id) u50) err-invalid-amount))
      )
      (map-set farmer-policies { farmer: tx-sender } { policy-ids: updated-policies })
    )
    (var-set next-policy-id (+ policy-id u1))
    (var-set contract-balance (+ (var-get contract-balance) premium))
    (ok policy-id)
  )
)

(define-public (report-weather-event (event-type (string-ascii 20)) (location (string-ascii 100)) (severity uint))
  (let
    (
      (event-id (var-get next-event-id))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq tx-sender (var-get oracle-address)) err-unauthorized-oracle)
    (asserts! (and (>= severity u1) (<= severity u10)) err-invalid-weather-data)
    (map-set weather-events
      { event-id: event-id }
      {
        event-type: event-type,
        location: location,
        severity: severity,
        block-height: current-block,
        verified: true
      }
    )
    (var-set next-event-id (+ event-id u1))
    (ok event-id)
  )
)

(define-public (file-claim (policy-id uint) (event-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
      (weather-event (unwrap! (map-get? weather-events { event-id: event-id }) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq (get farmer policy) tx-sender) err-owner-only)
    (asserts! (get is-active policy) err-policy-not-active)
    (asserts! (< current-block (get end-block policy)) err-policy-expired)
    (asserts! (not (get claim-processed policy)) err-claim-already-processed)
    (asserts! (get verified weather-event) err-invalid-weather-data)
    (asserts! (>= (get block-height weather-event) (get start-block policy)) err-invalid-weather-data)
    (asserts! (is-eq (get location policy) (get location weather-event)) err-invalid-weather-data)
    (asserts! (>= (get severity weather-event) u6) err-invalid-weather-data)
    (let
      (
        (payout-amount (calculate-payout (get coverage-amount policy) (get severity weather-event)))
      )
      (asserts! (<= payout-amount (var-get contract-balance)) err-insufficient-funds)
      (try! (as-contract (stx-transfer? payout-amount tx-sender (get farmer policy))))
      (map-set policies
        { policy-id: policy-id }
        (merge policy { claim-processed: true, is-active: false })
      )
      (var-set contract-balance (- (var-get contract-balance) payout-amount))
      (ok payout-amount)
    )
  )
)

(define-private (calculate-payout (coverage-amount uint) (severity uint))
  (if (>= severity u9)
    coverage-amount
    (if (>= severity u7)
      (/ (* coverage-amount u75) u100)
      (/ (* coverage-amount u50) u100)
    )
  )
)

(define-public (cancel-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
      (current-block stacks-block-height)
    )
    (asserts! (is-eq (get farmer policy) tx-sender) err-owner-only)
    (asserts! (get is-active policy) err-policy-not-active)
    (asserts! (< current-block (get end-block policy)) err-policy-expired)
    (asserts! (not (get claim-processed policy)) err-claim-already-processed)
    (let
      (
        (refund-amount (/ (get premium-paid policy) u2))
      )
      (try! (as-contract (stx-transfer? refund-amount tx-sender (get farmer policy))))
      (map-set policies
        { policy-id: policy-id }
        (merge policy { is-active: false })
      )
      (var-set contract-balance (- (var-get contract-balance) refund-amount))
      (ok refund-amount)
    )
  )
)

(define-public (set-oracle (new-oracle principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set oracle-address new-oracle)
    (ok true)
  )
)

(define-public (withdraw-funds (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount (var-get contract-balance)) err-insufficient-funds)
    (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
    (var-set contract-balance (- (var-get contract-balance) amount))
    (ok amount)
  )
)

(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-weather-event (event-id uint))
  (map-get? weather-events { event-id: event-id })
)

(define-read-only (get-farmer-policies (farmer principal))
  (map-get? farmer-policies { farmer: farmer })
)

(define-read-only (get-contract-balance)
  (var-get contract-balance)
)

(define-read-only (get-next-policy-id)
  (var-get next-policy-id)
)

(define-read-only (get-oracle-address)
  (var-get oracle-address)
)

(define-read-only (is-policy-eligible-for-claim (policy-id uint) (event-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy
    (match (map-get? weather-events { event-id: event-id })
      weather-event
      (and
        (get is-active policy)
        (not (get claim-processed policy))
        (< stacks-block-height (get end-block policy))
        (get verified weather-event)
        (>= (get block-height weather-event) (get start-block policy))
        (is-eq (get location policy) (get location weather-event))
        (>= (get severity weather-event) u6)
      )
      false
    )
    false
  )
)

(define-read-only (calculate-potential-payout (policy-id uint) (event-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy
    (match (map-get? weather-events { event-id: event-id })
      weather-event
      (some (calculate-payout (get coverage-amount policy) (get severity weather-event)))
      none
    )
    none
  )
)


(define-map farmer-tiers
  { farmer: principal }
  { 
    tier: uint,
    policies-purchased: uint,
    total-premiums-paid: uint,
    last-updated: uint
  }
)

(define-private (calculate-discount-tier (policies-count uint))
  (if (>= policies-count u10)
    u4
    (if (>= policies-count u5)
      u3
      (if (>= policies-count u3)
        u2
        (if (>= policies-count u1)
          u1
          u0
        )
      )
    )
  )
)

(define-private (calculate-discount-percentage (tier uint))
  (if (is-eq tier u4)
    u20
    (if (is-eq tier u3)
      u15
      (if (is-eq tier u2)
        u10
        (if (is-eq tier u1)
          u5
          u0
        )
      )
    )
  )
)

(define-private (apply-discount (premium uint) (discount-percentage uint))
  (- premium (/ (* premium discount-percentage) u100))
)

(define-private (update-farmer-tier (farmer principal) (premium uint))
  (let
    (
      (current-tier-data (default-to 
        { tier: u0, policies-purchased: u0, total-premiums-paid: u0, last-updated: u0 }
        (map-get? farmer-tiers { farmer: farmer })
      ))
      (new-policies-count (+ (get policies-purchased current-tier-data) u1))
      (new-total-premiums (+ (get total-premiums-paid current-tier-data) premium))
      (new-tier (calculate-discount-tier new-policies-count))
    )
    (map-set farmer-tiers
      { farmer: farmer }
      {
        tier: new-tier,
        policies-purchased: new-policies-count,
        total-premiums-paid: new-total-premiums,
        last-updated: stacks-block-height
      }
    )
    new-tier
  )
)

(define-read-only (get-farmer-tier (farmer principal))
  (map-get? farmer-tiers { farmer: farmer })
)

(define-read-only (get-discount-for-farmer (farmer principal))
  (match (map-get? farmer-tiers { farmer: farmer })
    tier-data (calculate-discount-percentage (get tier tier-data))
    u0
  )
)

(define-read-only (calculate-discounted-premium (farmer principal) (premium uint))
  (let
    (
      (discount-percentage (get-discount-for-farmer farmer))
      (discounted-premium (apply-discount premium discount-percentage))
    )
    { 
      original-premium: premium,
      discount-percentage: discount-percentage,
      discounted-premium: discounted-premium,
      savings: (- premium discounted-premium)
    }
  )
)

(define-map location-risk-factors
  { location: (string-ascii 100) }
  {
    flood-risk: uint,
    drought-risk: uint,
    storm-risk: uint,
    temperature-variance: uint,
    historical-events: uint
  }
)

(define-map crop-vulnerability
  { crop-type: (string-ascii 50) }
  {
    drought-sensitivity: uint,
    flood-sensitivity: uint,
    storm-sensitivity: uint,
    temperature-sensitivity: uint
  }
)

(define-map policy-risk-scores
  { policy-id: uint }
  {
    overall-score: uint,
    location-score: uint,
    crop-score: uint,
    risk-level: (string-ascii 10),
    assessment-block: uint
  }
)

(define-public (set-location-risk (location (string-ascii 100)) (flood uint) (drought uint) (storm uint) (temp-var uint) (historical uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (<= flood u10) (<= drought u10) (<= storm u10) (<= temp-var u10) (<= historical u20)) err-invalid-risk-score)
    (map-set location-risk-factors
      { location: location }
      {
        flood-risk: flood,
        drought-risk: drought,
        storm-risk: storm,
        temperature-variance: temp-var,
        historical-events: historical
      }
    )
    (ok true)
  )
)

(define-public (set-crop-vulnerability (crop (string-ascii 50)) (drought uint) (flood uint) (storm uint) (temp uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (<= drought u10) (<= flood u10) (<= storm u10) (<= temp u10)) err-invalid-risk-score)
    (map-set crop-vulnerability
      { crop-type: crop }
      {
        drought-sensitivity: drought,
        flood-sensitivity: flood,
        storm-sensitivity: storm,
        temperature-sensitivity: temp
      }
    )
    (ok true)
  )
)

(define-private (calculate-location-risk-score (location (string-ascii 100)))
  (match (map-get? location-risk-factors { location: location })
    risk-data
    (+ (get flood-risk risk-data)
       (get drought-risk risk-data)
       (get storm-risk risk-data)
       (get temperature-variance risk-data)
       (/ (get historical-events risk-data) u2))
    u25
  )
)

(define-private (calculate-crop-risk-score (crop (string-ascii 50)))
  (match (map-get? crop-vulnerability { crop-type: crop })
    vuln-data
    (+ (get drought-sensitivity vuln-data)
       (get flood-sensitivity vuln-data)
       (get storm-sensitivity vuln-data)
       (get temperature-sensitivity vuln-data))
    u20
  )
)

(define-private (determine-risk-level (score uint))
  (if (>= score u60)
    "HIGH"
    (if (>= score u40)
      "MEDIUM"
      "LOW"
    )
  )
)

(define-public (assess-policy-risk (policy-id uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
      (location-score (calculate-location-risk-score (get location policy)))
      (crop-score (calculate-crop-risk-score (get crop-type policy)))
      (overall-score (+ location-score crop-score))
    )
    (map-set policy-risk-scores
      { policy-id: policy-id }
      {
        overall-score: overall-score,
        location-score: location-score,
        crop-score: crop-score,
        risk-level: (determine-risk-level overall-score),
        assessment-block: stacks-block-height
      }
    )
    (ok overall-score)
  )
)

(define-read-only (get-policy-risk-score (policy-id uint))
  (map-get? policy-risk-scores { policy-id: policy-id })
)

(define-read-only (get-location-risk (location (string-ascii 100)))
  (map-get? location-risk-factors { location: location })
)

(define-read-only (get-crop-vulnerability-data (crop (string-ascii 50)))
  (map-get? crop-vulnerability { crop-type: crop })
)

(define-map policy-transfers
  { transfer-id: uint }
  {
    policy-id: uint,
    seller: principal,
    buyer: principal,
    transfer-price: uint,
    expiry-block: uint,
    is-active: bool
  }
)

(define-data-var next-transfer-id uint u1)

(define-public (initiate-policy-transfer (policy-id uint) (buyer principal) (transfer-price uint) (duration-blocks uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
      (transfer-id (var-get next-transfer-id))
      (current-block stacks-block-height)
      (expiry-block (+ current-block duration-blocks))
    )
    (asserts! (is-eq (get farmer policy) tx-sender) err-owner-only)
    (asserts! (get is-active policy) err-policy-not-active)
    (asserts! (not (is-eq tx-sender buyer)) err-self-transfer)
    (asserts! (> transfer-price u0) err-invalid-amount)
    (map-set policy-transfers
      { transfer-id: transfer-id }
      {
        policy-id: policy-id,
        seller: tx-sender,
        buyer: buyer,
        transfer-price: transfer-price,
        expiry-block: expiry-block,
        is-active: true
      }
    )
    (var-set next-transfer-id (+ transfer-id u1))
    (ok transfer-id)
  )
)

(define-public (approve-policy-transfer (transfer-id uint))
  (let
    (
      (transfer-request (unwrap! (map-get? policy-transfers { transfer-id: transfer-id }) err-transfer-not-found))
      (policy (unwrap! (map-get? policies { policy-id: (get policy-id transfer-request) }) err-not-found))
      (current-block stacks-block-height)
      (transfer-fee (/ (get transfer-price transfer-request) u20))
    )
    (asserts! (is-eq tx-sender (get buyer transfer-request)) err-owner-only)
    (asserts! (get is-active transfer-request) err-transfer-not-found)
    (asserts! (< current-block (get expiry-block transfer-request)) err-transfer-expired)
    (asserts! (get is-active policy) err-policy-not-active)
    (try! (stx-transfer? (get transfer-price transfer-request) tx-sender (get seller transfer-request)))
    (try! (stx-transfer? transfer-fee tx-sender (as-contract tx-sender)))
    (map-set policies
      { policy-id: (get policy-id transfer-request) }
      (merge policy { farmer: (get buyer transfer-request) })
    )
    (map-set policy-transfers
      { transfer-id: transfer-id }
      (merge transfer-request { is-active: false })
    )
    (var-set contract-balance (+ (var-get contract-balance) transfer-fee))
    (ok true)
  )
)

(define-public (withdraw-transfer-request (transfer-id uint))
  (let
    (
      (transfer-request (unwrap! (map-get? policy-transfers { transfer-id: transfer-id }) err-transfer-not-found))
    )
    (asserts! (is-eq tx-sender (get seller transfer-request)) err-owner-only)
    (asserts! (get is-active transfer-request) err-transfer-not-found)
    (map-set policy-transfers
      { transfer-id: transfer-id }
      (merge transfer-request { is-active: false })
    )
    (ok true)
  )
)

(define-read-only (get-transfer-request (transfer-id uint))
  (map-get? policy-transfers { transfer-id: transfer-id })
)

(define-map co-insurance-policies
  { policy-id: uint }
  {
    co-insurers: (list 5 { participant: principal, contribution-percentage: uint }),
    total-co-insurers: uint,
    requires-approvals: uint,
    is-co-insured: bool
  }
)

(define-map co-insurer-approvals
  { policy-id: uint, action-type: (string-ascii 20) }
  {
    approvers: (list 5 principal),
    approval-count: uint,
    action-executed: bool
  }
)

(define-public (create-co-insurance-policy 
  (premium uint) 
  (coverage-amount uint) 
  (duration-blocks uint) 
  (crop-type (string-ascii 50)) 
  (location (string-ascii 100))
  (co-insurers (list 5 { participant: principal, contribution-percentage: uint }))
  (required-approvals uint))
  (let
    (
      (policy-id (var-get next-policy-id))
      (current-block stacks-block-height)
      (end-block (+ current-block duration-blocks))
      (total-percentage (fold + (map get-contribution-percentage co-insurers) u0))
      (co-insurers-count (len co-insurers))
    )
    (asserts! (is-eq total-percentage u100) err-invalid-amount)
    (asserts! (and (>= co-insurers-count u2) (<= co-insurers-count u5)) err-max-co-insurers)
    (asserts! (and (>= required-approvals u2) (<= required-approvals co-insurers-count)) err-invalid-amount)
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    (map-set policies
      { policy-id: policy-id }
      { farmer: tx-sender, premium-paid: premium, coverage-amount: coverage-amount, start-block: current-block, end-block: end-block, crop-type: crop-type, location: location, is-active: true, claim-processed: false }
    )
    (map-set co-insurance-policies
      { policy-id: policy-id }
      { co-insurers: co-insurers, total-co-insurers: co-insurers-count, requires-approvals: required-approvals, is-co-insured: true }
    )
    (var-set next-policy-id (+ policy-id u1))
    (var-set contract-balance (+ (var-get contract-balance) premium))
    (ok policy-id)
  )
)

(define-public (approve-co-insurer-action (policy-id uint) (action-type (string-ascii 20)))
  (let
    (
      (co-insurance (unwrap! (map-get? co-insurance-policies { policy-id: policy-id }) err-not-found))
      (current-approval (default-to { approvers: (list), approval-count: u0, action-executed: false } (map-get? co-insurer-approvals { policy-id: policy-id, action-type: action-type })))
      (is-co-insurer (is-some (index-of (map get-participant-principal (get co-insurers co-insurance)) tx-sender)))
    )
    (asserts! is-co-insurer err-not-co-insurer)
    (asserts! (is-none (index-of (get approvers current-approval) tx-sender)) err-already-approved)
    (asserts! (not (get action-executed current-approval)) err-claim-already-processed)
    (let
      (
        (updated-approvers (unwrap! (as-max-len? (append (get approvers current-approval) tx-sender) u5) err-max-co-insurers))
        (new-approval-count (+ (get approval-count current-approval) u1))
      )
      (map-set co-insurer-approvals
        { policy-id: policy-id, action-type: action-type }
        { approvers: updated-approvers, approval-count: new-approval-count, action-executed: false }
      )
      (ok new-approval-count)
    )
  )
)

(define-private (get-contribution-percentage (co-insurer { participant: principal, contribution-percentage: uint }))
  (get contribution-percentage co-insurer)
)

(define-private (get-participant-principal (co-insurer { participant: principal, contribution-percentage: uint }))
  (get participant co-insurer)
)

(define-read-only (get-co-insurance-details (policy-id uint))
  (map-get? co-insurance-policies { policy-id: policy-id })
)

(define-read-only (get-action-approval-status (policy-id uint) (action-type (string-ascii 20)))
  (map-get? co-insurer-approvals { policy-id: policy-id, action-type: action-type })
)

(define-map policy-endorsements
  { endorsement-id: uint }
  {
    policy-id: uint,
    farmer: principal,
    additional-coverage: uint,
    additional-premium: uint,
    duration-extension: uint,
    submitted-block: uint,
    processed: bool,
    approved: bool
  }
)

(define-map endorsement-history
  { policy-id: uint }
  { endorsement-ids: (list 10 uint) }
)

(define-public (create-endorsement (policy-id uint) (additional-coverage uint) (duration-extension uint))
  (let
    (
      (policy (unwrap! (map-get? policies { policy-id: policy-id }) err-not-found))
      (endorsement-id (var-get next-endorsement-id))
      (current-block stacks-block-height)
      (coverage-increase-ratio (if (> additional-coverage u0) (/ additional-coverage (get coverage-amount policy)) u0))
      (base-premium (get premium-paid policy))
      (calculated-premium (+ (/ (* base-premium coverage-increase-ratio) u100) (/ (* base-premium duration-extension) u1000)))
    )
    (asserts! (is-eq (get farmer policy) tx-sender) err-owner-only)
    (asserts! (get is-active policy) err-policy-not-active)
    (asserts! (< current-block (get end-block policy)) err-policy-expired)
    (asserts! (or (> additional-coverage u0) (> duration-extension u0)) err-invalid-endorsement)
    (try! (stx-transfer? calculated-premium tx-sender (as-contract tx-sender)))
    (map-set policy-endorsements
      { endorsement-id: endorsement-id }
      {
        policy-id: policy-id,
        farmer: tx-sender,
        additional-coverage: additional-coverage,
        additional-premium: calculated-premium,
        duration-extension: duration-extension,
        submitted-block: current-block,
        processed: false,
        approved: false
      }
    )
    (let
      (
        (current-history (default-to { endorsement-ids: (list) } (map-get? endorsement-history { policy-id: policy-id })))
        (updated-history (unwrap! (as-max-len? (append (get endorsement-ids current-history) endorsement-id) u10) err-invalid-endorsement))
      )
      (map-set endorsement-history { policy-id: policy-id } { endorsement-ids: updated-history })
    )
    (var-set next-endorsement-id (+ endorsement-id u1))
    (var-set contract-balance (+ (var-get contract-balance) calculated-premium))
    (ok endorsement-id)
  )
)

(define-public (approve-endorsement (endorsement-id uint))
  (let
    (
      (endorsement (unwrap! (map-get? policy-endorsements { endorsement-id: endorsement-id }) err-endorsement-not-found))
      (policy (unwrap! (map-get? policies { policy-id: (get policy-id endorsement) }) err-not-found))
      (new-coverage (+ (get coverage-amount policy) (get additional-coverage endorsement)))
      (new-end-block (+ (get end-block policy) (get duration-extension endorsement)))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (get processed endorsement)) err-endorsement-already-processed)
    (map-set policies
      { policy-id: (get policy-id endorsement) }
      (merge policy { coverage-amount: new-coverage, end-block: new-end-block })
    )
    (map-set policy-endorsements
      { endorsement-id: endorsement-id }
      (merge endorsement { processed: true, approved: true })
    )
    (ok true)
  )
)

(define-read-only (get-endorsement (endorsement-id uint))
  (map-get? policy-endorsements { endorsement-id: endorsement-id })
)

(define-read-only (get-policy-endorsements (policy-id uint))
  (map-get? endorsement-history { policy-id: policy-id })
)