;; Gas Token Contract (GBT)
;; Manages the native Gasbit tokens used for gas consumption payments
;; Implements a fungible token with minting capabilities and administrative controls

;; Define the fungible token
(define-fungible-token gasbit-token)

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u1001))
(define-constant ERR_INSUFFICIENT_BALANCE (err u1002))
(define-constant ERR_INVALID_AMOUNT (err u1003))
(define-constant ERR_TRANSFER_FAILED (err u1004))
(define-constant ERR_MINT_FAILED (err u1005))
(define-constant ERR_BURN_FAILED (err u1006))
(define-constant TOKEN_DECIMALS u6)
(define-constant MAX_SUPPLY u1000000000000) ;; 1 million tokens with 6 decimals

;; Data variables
(define-data-var total-supply uint u0)
(define-data-var token-name (string-ascii 32) "Gasbit Token")
(define-data-var token-symbol (string-ascii 10) "GBT")
(define-data-var token-uri (optional (string-utf8 256)) none)

;; Data maps
(define-map authorized-minters principal bool)
(define-map account-balances principal uint)
(define-map allowances { spender: principal, owner: principal } uint)

;; Private functions

;; Check if caller is authorized to mint tokens
(define-private (is-authorized-minter (caller principal))
  (or (is-eq caller CONTRACT_OWNER)
      (default-to false (map-get? authorized-minters caller))))

;; Update account balance in the map
(define-private (set-balance (account principal) (balance uint))
  (map-set account-balances account balance))

;; Get account balance from map or return 0
(define-private (get-balance-map (account principal))
  (default-to u0 (map-get? account-balances account)))

;; Validate transfer parameters
(define-private (validate-transfer (amount uint) (sender principal) (recipient principal))
  (and
    (> amount u0)
    (not (is-eq sender recipient))
    (>= (ft-get-balance gasbit-token sender) amount)))

;; Update balances for both sender and recipient
(define-private (update-balances (sender principal) (recipient principal) (amount uint))
  (let
    ((sender-balance (ft-get-balance gasbit-token sender))
     (recipient-balance (ft-get-balance gasbit-token recipient)))
    (begin
      (set-balance sender (- sender-balance amount))
      (set-balance recipient (+ recipient-balance amount))
      (ok true))))

;; Public functions

;; Get token info
(define-read-only (get-name)
  (ok (var-get token-name)))

(define-read-only (get-symbol)
  (ok (var-get token-symbol)))

(define-read-only (get-decimals)
  (ok TOKEN_DECIMALS))

(define-read-only (get-balance (who principal))
  (ok (ft-get-balance gasbit-token who)))

(define-read-only (get-total-supply)
  (ok (ft-get-supply gasbit-token)))

(define-read-only (get-token-uri)
  (ok (var-get token-uri)))

;; Get maximum supply allowed
(define-read-only (get-max-supply)
  (ok MAX_SUPPLY))

;; Check if address is authorized minter
(define-read-only (is-minter-authorized (minter principal))
  (ok (is-authorized-minter minter)))

;; Get allowance for spender
(define-read-only (get-allowance (owner principal) (spender principal))
  (ok (default-to u0 (map-get? allowances { spender: spender, owner: owner }))))

;; Transfer tokens
(define-public (transfer (amount uint) (sender principal) (recipient principal) (memo (optional (buff 34))))
  (begin
    (asserts! (is-eq tx-sender sender) ERR_NOT_AUTHORIZED)
    (asserts! (validate-transfer amount sender recipient) ERR_INVALID_AMOUNT)
    (match (ft-transfer? gasbit-token amount sender recipient)
      success (begin
                (unwrap! (update-balances sender recipient amount) ERR_TRANSFER_FAILED)
                (print { action: "transfer", sender: sender, recipient: recipient, amount: amount, memo: memo })
                (ok true))
      error ERR_TRANSFER_FAILED)))

;; Mint new tokens (only authorized minters)
(define-public (mint (amount uint) (recipient principal))
  (let
    ((current-supply (ft-get-supply gasbit-token)))
    (begin
      (asserts! (is-authorized-minter tx-sender) ERR_NOT_AUTHORIZED)
      (asserts! (> amount u0) ERR_INVALID_AMOUNT)
      (asserts! (<= (+ current-supply amount) MAX_SUPPLY) ERR_INVALID_AMOUNT)
      (match (ft-mint? gasbit-token amount recipient)
        success (begin
                  (var-set total-supply (+ current-supply amount))
                  (set-balance recipient (+ (ft-get-balance gasbit-token recipient) amount))
                  (print { action: "mint", recipient: recipient, amount: amount })
                  (ok true))
        error ERR_MINT_FAILED))))

;; Burn tokens (only token holder can burn their own tokens)
(define-public (burn (amount uint))
  (let
    ((current-supply (ft-get-supply gasbit-token))
     (current-balance (ft-get-balance gasbit-token tx-sender)))
    (begin
      (asserts! (> amount u0) ERR_INVALID_AMOUNT)
      (asserts! (>= current-balance amount) ERR_INSUFFICIENT_BALANCE)
      (match (ft-burn? gasbit-token amount tx-sender)
        success (begin
                  (var-set total-supply (- current-supply amount))
                  (set-balance tx-sender (- current-balance amount))
                  (print { action: "burn", account: tx-sender, amount: amount })
                  (ok true))
        error ERR_BURN_FAILED))))

;; Approve spender to use tokens on behalf of owner
(define-public (approve (spender principal) (amount uint))
  (begin
    (asserts! (not (is-eq tx-sender spender)) ERR_INVALID_AMOUNT)
    (map-set allowances { spender: spender, owner: tx-sender } amount)
    (print { action: "approve", owner: tx-sender, spender: spender, amount: amount })
    (ok true)))

;; Transfer tokens from one account to another using allowance
(define-public (transfer-from (owner principal) (recipient principal) (amount uint))
  (let
    ((current-allowance (default-to u0 (map-get? allowances { spender: tx-sender, owner: owner }))))
    (begin
      (asserts! (>= current-allowance amount) ERR_NOT_AUTHORIZED)
      (asserts! (validate-transfer amount owner recipient) ERR_INVALID_AMOUNT)
      (match (ft-transfer? gasbit-token amount owner recipient)
        success (begin
                  (map-set allowances { spender: tx-sender, owner: owner } (- current-allowance amount))
                  (unwrap! (update-balances owner recipient amount) ERR_TRANSFER_FAILED)
                  (print { action: "transfer-from", owner: owner, recipient: recipient, spender: tx-sender, amount: amount })
                  (ok true))
        error ERR_TRANSFER_FAILED))))

;; Administrative functions

;; Add authorized minter (only contract owner)
(define-public (add-minter (minter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set authorized-minters minter true)
    (print { action: "add-minter", minter: minter })
    (ok true)))

;; Remove authorized minter (only contract owner)
(define-public (remove-minter (minter principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-delete authorized-minters minter)
    (print { action: "remove-minter", minter: minter })
    (ok true)))

;; Set token URI (only contract owner)
(define-public (set-token-uri (uri (string-utf8 256)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set token-uri (some uri))
    (print { action: "set-token-uri", uri: uri })
    (ok true)))

;; Initialize contract by adding contract owner as authorized minter
(begin
  (map-set authorized-minters CONTRACT_OWNER true)
  (print { action: "initialize", owner: CONTRACT_OWNER }))


