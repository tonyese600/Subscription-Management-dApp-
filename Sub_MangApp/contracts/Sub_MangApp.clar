;; Subscription Management dApp Smart Contract
;; A decentralized subscription service management system

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-invalid-duration (err u105))
(define-constant err-subscription-expired (err u106))
(define-constant err-subscription-active (err u107))
(define-constant err-insufficient-balance (err u108))
(define-constant err-invalid-tier (err u109))
(define-constant err-service-inactive (err u110))

;; Data Variables
(define-data-var service-nonce uint u0)
(define-data-var subscription-nonce uint u0)
(define-data-var time-counter uint u0) ;; Simulated time counter instead of block-height
(define-data-var total-revenue uint u0)

;; Data Maps

;; Service/Product providers
(define-map services
  { service-id: uint }
  {
    provider: principal,
    name: (string-ascii 100),
    description: (string-ascii 500),
    is-active: bool,
    total-subscribers: uint,
    total-revenue: uint,
    created-at: uint
  }
)

;; Subscription tiers for each service
(define-map subscription-tiers
  { service-id: uint, tier-id: uint }
  {
    name: (string-ascii 50),
    price: uint,
    duration: uint, ;; Duration in time units
    features: (string-ascii 300),
    is-active: bool,
    subscriber-count: uint
  }
)

;; Track how many tiers a service has
(define-map service-tier-count
  { service-id: uint }
  { count: uint }
)

;; Active subscriptions
(define-map subscriptions
  { subscription-id: uint }
  {
    subscriber: principal,
    service-id: uint,
    tier-id: uint,
    start-time: uint,
    end-time: uint,
    auto-renew: bool,
    is-active: bool,
    total-paid: uint
  }
)

;; User's active subscription for a service
(define-map user-service-subscription
  { user: principal, service-id: uint }
  { subscription-id: uint }
)

;; Track all subscriptions by user
(define-map user-subscriptions
  { user: principal, index: uint }
  { subscription-id: uint }
)

(define-map user-subscription-count
  { user: principal }
  { count: uint }
)

;; Track all subscriptions by service
(define-map service-subscriptions
  { service-id: uint, index: uint }
  { subscription-id: uint }
)

;; Service provider lookup
(define-map service-by-provider
  { provider: principal, index: uint }
  { service-id: uint }
)

(define-map provider-service-count
  { provider: principal }
  { count: uint }
)

;; Subscription history for analytics
(define-map subscription-history
  { subscription-id: uint, event-index: uint }
  {
    event-type: (string-ascii 20), ;; "created", "renewed", "cancelled", "expired"
    timestamp: uint,
    amount: uint
  }
)

(define-map subscription-event-count
  { subscription-id: uint }
  { count: uint }
)

;; Revenue withdrawal tracking
(define-map provider-withdrawals
  { provider: principal }
  { total-withdrawn: uint, last-withdrawal: uint }
)

;; Read-only functions

;; Get current time counter
(define-read-only (get-current-time)
  (var-get time-counter)
)

;; Get service details
(define-read-only (get-service (service-id uint))
  (map-get? services { service-id: service-id })
)

;; Get subscription tier details
(define-read-only (get-tier (service-id uint) (tier-id uint))
  (map-get? subscription-tiers { service-id: service-id, tier-id: tier-id })
)

;; Get subscription details
(define-read-only (get-subscription (subscription-id uint))
  (map-get? subscriptions { subscription-id: subscription-id })
)

;; Get user's active subscription for a service
(define-read-only (get-user-service-subscription (user principal) (service-id uint))
  (match (map-get? user-service-subscription { user: user, service-id: service-id })
    sub-data (get-subscription (get subscription-id sub-data))
    none
  )
)

;; Check if subscription is currently valid
(define-read-only (is-subscription-valid (subscription-id uint))
  (match (get-subscription subscription-id)
    subscription
      (and
        (get is-active subscription)
        (>= (get end-time subscription) (var-get time-counter))
      )
    false
  )
)

