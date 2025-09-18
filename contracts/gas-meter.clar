;; Gas Meter Contract
;; Manages gas meters, consumption tracking, and automated payment processing
;; Integrates with Gas Token contract for pay-per-unit consumption billing

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u2001))
(define-constant ERR_METER_NOT_FOUND (err u2002))
(define-constant ERR_METER_ALREADY_EXISTS (err u2003))
(define-constant ERR_INSUFFICIENT_BALANCE (err u2004))
(define-constant ERR_INVALID_AMOUNT (err u2005))
(define-constant ERR_PAYMENT_FAILED (err u2006))
(define-constant ERR_METER_INACTIVE (err u2007))
(define-constant ERR_INVALID_READING (err u2008))
(define-constant ERR_ACCOUNT_NOT_FOUND (err u2009))
(define-constant ERR_RATE_INVALID (err u2010))

;; Default values
(define-constant DEFAULT_RATE_PER_UNIT u1000000) ;; 1 token per unit (6 decimals)
(define-constant MIN_BALANCE_THRESHOLD u5000000) ;; 5 tokens minimum balance
(define-constant MAX_CONSUMPTION_PER_READING u10000) ;; Maximum units per reading

;; Data variables
(define-data-var gas-token-contract principal 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM.gas-token)
(define-data-var rate-per-unit uint DEFAULT_RATE_PER_UNIT)
(define-data-var total-meters uint u0)
(define-data-var total-consumption uint u0)
(define-data-var system-active bool true)
(define-data-var timestamp-counter uint u0)

;; Data structures
(define-map meters
  { meter-id: uint }
  {
    owner: principal,
    location: (string-ascii 100),
    current-reading: uint,
    last-reading: uint,
    total-consumption: uint,
    active: bool,
    created-at: uint,
    last-updated: uint
  })

(define-map user-accounts
  { user: principal }
  {
    balance: uint,
    total-spent: uint,
    total-consumption: uint,
    meter-count: uint,
    active: bool,
    created-at: uint
  })

(define-map meter-owners
  { meter-id: uint }
  principal)

(define-map authorized-operators
  principal
  bool)

(define-map consumption-history
  { meter-id: uint, timestamp: uint }
  {
    previous-reading: uint,
    current-reading: uint,
    consumption: uint,
    cost: uint,
    user: principal
  })

(define-map user-meter-list
  { user: principal, index: uint }
  uint)

;; Private functions

;; Check if user is authorized to operate the system
(define-private (is-authorized-operator (user principal))
  (or (is-eq user CONTRACT_OWNER)
      (default-to false (map-get? authorized-operators user))))

;; Calculate cost for given consumption
(define-private (calculate-cost (consumption uint))
  (* consumption (var-get rate-per-unit)))

;; Validate meter reading
(define-private (validate-reading (meter-id uint) (new-reading uint))
  (match (map-get? meters { meter-id: meter-id })
    meter-data (and
                 (get active meter-data)
                 (>= new-reading (get current-reading meter-data))
                 (<= (- new-reading (get current-reading meter-data)) MAX_CONSUMPTION_PER_READING))
    false))

;; Update user account balance and statistics
(define-private (update-user-account (user principal) (cost uint) (consumption uint))
  (match (map-get? user-accounts { user: user })
    account-data (let
                   ((new-balance (- (get balance account-data) cost))
                    (new-total-spent (+ (get total-spent account-data) cost))
                    (new-total-consumption (+ (get total-consumption account-data) consumption)))
                   (map-set user-accounts
                     { user: user }
                     (merge account-data
                       {
                         balance: new-balance,
                         total-spent: new-total-spent,
                         total-consumption: new-total-consumption
                       }))
                   (ok true))
    ERR_ACCOUNT_NOT_FOUND))

;; Record consumption in history
(define-private (record-consumption (meter-id uint) (previous-reading uint) (current-reading uint) (consumption uint) (cost uint) (user principal))
  (let
    ((timestamp (var-get timestamp-counter)))
    (begin
      (var-set timestamp-counter (+ timestamp u1))
      (map-set consumption-history
        { meter-id: meter-id, timestamp: timestamp }
        {
          previous-reading: previous-reading,
          current-reading: current-reading,
          consumption: consumption,
          cost: cost,
          user: user
        })
      (ok true))))

