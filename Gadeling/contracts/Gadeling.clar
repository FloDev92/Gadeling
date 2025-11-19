;; Gadeling: Homeless Services Network
;; Coordinates shelters, resources, and services through decentralized verification
;; and Proof-of-Care tokenomics

;; ============================================
;; CONSTANTS
;; ============================================

;; Contract owner
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_UNAUTHORIZED (err u1001))
(define-constant ERR_NOT_FOUND (err u1002))
(define-constant ERR_ALREADY_EXISTS (err u1003))
(define-constant ERR_INVALID_AMOUNT (err u1004))
(define-constant ERR_INSUFFICIENT_BALANCE (err u1005))
(define-constant ERR_INVALID_STATE (err u1006))
(define-constant ERR_CAPACITY_EXCEEDED (err u1007))
(define-constant ERR_SERVICE_EXPIRED (err u1008))
(define-constant ERR_BOND_LOCKED (err u1009))
(define-constant ERR_VERIFICATION_FAILED (err u1010))
(define-constant ERR_COOLDOWN_ACTIVE (err u1011))
(define-constant ERR_INVALID_PARAMETERS (err u1012))
(define-constant ERR_ZERO_ADDRESS (err u1013))
(define-constant ERR_SELF_VERIFICATION (err u1014))
(define-constant ERR_INVALID_REGION (err u1015))

;; Service types
(define-constant SERVICE_SHELTER u1)
(define-constant SERVICE_FOOD u2)
(define-constant SERVICE_MEDICAL u3)
(define-constant SERVICE_MENTAL_HEALTH u4)
(define-constant SERVICE_JOB_TRAINING u5)
(define-constant SERVICE_LEGAL_AID u6)

;; Provider status
(define-constant STATUS_PENDING u1)
(define-constant STATUS_ACTIVE u2)
(define-constant STATUS_SUSPENDED u3)
(define-constant STATUS_DEACTIVATED u4)

;; Time constants (in blocks, ~10 min per block)
(define-constant BLOCKS_PER_DAY u144)
(define-constant BOND_LOCK_PERIOD u1008) ;; 7 days
(define-constant SERVICE_TOKEN_VALIDITY u4320) ;; 30 days
(define-constant VERIFICATION_WINDOW u288) ;; 2 days
(define-constant COOLDOWN_PERIOD u144) ;; 1 day
(define-constant EPOCH_LENGTH u1008) ;; 7 days for yield calculation

;; Economic constants
(define-constant MIN_PROVIDER_BOND u1000000) ;; 1 STX minimum bond
(define-constant BASE_YIELD_RATE u500) ;; 5% base annual yield (in basis points)
(define-constant MAX_IMPACT_MULTIPLIER u300) ;; 3x maximum multiplier
(define-constant PROTOCOL_FEE_RATE u100) ;; 1% protocol fee
(define-constant VERIFICATION_REWARD u10000) ;; 0.01 STX per verification
(define-constant SCALE_FACTOR u10000) ;; For percentage calculations

;; ============================================
;; DATA VARIABLES
;; ============================================

;; Protocol state
(define-data-var protocol-paused bool false)
(define-data-var total-providers uint u0)
(define-data-var total-donations uint u0)
(define-data-var total-services-delivered uint u0)
(define-data-var current-epoch uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var next-provider-id uint u1)
(define-data-var next-service-token-id uint u1)
(define-data-var next-donation-id uint u1)
(define-data-var next-booking-id uint u1)

;; Governance
(define-data-var governance-token-supply uint u0)
(define-data-var quorum-threshold uint u1000) ;; Minimum votes for proposal

;; ============================================
;; DATA MAPS
;; ============================================

;; Service providers (shelters, food banks, clinics, etc.)
(define-map providers
  { provider-id: uint }
  {
    owner: principal,
    name: (string-ascii 64),
    service-type: uint,
    region-code: uint,
    capacity: uint,
    current-occupancy: uint,
    bond-amount: uint,
    status: uint,
    reputation-score: uint,
    total-services: uint,
    registered-at: uint,
    last-active: uint
  }
)