;; Get user's subscription count
(define-read-only (get-user-subscription-count (user principal))
  (default-to u0 (get count (map-get? user-subscription-count { user: user })))
)

;; Get user's subscription by index
(define-read-only (get-user-subscription-by-index (user principal) (index uint))
  (match (map-get? user-subscriptions { user: user, index: index })
    sub-ref (get-subscription (get subscription-id sub-ref))
    none
  )
)

;; Get service tier count
(define-read-only (get-service-tier-count (service-id uint))
  (default-to u0 (get count (map-get? service-tier-count { service-id: service-id })))
)

;; Get provider's service count
(define-read-only (get-provider-service-count (provider principal))
  (default-to u0 (get count (map-get? provider-service-count { provider: provider })))
)

;; Get provider's service by index
(define-read-only (get-provider-service (provider principal) (index uint))
  (match (map-get? service-by-provider { provider: provider, index: index })
    service-ref (get-service (get service-id service-ref))
    none
  )
)

;; Get total platform revenue
(define-read-only (get-total-revenue)
  (var-get total-revenue)
)

;; Get provider withdrawal info
(define-read-only (get-provider-withdrawals (provider principal))
  (default-to 
    { total-withdrawn: u0, last-withdrawal: u0 }
    (map-get? provider-withdrawals { provider: provider })
  )
)

;; Get subscription event count
(define-read-only (get-subscription-event-count (subscription-id uint))
  (default-to u0 (get count (map-get? subscription-event-count { subscription-id: subscription-id })))
)

;; Get subscription history event
(define-read-only (get-subscription-event (subscription-id uint) (event-index uint))
  (map-get? subscription-history { subscription-id: subscription-id, event-index: event-index })
)

;; Private functions (moved before public functions that use them)

;; Record subscription event
(define-private (record-subscription-event 
                 (subscription-id uint) 
                 (event-type (string-ascii 20))
                 (amount uint))
  (let
    (
      (event-count (get-subscription-event-count subscription-id))
    )
    (map-set subscription-history
      { subscription-id: subscription-id, event-index: event-count }
      {
        event-type: event-type,
        timestamp: (var-get time-counter),
        amount: amount
      }
    )
    
    (map-set subscription-event-count
      { subscription-id: subscription-id }
      { count: (+ event-count u1) }
    )
    
    true
  )
)

;; Public functions

;; Advance time (simulated - in production this would be automated)
(define-public (advance-time (units uint))
  (begin
    (var-set time-counter (+ (var-get time-counter) units))
    (ok (var-get time-counter))
  )
)

;; Create a new service
(define-public (create-service (name (string-ascii 100)) (description (string-ascii 500)))
  (let
    (
      (service-id (var-get service-nonce))
      (provider-count (get-provider-service-count tx-sender))
    )
    ;; Create service
    (map-set services
      { service-id: service-id }
      {
        provider: tx-sender,
        name: name,
        description: description,
        is-active: true,
        total-subscribers: u0,
        total-revenue: u0,
        created-at: (var-get time-counter)
      }
    )
    
    ;; Add to provider's service list
    (map-set service-by-provider
      { provider: tx-sender, index: provider-count }
      { service-id: service-id }
    )
    
    ;; Update provider service count
    (map-set provider-service-count
      { provider: tx-sender }
      { count: (+ provider-count u1) }
    )
    
    ;; Initialize tier count
    (map-set service-tier-count
      { service-id: service-id }
      { count: u0 }
    )
    
    ;; Increment service nonce
    (var-set service-nonce (+ service-id u1))
    
    (ok service-id)
  )
)