;; Public read-only functions

;; Get meter information
(define-read-only (get-meter (meter-id uint))
  (map-get? meters { meter-id: meter-id }))

;; Get user account information
(define-read-only (get-user-account (user principal))
  (map-get? user-accounts { user: user }))

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-meters: (var-get total-meters),
    total-consumption: (var-get total-consumption),
    rate-per-unit: (var-get rate-per-unit),
    system-active: (var-get system-active),
    gas-token-contract: (var-get gas-token-contract)
  })

;; Get meter owner
(define-read-only (get-meter-owner (meter-id uint))
  (map-get? meter-owners { meter-id: meter-id }))

;; Check if user is authorized operator
(define-read-only (is-operator-authorized (user principal))
  (ok (is-authorized-operator user)))

;; Get consumption history
(define-read-only (get-consumption-record (meter-id uint) (timestamp uint))
  (map-get? consumption-history { meter-id: meter-id, timestamp: timestamp }))

;; Calculate consumption cost
(define-read-only (get-consumption-cost (consumption uint))
  (ok (calculate-cost consumption)))

;; Get current rate per unit
(define-read-only (get-rate-per-unit)
  (ok (var-get rate-per-unit)))

;; Get user's meter by index
(define-read-only (get-user-meter (user principal) (index uint))
  (map-get? user-meter-list { user: user, index: index }))

;; Check if user has sufficient balance
(define-read-only (check-sufficient-balance (user principal) (required-amount uint))
  (match (map-get? user-accounts { user: user })
    account-data (ok (>= (get balance account-data) required-amount))
    (ok false)))

;; Public functions

;; Register new gas meter
(define-public (register-meter (owner principal) (location (string-ascii 100)) (initial-reading uint))
  (let
    ((meter-id (+ (var-get total-meters) u1))
     (timestamp (begin (var-set timestamp-counter (+ (var-get timestamp-counter) u1)) (var-get timestamp-counter))))
    (begin
      (asserts! (is-authorized-operator tx-sender) ERR_NOT_AUTHORIZED)
      (asserts! (var-get system-active) ERR_METER_INACTIVE)
      (asserts! (is-none (map-get? meters { meter-id: meter-id })) ERR_METER_ALREADY_EXISTS)
      
      ;; Create meter record
      (map-set meters
        { meter-id: meter-id }
        {
          owner: owner,
          location: location,
          current-reading: initial-reading,
          last-reading: initial-reading,
          total-consumption: u0,
          active: true,
          created-at: timestamp,
          last-updated: timestamp
        })
      
      ;; Set meter owner
      (map-set meter-owners { meter-id: meter-id } owner)
      
      ;; Update user account or create new one
      (match (map-get? user-accounts { user: owner })
        account-data (map-set user-accounts
                       { user: owner }
                       (merge account-data { meter-count: (+ (get meter-count account-data) u1) }))
        (map-set user-accounts
          { user: owner }
          {
            balance: u0,
            total-spent: u0,
            total-consumption: u0,
            meter-count: u1,
            active: true,
            created-at: timestamp
          }))
      
      ;; Add meter to user's meter list
      (match (map-get? user-accounts { user: owner })
        account-data (map-set user-meter-list
                       { user: owner, index: (- (get meter-count account-data) u1) }
                       meter-id)
        false)
      
      ;; Update total meters count
      (var-set total-meters meter-id)
      
      (print { action: "register-meter", meter-id: meter-id, owner: owner, location: location })
      (ok meter-id))))