;; Provider lookup by principal
(define-map provider-by-principal
  { owner: principal }
  { provider-id: uint }
)

;; Service capacity futures (tokenized future capacity)
(define-map capacity-futures
  { provider-id: uint, date-block: uint }
  {
    total-slots: uint,
    booked-slots: uint,
    price-per-slot: uint
  }
)

;; Service tokens (privacy-preserving access tokens for clients)
(define-map service-tokens
  { token-id: uint }
  {
    holder: principal,
    service-type: uint,
    region-code: uint,
    issued-at: uint,
    expires-at: uint,
    is-used: bool
  }
)

;; Bookings (advance reservations)
(define-map bookings
  { booking-id: uint }
  {
    token-id: uint,
    provider-id: uint,
    scheduled-block: uint,
    is-fulfilled: bool,
    is-cancelled: bool
  }
)

;; Service delivery records
(define-map service-records
  { provider-id: uint, token-id: uint }
  {
    delivered-at: uint,
    verification-status: uint, ;; 0: pending, 1: verified, 2: disputed
    verifier: (optional principal),
    impact-score: uint
  }
)

;; Donations and donor accounts
(define-map donor-accounts
  { donor: principal }
  {
    total-donated: uint,
    current-balance: uint,
    accumulated-yield: uint,
    preferred-region: uint,
    preferred-service: uint,
    last-deposit: uint
  }
)

;; Individual donations for tracking
(define-map donations
  { donation-id: uint }
  {
    donor: principal,
    amount: uint,
    region-code: uint,
    service-type: uint,
    timestamp: uint,
    yield-earned: uint
  }
)

;; Regional impact scores (for yield multipliers)
(define-map regional-impact
  { region-code: uint, service-type: uint }
  {
    demand-score: uint, ;; Higher = more underserved
    supply-score: uint, ;; Higher = more providers
    impact-multiplier: uint
  }
)

;; Governance token balances
(define-map governance-balances
  { holder: principal }
  { balance: uint }
)

;; Verifier registry
(define-map authorized-verifiers
  { verifier: principal }
  {
    is-active: bool,
    verifications-count: uint,
    accuracy-score: uint
  }
)

;; Provider bonds with lock tracking
(define-map provider-bonds
  { provider-id: uint }
  {
    amount: uint,
    locked-until: uint,
    pending-withdrawal: uint
  }
)

;; Epoch snapshots for yield calculation
(define-map epoch-snapshots
  { epoch: uint, region-code: uint }
  {
    total-donations: uint,
    total-services: uint,
    yield-pool: uint
  }
)

;; ============================================
;; AUTHORIZATION FUNCTIONS
;; ============================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT_OWNER)
)

(define-private (is-protocol-active)
  (not (var-get protocol-paused))
)

(define-private (is-authorized-verifier (verifier principal))
  (match (map-get? authorized-verifiers { verifier: verifier })
    verifier-data (get is-active verifier-data)
    false
  )
)

(define-private (is-provider-owner (provider-id uint) (caller principal))
  (match (map-get? providers { provider-id: provider-id })
    provider (is-eq (get owner provider) caller)
    false
  )
)

;; ============================================
;; PROVIDER MANAGEMENT
;; ============================================