;; Add subscription tier to a service
(define-public (add-subscription-tier 
                (service-id uint)
                (name (string-ascii 50))
                (price uint)
                (duration uint)
                (features (string-ascii 300)))
  (let
    (
      (service (unwrap! (get-service service-id) err-not-found))
      (tier-count (get-service-tier-count service-id))
    )
    ;; Only service provider can add tiers
    (asserts! (is-eq tx-sender (get provider service)) err-unauthorized)
    (asserts! (> price u0) err-invalid-amount)
    (asserts! (> duration u0) err-invalid-duration)
    
    ;; Add tier
    (map-set subscription-tiers
      { service-id: service-id, tier-id: tier-count }
      {
        name: name,
        price: price,
        duration: duration,
        features: features,
        is-active: true,
        subscriber-count: u0
      }
    )
    
    ;; Update tier count
    (map-set service-tier-count
      { service-id: service-id }
      { count: (+ tier-count u1) }
    )
    
    (ok tier-count)
  )
)

;; Subscribe to a service
(define-public (subscribe (service-id uint) (tier-id uint) (auto-renew bool))
  (let
    (
      (service (unwrap! (get-service service-id) err-not-found))
      (tier (unwrap! (get-tier service-id tier-id) err-invalid-tier))
      (subscription-id (var-get subscription-nonce))
      (current-time (var-get time-counter))
      (end-time (+ current-time (get duration tier)))
      (user-sub-count (get-user-subscription-count tx-sender))
      (service-sub-count (get total-subscribers service))
      (existing-sub (map-get? user-service-subscription { user: tx-sender, service-id: service-id }))
    )
    ;; Check service is active
    (asserts! (get is-active service) err-service-inactive)
    (asserts! (get is-active tier) err-invalid-tier)
    
    ;; Check user doesn't already have active subscription
    (asserts! (is-none existing-sub) err-subscription-active)
    
    ;; Transfer payment to contract (held for provider)
    (try! (stx-transfer? (get price tier) tx-sender (as-contract tx-sender)))
    
    ;; Create subscription
    (map-set subscriptions
      { subscription-id: subscription-id }
      {
        subscriber: tx-sender,
        service-id: service-id,
        tier-id: tier-id,
        start-time: current-time,
        end-time: end-time,
        auto-renew: auto-renew,
        is-active: true,
        total-paid: (get price tier)
      }
    )
    
    ;; Map user to subscription
    (map-set user-service-subscription
      { user: tx-sender, service-id: service-id }
      { subscription-id: subscription-id }
    )
    
    ;; Add to user's subscription list
    (map-set user-subscriptions
      { user: tx-sender, index: user-sub-count }
      { subscription-id: subscription-id }
    )
    
    ;; Update user subscription count
    (map-set user-subscription-count
      { user: tx-sender }
      { count: (+ user-sub-count u1) }
    )
    
    ;; Add to service subscription list
    (map-set service-subscriptions
      { service-id: service-id, index: service-sub-count }
      { subscription-id: subscription-id }
    )
    
    ;; Update service statistics
    (map-set services
      { service-id: service-id }
      (merge service {
        total-subscribers: (+ service-sub-count u1),
        total-revenue: (+ (get total-revenue service) (get price tier))
      })
    )
    
    ;; Update tier statistics
    (map-set subscription-tiers
      { service-id: service-id, tier-id: tier-id }
      (merge tier {
        subscriber-count: (+ (get subscriber-count tier) u1)
      })
    )
    
    ;; Update total revenue
    (var-set total-revenue (+ (var-get total-revenue) (get price tier)))
    
    ;; Record event (no try! needed for private functions)
    (record-subscription-event subscription-id "created" (get price tier))
    
    ;; Increment subscription nonce
    (var-set subscription-nonce (+ subscription-id u1))
    
    (ok subscription-id)
  )
)

