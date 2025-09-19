;; AutoPortfolio - Decentralized Index Fund Contract
;; Allows users to invest in diversified portfolios with automated rebalancing
;; Fund managers can create portfolios with weighted asset allocations

;; Error constants
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_INSUFFICIENT_BALANCE (err u101))
(define-constant ERR_PORTFOLIO_NOT_FOUND (err u102))
(define-constant ERR_INVALID_ALLOCATION (err u103))
(define-constant ERR_MIN_INVESTMENT_NOT_MET (err u104))
(define-constant ERR_PORTFOLIO_LOCKED (err u105))
(define-constant ERR_INVALID_WEIGHT (err u106))

;; Contract constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant MIN_INVESTMENT u1000000) ;; 1 STX minimum
(define-constant MANAGEMENT_FEE_BASIS_POINTS u200) ;; 2% annual fee

;; Data structures
(define-map portfolios
  { portfolio-id: uint }
  {
    manager: principal,
    name: (string-ascii 64),
    total-value: uint,
    share-token-supply: uint,
    management-fee: uint,
    is-active: bool,
    created-block: uint
  }
)

(define-map asset-allocations
  { portfolio-id: uint, asset-symbol: (string-ascii 12) }
  { 
    target-weight: uint, ;; basis points (10000 = 100%)
    current-balance: uint 
  }
)

(define-map user-positions
  { user: principal, portfolio-id: uint }
  { 
    share-tokens: uint,
    last-fee-payment: uint
  }
)

(define-map portfolio-assets
  { portfolio-id: uint }
  { asset-list: (list 10 (string-ascii 12)) }
)

;; Global counters
(define-data-var next-portfolio-id uint u1)

;; Read-only functions
(define-read-only (get-portfolio-info (portfolio-id uint))
  (map-get? portfolios { portfolio-id: portfolio-id })
)

(define-read-only (get-user-position (user principal) (portfolio-id uint))
  (map-get? user-positions { user: user, portfolio-id: portfolio-id })
)

(define-read-only (get-asset-allocation (portfolio-id uint) (asset (string-ascii 12)))
  (map-get? asset-allocations { portfolio-id: portfolio-id, asset-symbol: asset })
)

(define-read-only (calculate-share-value (portfolio-id uint))
  (let
    (
      (portfolio (unwrap! (get-portfolio-info portfolio-id) u0))
      (total-value (get total-value portfolio))
      (share-supply (get share-token-supply portfolio))
    )
    (if (> share-supply u0)
      (/ total-value share-supply)
      u0
    )
  )
)

;; Portfolio creation
(define-public (create-portfolio 
  (name (string-ascii 64))
  (assets (list 10 (string-ascii 12)))
  (weights (list 10 uint)))
  (let
    (
      (portfolio-id (var-get next-portfolio-id))
      (total-weight (fold + weights u0))
    )
    ;; Validate weights sum to 10000 basis points (100%)
    (asserts! (is-eq total-weight u10000) ERR_INVALID_WEIGHT)
    
    ;; Create portfolio
    (map-set portfolios
      { portfolio-id: portfolio-id }
      {
        manager: tx-sender,
        name: name,
        total-value: u0,
        share-token-supply: u0,
        management-fee: MANAGEMENT_FEE_BASIS_POINTS,
        is-active: true,
        created-block: block-height
      }
    )
    
    ;; Store asset list
    (map-set portfolio-assets
      { portfolio-id: portfolio-id }
      { asset-list: assets }
    )
    
    ;; Set asset allocations
    (try! (set-asset-weights portfolio-id assets weights))
    
    ;; Increment counter
    (var-set next-portfolio-id (+ portfolio-id u1))
    
    (ok portfolio-id)
  )
)

;; Helper function to set asset weights
(define-private (set-asset-weights 
  (portfolio-id uint) 
  (assets (list 10 (string-ascii 12))) 
  (weights (list 10 uint)))
  (let
    (
      (weight-tuples (map make-weight-tuple assets weights))
    )
    (fold set-weight-fold weight-tuples (ok portfolio-id))
  )
)

(define-private (make-weight-tuple (asset (string-ascii 12)) (weight uint))
  { asset: asset, weight: weight }
)

(define-private (set-weight-fold 
  (weight-data { asset: (string-ascii 12), weight: uint }) 
  (portfolio-result (response uint uint)))
  (match portfolio-result
    portfolio-id (begin
      (map-set asset-allocations
        { portfolio-id: portfolio-id, asset-symbol: (get asset weight-data) }
        { 
          target-weight: (get weight weight-data),
          current-balance: u0
        }
      )
      (ok portfolio-id)
    )
    err-val (err err-val)
  )
)