;; Register a new service provider
(define-public (register-provider 
  (name (string-ascii 64))
  (service-type uint)
  (region-code uint)
  (capacity uint)
  (bond-amount uint))
  (let
    (
      (provider-id (var-get next-provider-id))
      (existing-provider (map-get? provider-by-principal { owner: tx-sender }))
    )
    ;; Validations
    (asserts! (is-protocol-active) ERR_INVALID_STATE)
    (asserts! (is-none existing-provider) ERR_ALREADY_EXISTS)
    (asserts! (>= bond-amount MIN_PROVIDER_BOND) ERR_INVALID_AMOUNT)
    (asserts! (> capacity u0) ERR_INVALID_PARAMETERS)
    (asserts! (> region-code u0) ERR_INVALID_REGION)
    (asserts! (and (>= service-type SERVICE_SHELTER) (<= service-type SERVICE_LEGAL_AID)) ERR_INVALID_PARAMETERS)
    
    ;; Transfer bond
    (try! (stx-transfer? bond-amount tx-sender (as-contract tx-sender)))
    
    ;; Create provider record
    (map-set providers
      { provider-id: provider-id }
      {
        owner: tx-sender,
        name: name,
        service-type: service-type,
        region-code: region-code,
        capacity: capacity,
        current-occupancy: u0,
        bond-amount: bond-amount,
        status: STATUS_PENDING,
        reputation-score: u100,
        total-services: u0,
        registered-at: stacks-block-height,
        last-active: stacks-block-height
      }
    )
    
    ;; Create bond record
    (map-set provider-bonds
      { provider-id: provider-id }
      {
        amount: bond-amount,
        locked-until: (+ stacks-block-height BOND_LOCK_PERIOD),
        pending-withdrawal: u0
      }
    )
    
    ;; Create lookup
    (map-set provider-by-principal
      { owner: tx-sender }
      { provider-id: provider-id }
    )
    
    ;; Update counters
    (var-set next-provider-id (+ provider-id u1))
    (var-set total-providers (+ (var-get total-providers) u1))
    
    (ok provider-id)
  )
)