;; Renew subscription
(define-public (renew-subscription (subscription-id uint))
  (let
    (
      (subscription (unwrap! (get-subscription subscription-id) err-not-found))
      (service-id (get service-id subscription))
      (tier-id (get tier-id subscription))
      (service (unwrap! (get-service service-id) err-not-found))
      (tier (unwrap! (get-tier service-id tier-id) err-invalid-tier))
      (current-time (var-get time-counter))
      (new-end-time (+ current-time (get duration tier)))
    )
    ;; Only subscriber can renew
    (asserts! (is-eq tx-sender (get subscriber subscription)) err-unauthorized)
    (asserts! (get is-active subscription) err-subscription-expired)
    
    ;; Transfer payment
    (try! (stx-transfer? (get price tier) tx-sender (as-contract tx-sender)))
    
    ;; Update subscription
    (map-set subscriptions
      { subscription-id: subscription-id }
      (merge subscription {
        start-time: current-time,
        end-time: new-end-time,
        total-paid: (+ (get total-paid subscription) (get price tier))
      })
    )
    
    ;; Update service revenue
    (map-set services
      { service-id: service-id }
      (merge service {
        total-revenue: (+ (get total-revenue service) (get price tier))
      })
    )
    
    ;; Update total revenue
    (var-set total-revenue (+ (var-get total-revenue) (get price tier)))
    
    ;; Record event
    (record-subscription-event subscription-id "renewed" (get price tier))
    
    (ok true)
  )
)

;; Cancel subscription
(define-public (cancel-subscription (subscription-id uint))
  (let
    (
      (subscription (unwrap! (get-subscription subscription-id) err-not-found))
      (service-id (get service-id subscription))
    )
    ;; Only subscriber can cancel
    (asserts! (is-eq tx-sender (get subscriber subscription)) err-unauthorized)
    (asserts! (get is-active subscription) err-subscription-expired)
    
    ;; Update subscription
    (map-set subscriptions
      { subscription-id: subscription-id }
      (merge subscription {
        auto-renew: false,
        is-active: false
      })
    )
    
    ;; Remove from user-service mapping
    (map-delete user-service-subscription 
      { user: tx-sender, service-id: service-id }
    )
    
    ;; Record event
    (record-subscription-event subscription-id "cancelled" u0)
    
    (ok true)
  )
)

;; Provider withdraws revenue
(define-public (withdraw-revenue (service-id uint) (amount uint))
  (let
    (
      (service (unwrap! (get-service service-id) err-not-found))
      (withdrawal-info (get-provider-withdrawals tx-sender))
    )
    ;; Only provider can withdraw
    (asserts! (is-eq tx-sender (get provider service)) err-unauthorized)
    (asserts! (> amount u0) err-invalid-amount)
    
    ;; Transfer from contract to provider
    (try! (as-contract (stx-transfer? amount tx-sender (get provider service))))
    
    ;; Update withdrawal record
    (map-set provider-withdrawals
      { provider: tx-sender }
      {
        total-withdrawn: (+ (get total-withdrawn withdrawal-info) amount),
        last-withdrawal: (var-get time-counter)
      }
    )
    
    (ok amount)
  )
)

;; Update service status
(define-public (update-service-status (service-id uint) (is-active bool))
  (let
    (
      (service (unwrap! (get-service service-id) err-not-found))
    )
    ;; Only provider can update
    (asserts! (is-eq tx-sender (get provider service)) err-unauthorized)
    
    (map-set services
      { service-id: service-id }
      (merge service { is-active: is-active })
    )
    
    (ok true)
  )
)

;; Update tier status
(define-public (update-tier-status (service-id uint) (tier-id uint) (is-active bool))
  (let
    (
      (service (unwrap! (get-service service-id) err-not-found))
      (tier (unwrap! (get-tier service-id tier-id) err-invalid-tier))
    )
    ;; Only provider can update
    (asserts! (is-eq tx-sender (get provider service)) err-unauthorized)
    
    (map-set subscription-tiers
      { service-id: service-id, tier-id: tier-id }
      (merge tier { is-active: is-active })
    )
    
    (ok true)
  )
)