;; Investment function
(define-public (invest (portfolio-id uint) (amount uint))
  (let
    (
      (portfolio (unwrap! (get-portfolio-info portfolio-id) ERR_PORTFOLIO_NOT_FOUND))
      (current-share-value (calculate-share-value portfolio-id))
      (shares-to-mint (if (> current-share-value u0)
                        (/ amount current-share-value)
                        amount))
      (current-position (get-user-position tx-sender portfolio-id))
    )
    ;; Validate portfolio is active
    (asserts! (get is-active portfolio) ERR_PORTFOLIO_LOCKED)
    
    ;; Validate minimum investment
    (asserts! (>= amount MIN_INVESTMENT) ERR_MIN_INVESTMENT_NOT_MET)
    
    ;; Transfer STX to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update portfolio total value
    (map-set portfolios
      { portfolio-id: portfolio-id }
      (merge portfolio {
        total-value: (+ (get total-value portfolio) amount),
        share-token-supply: (+ (get share-token-supply portfolio) shares-to-mint)
      })
    )
    
    ;; Update user position
    (map-set user-positions
      { user: tx-sender, portfolio-id: portfolio-id }
      {
        share-tokens: (+ (default-to u0 (get share-tokens current-position)) shares-to-mint),
        last-fee-payment: block-height
      }
    )
    
    (ok shares-to-mint)
  )
)

;; Withdrawal function
(define-public (withdraw (portfolio-id uint) (share-amount uint))
  (let
    (
      (portfolio (unwrap! (get-portfolio-info portfolio-id) ERR_PORTFOLIO_NOT_FOUND))
      (user-position (unwrap! (get-user-position tx-sender portfolio-id) ERR_INSUFFICIENT_BALANCE))
      (share-value (calculate-share-value portfolio-id))
      (withdrawal-amount (* share-amount share-value))
    )
    ;; Validate user has enough shares
    (asserts! (>= (get share-tokens user-position) share-amount) ERR_INSUFFICIENT_BALANCE)
    
    ;; Update user position
    (map-set user-positions
      { user: tx-sender, portfolio-id: portfolio-id }
      (merge user-position {
        share-tokens: (- (get share-tokens user-position) share-amount)
      })
    )
    
    ;; Update portfolio
    (map-set portfolios
      { portfolio-id: portfolio-id }
      (merge portfolio {
        total-value: (- (get total-value portfolio) withdrawal-amount),
        share-token-supply: (- (get share-token-supply portfolio) share-amount)
      })
    )
    
    ;; Transfer STX to user
    (try! (as-contract (stx-transfer? withdrawal-amount tx-sender tx-sender)))
    
    (ok withdrawal-amount)
  )
)

;; Management functions
(define-public (rebalance-portfolio (portfolio-id uint))
  (let
    (
      (portfolio (unwrap! (get-portfolio-info portfolio-id) ERR_PORTFOLIO_NOT_FOUND))
    )
    ;; Only portfolio manager can rebalance
    (asserts! (is-eq tx-sender (get manager portfolio)) ERR_NOT_AUTHORIZED)
    (asserts! (get is-active portfolio) ERR_PORTFOLIO_LOCKED)
    
    ;; Rebalancing logic would go here
    ;; For demo purposes, just update the timestamp
    (ok true)
  )
)

(define-public (collect-management-fee (portfolio-id uint))
  (let
    (
      (portfolio (unwrap! (get-portfolio-info portfolio-id) ERR_PORTFOLIO_NOT_FOUND))
      (blocks-since-creation (- block-height (get created-block portfolio)))
      (annual-fee-rate (get management-fee portfolio))
      (fee-amount (/ (* (get total-value portfolio) annual-fee-rate blocks-since-creation) u5256000)) ;; Approx blocks per year
    )
    ;; Only portfolio manager can collect fees
    (asserts! (is-eq tx-sender (get manager portfolio)) ERR_NOT_AUTHORIZED)
    
    ;; Transfer fee to manager
    (try! (as-contract (stx-transfer? fee-amount tx-sender (get manager portfolio))))
    
    ;; Update portfolio value after fee deduction
    (map-set portfolios
      { portfolio-id: portfolio-id }
      (merge portfolio {
        total-value: (- (get total-value portfolio) fee-amount)
      })
    )
    
    (ok fee-amount)
  )
)