;; Record gas consumption and process payment
(define-public (record-consumption-and-pay (meter-id uint) (new-reading uint))
  (let
    ((meter-data (unwrap! (map-get? meters { meter-id: meter-id }) ERR_METER_NOT_FOUND))
     (owner (get owner meter-data))
     (current-reading (get current-reading meter-data))
     (consumption (- new-reading current-reading))
     (cost (calculate-cost consumption))
     (timestamp (begin (var-set timestamp-counter (+ (var-get timestamp-counter) u1)) (var-get timestamp-counter))))
    (begin
      (asserts! (is-authorized-operator tx-sender) ERR_NOT_AUTHORIZED)
      (asserts! (var-get system-active) ERR_METER_INACTIVE)
      (asserts! (validate-reading meter-id new-reading) ERR_INVALID_READING)
      
      ;; Check user has sufficient balance
      (let
        ((user-account (unwrap! (map-get? user-accounts { user: owner }) ERR_ACCOUNT_NOT_FOUND)))
        (asserts! (>= (get balance user-account) cost) ERR_INSUFFICIENT_BALANCE))
      
      ;; Update meter data
      (map-set meters
        { meter-id: meter-id }
        (merge meter-data
          {
            current-reading: new-reading,
            last-reading: current-reading,
            total-consumption: (+ (get total-consumption meter-data) consumption),
            last-updated: timestamp
          }))
      
      ;; Update user account
      (unwrap! (update-user-account owner cost consumption) ERR_PAYMENT_FAILED)
      
      ;; Record consumption history
      (unwrap! (record-consumption meter-id current-reading new-reading consumption cost owner) ERR_PAYMENT_FAILED)
      
      ;; Update system total consumption
      (var-set total-consumption (+ (var-get total-consumption) consumption))
      
      (print { action: "record-consumption", meter-id: meter-id, consumption: consumption, cost: cost, owner: owner })
      (ok { consumption: consumption, cost: cost }))))

;; Add balance to user account
(define-public (add-balance (amount uint))
  (let
    ((timestamp (begin (var-set timestamp-counter (+ (var-get timestamp-counter) u1)) (var-get timestamp-counter))))
    (begin
      (asserts! (> amount u0) ERR_INVALID_AMOUNT)
      
      ;; Update or create user account
      (match (map-get? user-accounts { user: tx-sender })
        account-data (map-set user-accounts
                       { user: tx-sender }
                       (merge account-data { balance: (+ (get balance account-data) amount) }))
        (map-set user-accounts
          { user: tx-sender }
          {
            balance: amount,
            total-spent: u0,
            total-consumption: u0,
            meter-count: u0,
            active: true,
            created-at: timestamp
          }))
      
      (print { action: "add-balance", user: tx-sender, amount: amount })
      (ok true))))

;; Administrative functions

;; Set rate per unit (only owner)
(define-public (set-rate-per-unit (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (> new-rate u0) ERR_RATE_INVALID)
    (var-set rate-per-unit new-rate)
    (print { action: "set-rate", new-rate: new-rate })
    (ok true)))

;; Add authorized operator (only owner)
(define-public (add-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set authorized-operators operator true)
    (print { action: "add-operator", operator: operator })
    (ok true)))

;; Remove authorized operator (only owner)
(define-public (remove-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-delete authorized-operators operator)
    (print { action: "remove-operator", operator: operator })
    (ok true)))

;; Activate/deactivate meter (only owner or operators)
(define-public (set-meter-status (meter-id uint) (active bool))
  (let
    ((meter-data (unwrap! (map-get? meters { meter-id: meter-id }) ERR_METER_NOT_FOUND)))
    (begin
      (asserts! (is-authorized-operator tx-sender) ERR_NOT_AUTHORIZED)
      (map-set meters
        { meter-id: meter-id }
        (merge meter-data { active: active }))
      (print { action: "set-meter-status", meter-id: meter-id, active: active })
      (ok true))))

;; Set system status (only owner)
(define-public (set-system-status (active bool))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set system-active active)
    (print { action: "set-system-status", active: active })
    (ok true)))

;; Update gas token contract address (only owner)
(define-public (set-gas-token-contract (new-contract principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set gas-token-contract new-contract)
    (print { action: "set-gas-token-contract", contract: new-contract })
    (ok true)))

;; Initialize contract
(begin
  (map-set authorized-operators CONTRACT_OWNER true)
  (print { action: "initialize", owner: CONTRACT_OWNER }))