;; Activate a provider (by contract owner or governance)
(define-public (activate-provider (provider-id uint))
  (let
    (
      (provider (unwrap! (map-get? providers { provider-id: provider-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status provider) STATUS_PENDING) ERR_INVALID_STATE)
    
    (map-set providers
      { provider-id: provider-id }
      (merge provider { status: STATUS_ACTIVE })
    )
    
    ;; Mint governance tokens for provider
    (try! (mint-governance-tokens (get owner provider) u100))
    
    (ok true)
  )
)

;; Update provider capacity
(define-public (update-capacity (provider-id uint) (new-capacity uint))
  (let
    (
      (provider (unwrap! (map-get? providers { provider-id: provider-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-provider-owner provider-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (>= new-capacity (get current-occupancy provider)) ERR_INVALID_PARAMETERS)
    
    (map-set providers
      { provider-id: provider-id }
      (merge provider { 
        capacity: new-capacity,
        last-active: stacks-block-height 
      })
    )
    
    (ok true)
  )
)

;; Add to provider bond
(define-public (increase-bond (provider-id uint) (amount uint))
  (let
    (
      (provider (unwrap! (map-get? providers { provider-id: provider-id }) ERR_NOT_FOUND))
      (bond (unwrap! (map-get? provider-bonds { provider-id: provider-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-provider-owner provider-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Transfer additional bond
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update bond record
    (map-set provider-bonds
      { provider-id: provider-id }
      (merge bond { amount: (+ (get amount bond) amount) })
    )
    
    ;; Update provider record
    (map-set providers
      { provider-id: provider-id }
      (merge provider { bond-amount: (+ (get bond-amount provider) amount) })
    )
    
    (ok true)
  )
)

;; Request bond withdrawal (starts lock period)
(define-public (request-bond-withdrawal (provider-id uint) (amount uint))
  (let
    (
      (provider (unwrap! (map-get? providers { provider-id: provider-id }) ERR_NOT_FOUND))
      (bond (unwrap! (map-get? provider-bonds { provider-id: provider-id }) ERR_NOT_FOUND))
      (remaining (- (get amount bond) amount))
    )
    (asserts! (is-provider-owner provider-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (>= remaining MIN_PROVIDER_BOND) ERR_INVALID_AMOUNT)
    (asserts! (is-eq (get pending-withdrawal bond) u0) ERR_INVALID_STATE)
    
    ;; Set pending withdrawal
    (map-set provider-bonds
      { provider-id: provider-id }
      (merge bond {
        pending-withdrawal: amount,
        locked-until: (+ stacks-block-height BOND_LOCK_PERIOD)
      })
    )
    
    (ok true)
  )
)

;; Complete bond withdrawal after lock period
(define-public (complete-bond-withdrawal (provider-id uint))
  (let
    (
      (provider (unwrap! (map-get? providers { provider-id: provider-id }) ERR_NOT_FOUND))
      (bond (unwrap! (map-get? provider-bonds { provider-id: provider-id }) ERR_NOT_FOUND))
      (withdrawal-amount (get pending-withdrawal bond))
    )
    (asserts! (is-provider-owner provider-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (> withdrawal-amount u0) ERR_INVALID_STATE)
    (asserts! (>= stacks-block-height (get locked-until bond)) ERR_BOND_LOCKED)
    
    ;; Transfer bond back
    (try! (as-contract (stx-transfer? withdrawal-amount tx-sender (get owner provider))))
    
    ;; Update records
    (map-set provider-bonds
      { provider-id: provider-id }
      (merge bond {
        amount: (- (get amount bond) withdrawal-amount),
        pending-withdrawal: u0
      })
    )
    
    (map-set providers
      { provider-id: provider-id }
      (merge provider { bond-amount: (- (get bond-amount provider) withdrawal-amount) })
    )
    
    (ok withdrawal-amount)
  )
)

;; ============================================
;; SERVICE TOKEN SYSTEM
;; ============================================

;; Issue service token to client (by authorized issuer)
(define-public (issue-service-token 
  (recipient principal)
  (service-type uint)
  (region-code uint))
  (let
    (
      (token-id (var-get next-service-token-id))
    )
    ;; Only authorized issuers can create tokens
    (asserts! (or (is-contract-owner) (is-authorized-verifier tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (is-protocol-active) ERR_INVALID_STATE)
    (asserts! (not (is-eq recipient (as-contract tx-sender))) ERR_ZERO_ADDRESS)
    
    ;; Create service token
    (map-set service-tokens
      { token-id: token-id }
      {
        holder: recipient,
        service-type: service-type,
        region-code: region-code,
        issued-at: stacks-block-height,
        expires-at: (+ stacks-block-height SERVICE_TOKEN_VALIDITY),
        is-used: false
      }
    )
    
    (var-set next-service-token-id (+ token-id u1))
    
    (ok token-id)
  )
)

;; Transfer service token
(define-public (transfer-service-token (token-id uint) (recipient principal))
  (let
    (
      (token (unwrap! (map-get? service-tokens { token-id: token-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-eq (get holder token) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (not (get is-used token)) ERR_INVALID_STATE)
    (asserts! (< stacks-block-height (get expires-at token)) ERR_SERVICE_EXPIRED)
    (asserts! (not (is-eq recipient (as-contract tx-sender))) ERR_ZERO_ADDRESS)
    
    (map-set service-tokens
      { token-id: token-id }
      (merge token { holder: recipient })
    )
    
    (ok true)
  )
)

;; ============================================
;; CAPACITY FUTURES & BOOKINGS
;; ============================================

;; Create capacity future (provider lists future availability)
(define-public (create-capacity-future 
  (provider-id uint)
  (date-block uint)
  (slots uint)
  (price-per-slot uint))
  (let
    (
      (provider (unwrap! (map-get? providers { provider-id: provider-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-provider-owner provider-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get status provider) STATUS_ACTIVE) ERR_INVALID_STATE)
    (asserts! (> date-block stacks-block-height) ERR_INVALID_PARAMETERS)
    (asserts! (<= slots (get capacity provider)) ERR_CAPACITY_EXCEEDED)
    
    (map-set capacity-futures
      { provider-id: provider-id, date-block: date-block }
      {
        total-slots: slots,
        booked-slots: u0,
        price-per-slot: price-per-slot
      }
    )
    
    (ok true)
  )
)

;; Book a service slot using service token
(define-public (book-service 
  (token-id uint)
  (provider-id uint)
  (scheduled-block uint))
  (let
    (
      (token (unwrap! (map-get? service-tokens { token-id: token-id }) ERR_NOT_FOUND))
      (provider (unwrap! (map-get? providers { provider-id: provider-id }) ERR_NOT_FOUND))
      (future (unwrap! (map-get? capacity-futures { provider-id: provider-id, date-block: scheduled-block }) ERR_NOT_FOUND))
      (booking-id (var-get next-booking-id))
    )
    ;; Validations
    (asserts! (is-eq (get holder token) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (not (get is-used token)) ERR_INVALID_STATE)
    (asserts! (< stacks-block-height (get expires-at token)) ERR_SERVICE_EXPIRED)
    (asserts! (is-eq (get service-type token) (get service-type provider)) ERR_INVALID_PARAMETERS)
    (asserts! (< (get booked-slots future) (get total-slots future)) ERR_CAPACITY_EXCEEDED)
    
    ;; Pay for slot if there's a price
    (if (> (get price-per-slot future) u0)
      (try! (stx-transfer? (get price-per-slot future) tx-sender (get owner provider)))
      true
    )
    
    ;; Create booking
    (map-set bookings
      { booking-id: booking-id }
      {
        token-id: token-id,
        provider-id: provider-id,
        scheduled-block: scheduled-block,
        is-fulfilled: false,
        is-cancelled: false
      }
    )
    
    ;; Update future capacity
    (map-set capacity-futures
      { provider-id: provider-id, date-block: scheduled-block }
      (merge future { booked-slots: (+ (get booked-slots future) u1) })
    )
    
    ;; Mark token as used
    (map-set service-tokens
      { token-id: token-id }
      (merge token { is-used: true })
    )
    
    (var-set next-booking-id (+ booking-id u1))
    
    (ok booking-id)
  )
)

;; Fulfill a booking (provider confirms service delivered)
(define-public (fulfill-booking (booking-id uint))
  (let
    (
      (booking (unwrap! (map-get? bookings { booking-id: booking-id }) ERR_NOT_FOUND))
      (provider (unwrap! (map-get? providers { provider-id: (get provider-id booking) }) ERR_NOT_FOUND))
    )
    (asserts! (is-provider-owner (get provider-id booking) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (not (get is-fulfilled booking)) ERR_INVALID_STATE)
    (asserts! (not (get is-cancelled booking)) ERR_INVALID_STATE)
    
    ;; Update booking
    (map-set bookings
      { booking-id: booking-id }
      (merge booking { is-fulfilled: true })
    )
    
    ;; Create service record for verification
    (map-set service-records
      { provider-id: (get provider-id booking), token-id: (get token-id booking) }
      {
        delivered-at: stacks-block-height,
        verification-status: u0,
        verifier: none,
        impact-score: u0
      }
    )
    
    ;; Update provider stats
    (map-set providers
      { provider-id: (get provider-id booking) }
      (merge provider {
        total-services: (+ (get total-services provider) u1),
        last-active: stacks-block-height
      })
    )
    
    (var-set total-services-delivered (+ (var-get total-services-delivered) u1))
    
    (ok true)
  )
)

;; ============================================
;; DONATION & YIELD SYSTEM
;; ============================================

;; Make a donation with optional targeting
(define-public (donate 
  (amount uint)
  (region-code uint)
  (service-type uint))
  (let
    (
      (donation-id (var-get next-donation-id))
      (donor-account (default-to
        {
          total-donated: u0,
          current-balance: u0,
          accumulated-yield: u0,
          preferred-region: u0,
          preferred-service: u0,
          last-deposit: u0
        }
        (map-get? donor-accounts { donor: tx-sender })
      ))
    )
    (asserts! (is-protocol-active) ERR_INVALID_STATE)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Transfer funds
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update donor account
    (map-set donor-accounts
      { donor: tx-sender }
      {
        total-donated: (+ (get total-donated donor-account) amount),
        current-balance: (+ (get current-balance donor-account) amount),
        accumulated-yield: (get accumulated-yield donor-account),
        preferred-region: (if (> region-code u0) region-code (get preferred-region donor-account)),
        preferred-service: (if (> service-type u0) service-type (get preferred-service donor-account)),
        last-deposit: stacks-block-height
      }
    )
    
    ;; Record donation
    (map-set donations
      { donation-id: donation-id }
      {
        donor: tx-sender,
        amount: amount,
        region-code: region-code,
        service-type: service-type,
        timestamp: stacks-block-height,
        yield-earned: u0
      }
    )
    
    (var-set next-donation-id (+ donation-id u1))
    (var-set total-donations (+ (var-get total-donations) amount))
    
    ;; Mint governance tokens proportional to donation
    (try! (mint-governance-tokens tx-sender (/ amount u100000))) ;; 1 token per 0.1 STX
    
    (ok donation-id)
  )
)

;; Calculate yield for a donor based on impact
(define-private (calculate-donor-yield (donor principal) (region-code uint) (service-type uint))
  (let
    (
      (donor-account (unwrap! (map-get? donor-accounts { donor: donor }) ERR_NOT_FOUND))
      (impact-data (default-to
        { demand-score: u100, supply-score: u100, impact-multiplier: u100 }
        (map-get? regional-impact { region-code: region-code, service-type: service-type })
      ))
      (base-yield (/ (* (get current-balance donor-account) BASE_YIELD_RATE) SCALE_FACTOR))
      (multiplied-yield (/ (* base-yield (get impact-multiplier impact-data)) u100))
    )
    (ok multiplied-yield)
  )
)

;; Claim accumulated yield
(define-public (claim-yield)
  (let
    (
      (donor-account (unwrap! (map-get? donor-accounts { donor: tx-sender }) ERR_NOT_FOUND))
      (yield-amount (get accumulated-yield donor-account))
    )
    (asserts! (> yield-amount u0) ERR_INVALID_AMOUNT)
    
    ;; Transfer yield
    (try! (as-contract (stx-transfer? yield-amount tx-sender tx-sender)))
    
    ;; Reset accumulated yield
    (map-set donor-accounts
      { donor: tx-sender }
      (merge donor-account { accumulated-yield: u0 })
    )
    
    (ok yield-amount)
  )
)

;; Withdraw donation (partial or full)
(define-public (withdraw-donation (amount uint))
  (let
    (
      (donor-account (unwrap! (map-get? donor-accounts { donor: tx-sender }) ERR_NOT_FOUND))
    )
    (asserts! (<= amount (get current-balance donor-account)) ERR_INSUFFICIENT_BALANCE)
    
    ;; Transfer funds back
    (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
    
    ;; Update account
    (map-set donor-accounts
      { donor: tx-sender }
      (merge donor-account {
        current-balance: (- (get current-balance donor-account) amount)
      })
    )
    
    (ok amount)
  )
)

;; ============================================
;; VERIFICATION SYSTEM
;; ============================================

;; Register as verifier
(define-public (register-verifier)
  (begin
    (asserts! (is-none (map-get? authorized-verifiers { verifier: tx-sender })) ERR_ALREADY_EXISTS)
    
    (map-set authorized-verifiers
      { verifier: tx-sender }
      {
        is-active: false, ;; Needs activation
        verifications-count: u0,
        accuracy-score: u100
      }
    )
    
    (ok true)
  )
)

;; Activate verifier (governance/owner)
(define-public (activate-verifier (verifier principal))
  (let
    (
      (verifier-data (unwrap! (map-get? authorized-verifiers { verifier: verifier }) ERR_NOT_FOUND))
    )
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    
    (map-set authorized-verifiers
      { verifier: verifier }
      (merge verifier-data { is-active: true })
    )
    
    (ok true)
  )
)

;; Verify a service delivery
(define-public (verify-service (provider-id uint) (token-id uint) (impact-score uint))
  (let
    (
      (record (unwrap! (map-get? service-records { provider-id: provider-id, token-id: token-id }) ERR_NOT_FOUND))
      (provider (unwrap! (map-get? providers { provider-id: provider-id }) ERR_NOT_FOUND))
      (verifier-data (unwrap! (map-get? authorized-verifiers { verifier: tx-sender }) ERR_NOT_FOUND))
    )
    ;; Validations
    (asserts! (get is-active verifier-data) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get verification-status record) u0) ERR_INVALID_STATE)
    (asserts! (not (is-eq tx-sender (get owner provider))) ERR_SELF_VERIFICATION)
    (asserts! (<= (- stacks-block-height (get delivered-at record)) VERIFICATION_WINDOW) ERR_SERVICE_EXPIRED)
    (asserts! (<= impact-score u100) ERR_INVALID_PARAMETERS)
    
    ;; Update service record
    (map-set service-records
      { provider-id: provider-id, token-id: token-id }
      (merge record {
        verification-status: u1,
        verifier: (some tx-sender),
        impact-score: impact-score
      })
    )
    
    ;; Update verifier stats
    (map-set authorized-verifiers
      { verifier: tx-sender }
      (merge verifier-data {
        verifications-count: (+ (get verifications-count verifier-data) u1)
      })
    )
    
    ;; Update provider reputation
    (map-set providers
      { provider-id: provider-id }
      (merge provider {
        reputation-score: (/ (+ (get reputation-score provider) impact-score) u2)
      })
    )
    
    ;; Reward verifier
    (try! (as-contract (stx-transfer? VERIFICATION_REWARD tx-sender tx-sender)))
    
    ;; Mint governance tokens for successful verification
    (try! (mint-governance-tokens tx-sender u1))
    
    (ok true)
  )
)

;; Dispute a verification
(define-public (dispute-service (provider-id uint) (token-id uint))
  (let
    (
      (record (unwrap! (map-get? service-records { provider-id: provider-id, token-id: token-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-provider-owner provider-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get verification-status record) u1) ERR_INVALID_STATE)
    
    ;; Set to disputed status
    (map-set service-records
      { provider-id: provider-id, token-id: token-id }
      (merge record { verification-status: u2 })
    )
    
    (ok true)
  )
)

;; ============================================
;; GOVERNANCE TOKEN FUNCTIONS
;; ============================================

(define-private (mint-governance-tokens (recipient principal) (amount uint))
  (let
    (
      (current-balance (default-to { balance: u0 } (map-get? governance-balances { holder: recipient })))
    )
    ;; Validate recipient is not zero address
    (asserts! (not (is-eq recipient (as-contract tx-sender))) ERR_ZERO_ADDRESS)
    
    (map-set governance-balances
      { holder: recipient }
      { balance: (+ (get balance current-balance) amount) }
    )
    (var-set governance-token-supply (+ (var-get governance-token-supply) amount))
    (ok amount)
  )
)

;; Transfer governance tokens
(define-public (transfer-governance-tokens (amount uint) (recipient principal))
  (let
    (
      (sender-balance (unwrap! (map-get? governance-balances { holder: tx-sender }) ERR_INSUFFICIENT_BALANCE))
      (recipient-balance (default-to { balance: u0 } (map-get? governance-balances { holder: recipient })))
    )
    (asserts! (>= (get balance sender-balance) amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (not (is-eq recipient (as-contract tx-sender))) ERR_ZERO_ADDRESS)
    
    (map-set governance-balances
      { holder: tx-sender }
      { balance: (- (get balance sender-balance) amount) }
    )
    
    (map-set governance-balances
      { holder: recipient }
      { balance: (+ (get balance recipient-balance) amount) }
    )
    
    (ok true)
  )
)

;; ============================================
;; REGIONAL IMPACT MANAGEMENT
;; ============================================

;; Update regional impact scores (governance function)
(define-public (update-regional-impact 
  (region-code uint)
  (service-type uint)
  (demand-score uint)
  (supply-score uint))
  (let
    (
      (multiplier (calculate-impact-multiplier demand-score supply-score))
    )
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (<= demand-score u100) ERR_INVALID_PARAMETERS)
    (asserts! (<= supply-score u100) ERR_INVALID_PARAMETERS)
    
    (map-set regional-impact
      { region-code: region-code, service-type: service-type }
      {
        demand-score: demand-score,
        supply-score: supply-score,
        impact-multiplier: multiplier
      }
    )
    
    (ok multiplier)
  )
)

;; Calculate impact multiplier based on demand/supply ratio
(define-private (calculate-impact-multiplier (demand uint) (supply uint))
  (let
    (
      (ratio (if (> supply u0)
               (/ (* demand u100) supply)
               MAX_IMPACT_MULTIPLIER))
    )
    (if (> ratio MAX_IMPACT_MULTIPLIER)
      MAX_IMPACT_MULTIPLIER
      ratio
    )
  )
)

;; ============================================
;; ADMIN FUNCTIONS
;; ============================================

;; Pause/unpause protocol
(define-public (set-protocol-paused (paused bool))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (var-set protocol-paused paused)
    (ok true)
  )
)

;; Suspend a provider
(define-public (suspend-provider (provider-id uint))
  (let
    (
      (provider (unwrap! (map-get? providers { provider-id: provider-id }) ERR_NOT_FOUND))
    )
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    
    (map-set providers
      { provider-id: provider-id }
      (merge provider { status: STATUS_SUSPENDED })
    )
    
    (ok true)
  )
)

;; Advance epoch (for yield calculations)
(define-public (advance-epoch)
  (let
    (
      (current (var-get current-epoch))
    )
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    
    (var-set current-epoch (+ current u1))
    
    (ok (+ current u1))
  )
)

;; Withdraw protocol fees
(define-public (withdraw-treasury (amount uint) (recipient principal))
  (begin
    (asserts! (is-contract-owner) ERR_UNAUTHORIZED)
    (asserts! (<= amount (var-get treasury-balance)) ERR_INSUFFICIENT_BALANCE)
    
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    
    (ok amount)
  )
)

;; ============================================
;; READ-ONLY FUNCTIONS
;; ============================================

;; Get provider details
(define-read-only (get-provider (provider-id uint))
  (map-get? providers { provider-id: provider-id })
)

;; Get provider by principal
(define-read-only (get-provider-by-owner (owner principal))
  (match (map-get? provider-by-principal { owner: owner })
    lookup (map-get? providers { provider-id: (get provider-id lookup) })
    none
  )
)

;; Get service token
(define-read-only (get-service-token (token-id uint))
  (map-get? service-tokens { token-id: token-id })
)

;; Get booking details
(define-read-only (get-booking (booking-id uint))
  (map-get? bookings { booking-id: booking-id })
)

;; Get donor account
(define-read-only (get-donor-account (donor principal))
  (map-get? donor-accounts { donor: donor })
)

;; Get capacity future
(define-read-only (get-capacity-future (provider-id uint) (date-block uint))
  (map-get? capacity-futures { provider-id: provider-id, date-block: date-block })
)

;; Get service record
(define-read-only (get-service-record (provider-id uint) (token-id uint))
  (map-get? service-records { provider-id: provider-id, token-id: token-id })
)

;; Get regional impact data
(define-read-only (get-regional-impact (region-code uint) (service-type uint))
  (map-get? regional-impact { region-code: region-code, service-type: service-type })
)

;; Get governance balance
(define-read-only (get-governance-balance (holder principal))
  (default-to { balance: u0 } (map-get? governance-balances { holder: holder }))
)

;; Get verifier info
(define-read-only (get-verifier (verifier principal))
  (map-get? authorized-verifiers { verifier: verifier })
)

;; Get provider bond info
(define-read-only (get-provider-bond (provider-id uint))
  (map-get? provider-bonds { provider-id: provider-id })
)

;; Get protocol stats
(define-read-only (get-protocol-stats)
  {
    total-providers: (var-get total-providers),
    total-donations: (var-get total-donations),
    total-services-delivered: (var-get total-services-delivered),
    current-epoch: (var-get current-epoch),
    governance-token-supply: (var-get governance-token-supply),
    protocol-paused: (var-get protocol-paused)
  }
)

;; Check if token is valid
(define-read-only (is-token-valid (token-id uint))
  (match (map-get? service-tokens { token-id: token-id })
    token (and 
            (not (get is-used token))
            (< stacks-block-height (get expires-at token)))
    false
  )
)

;; Calculate available capacity for provider
(define-read-only (get-available-capacity (provider-id uint))
  (match (map-get? providers { provider-id: provider-id })
    provider (- (get capacity provider) (get current-occupancy provider))
    u0
  )
)