;; BioPharma IP Exchange Smart Contract
;; A decentralized marketplace for trading pharmaceutical intellectual property rights

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-price (err u104))
(define-constant err-insufficient-funds (err u105))
(define-constant err-not-for-sale (err u106))
(define-constant err-expired (err u107))
(define-constant err-invalid-status (err u108))
(define-constant err-self-purchase (err u109))
(define-constant err-already-verified (err u110))

;; Data Variables
(define-data-var platform-fee-percentage uint u250) ;; 2.5% (250 basis points)
(define-data-var next-ip-id uint u1)
(define-data-var next-license-id uint u1)
(define-data-var total-volume uint u0)

;; IP Status Types
(define-constant status-draft u0)
(define-constant status-pending-verification u1)
(define-constant status-verified u2)
(define-constant status-for-sale u3)
(define-constant status-sold u4)
(define-constant status-licensed u5)
(define-constant status-suspended u6)

;; Data Maps

;; IP Asset Registry
(define-map ip-assets
  { ip-id: uint }
  {
    owner: principal,
    title: (string-ascii 256),
    description: (string-ascii 1024),
    ip-type: (string-ascii 50), ;; patent, trademark, trade-secret, research-data
    category: (string-ascii 50), ;; oncology, cardiology, neurology, etc.
    price: uint,
    status: uint,
    created-at: uint,
    verified-at: uint,
    metadata-uri: (string-ascii 256),
    royalty-percentage: uint ;; for licensing (basis points)
  }
)

;; IP Verification Records
(define-map ip-verifications
  { ip-id: uint }
  {
    verifier: principal,
    verified: bool,
    verification-notes: (string-ascii 512),
    verified-at: uint
  }
)

;; License Agreements
(define-map licenses
  { license-id: uint }
  {
    ip-id: uint,
    licensor: principal,
    licensee: principal,
    license-type: (string-ascii 50), ;; exclusive, non-exclusive, sublicensable
    territory: (string-ascii 100),
    start-time: uint,
    end-time: uint,
    royalty-amount: uint,
    active: bool
  }
)

;; Sales History
(define-map sales-history
  { sale-id: uint }
  {
    ip-id: uint,
    seller: principal,
    buyer: principal,
    price: uint,
    sale-time: uint
  }
)

;; User Profiles
(define-map user-profiles
  { user: principal }
  {
    display-name: (string-ascii 100),
    organization: (string-ascii 200),
    verified-entity: bool,
    reputation-score: uint,
    total-sales: uint,
    total-purchases: uint
  }
)

;; Authorized Verifiers
(define-map authorized-verifiers
  { verifier: principal }
  { authorized: bool, specialization: (string-ascii 100) }
)

;; Escrow for transactions
(define-map escrow-balances
  { buyer: principal, ip-id: uint }
  { amount: uint, locked-at: uint }
)

;; Read-only functions

(define-read-only (get-ip-asset (ip-id uint))
  (map-get? ip-assets { ip-id: ip-id })
)

(define-read-only (get-ip-verification (ip-id uint))
  (map-get? ip-verifications { ip-id: ip-id })
)

(define-read-only (get-license (license-id uint))
  (map-get? licenses { license-id: license-id })
)

(define-read-only (get-user-profile (user principal))
  (map-get? user-profiles { user: user })
)

(define-read-only (get-platform-fee)
  (var-get platform-fee-percentage)
)

(define-read-only (get-total-volume)
  (var-get total-volume)
)

(define-read-only (is-authorized-verifier (verifier principal))
  (default-to false 
    (get authorized (map-get? authorized-verifiers { verifier: verifier }))
  )
)

(define-read-only (calculate-platform-fee (price uint))
  (/ (* price (var-get platform-fee-percentage)) u10000)
)

(define-read-only (get-escrow-balance (buyer principal) (ip-id uint))
  (map-get? escrow-balances { buyer: buyer, ip-id: ip-id })
)

;; Private functions

(define-private (is-ip-owner (ip-id uint) (caller principal))
  (match (map-get? ip-assets { ip-id: ip-id })
    ip-data (is-eq (get owner ip-data) caller)
    false
  )
)

;; Public functions

;; Register new IP asset
(define-public (register-ip-asset 
  (title (string-ascii 256))
  (description (string-ascii 1024))
  (ip-type (string-ascii 50))
  (category (string-ascii 50))
  (metadata-uri (string-ascii 256))
  (royalty-percentage uint)
)
  (let
    (
      (ip-id (var-get next-ip-id))
      (current-time burn-block-height)
    )
    (asserts! (<= royalty-percentage u10000) err-invalid-price)
    
    (map-set ip-assets
      { ip-id: ip-id }
      {
        owner: tx-sender,
        title: title,
        description: description,
        ip-type: ip-type,
        category: category,
        price: u0,
        status: status-draft,
        created-at: current-time,
        verified-at: u0,
        metadata-uri: metadata-uri,
        royalty-percentage: royalty-percentage
      }
    )
    
    ;; Initialize user profile if doesn't exist
    (if (is-none (map-get? user-profiles { user: tx-sender }))
      (map-set user-profiles
        { user: tx-sender }
        {
          display-name: "",
          organization: "",
          verified-entity: false,
          reputation-score: u100,
          total-sales: u0,
          total-purchases: u0
        }
      )
      true
    )
    
    (var-set next-ip-id (+ ip-id u1))
    (ok ip-id)
  )
)

;; Submit IP for verification
(define-public (submit-for-verification (ip-id uint))
  (let
    (
      (ip-data (unwrap! (map-get? ip-assets { ip-id: ip-id }) err-not-found))
    )
    (asserts! (is-eq (get owner ip-data) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status ip-data) status-draft) err-invalid-status)
    
    (map-set ip-assets
      { ip-id: ip-id }
      (merge ip-data { status: status-pending-verification })
    )
    (ok true)
  )
)

;; Verify IP asset (by authorized verifier)
(define-public (verify-ip-asset 
  (ip-id uint)
  (verification-notes (string-ascii 512))
)
  (let
    (
      (ip-data (unwrap! (map-get? ip-assets { ip-id: ip-id }) err-not-found))
      (current-time burn-block-height)
    )
    (asserts! (is-authorized-verifier tx-sender) err-unauthorized)
    (asserts! (is-eq (get status ip-data) status-pending-verification) err-invalid-status)
    
    (map-set ip-verifications
      { ip-id: ip-id }
      {
        verifier: tx-sender,
        verified: true,
        verification-notes: verification-notes,
        verified-at: current-time
      }
    )
    
    (map-set ip-assets
      { ip-id: ip-id }
      (merge ip-data { 
        status: status-verified,
        verified-at: current-time
      })
    )
    (ok true)
  )
)

;; List IP for sale
(define-public (list-ip-for-sale (ip-id uint) (price uint))
  (let
    (
      (ip-data (unwrap! (map-get? ip-assets { ip-id: ip-id }) err-not-found))
    )
    (asserts! (is-eq (get owner ip-data) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status ip-data) status-verified) err-invalid-status)
    (asserts! (> price u0) err-invalid-price)
    
    (map-set ip-assets
      { ip-id: ip-id }
      (merge ip-data { 
        price: price,
        status: status-for-sale
      })
    )
    (ok true)
  )
)

;; Purchase IP asset
(define-public (purchase-ip-asset (ip-id uint))
  (let
    (
      (ip-data (unwrap! (map-get? ip-assets { ip-id: ip-id }) err-not-found))
      (seller (get owner ip-data))
      (price (get price ip-data))
      (platform-fee (calculate-platform-fee price))
      (seller-amount (- price platform-fee))
      (current-time burn-block-height)
      (sale-id (var-get next-ip-id))
    )
    (asserts! (is-eq (get status ip-data) status-for-sale) err-not-for-sale)
    (asserts! (not (is-eq tx-sender seller)) err-self-purchase)
    (asserts! (> price u0) err-invalid-price)
    
    ;; Transfer payment
    (try! (stx-transfer? price tx-sender (as-contract tx-sender)))
    (try! (as-contract (stx-transfer? seller-amount tx-sender seller)))
    (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
    
    ;; Update IP ownership
    (map-set ip-assets
      { ip-id: ip-id }
      (merge ip-data { 
        owner: tx-sender,
        status: status-sold,
        price: u0
      })
    )
    
    ;; Record sale
    (map-set sales-history
      { sale-id: sale-id }
      {
        ip-id: ip-id,
        seller: seller,
        buyer: tx-sender,
        price: price,
        sale-time: current-time
      }
    )
    
    ;; Update user profiles
    (match (map-get? user-profiles { user: seller })
      seller-profile
        (map-set user-profiles
          { user: seller }
          (merge seller-profile { 
            total-sales: (+ (get total-sales seller-profile) u1),
            reputation-score: (+ (get reputation-score seller-profile) u10)
          })
        )
      true
    )
    
    (match (map-get? user-profiles { user: tx-sender })
      buyer-profile
        (map-set user-profiles
          { user: tx-sender }
          (merge buyer-profile { 
            total-purchases: (+ (get total-purchases buyer-profile) u1)
          })
        )
      (map-set user-profiles
        { user: tx-sender }
        {
          display-name: "",
          organization: "",
          verified-entity: false,
          reputation-score: u100,
          total-sales: u0,
          total-purchases: u1
        }
      )
    )
    
    ;; Update total volume
    (var-set total-volume (+ (var-get total-volume) price))
    
    (ok true)
  )
)

;; Create license agreement
(define-public (create-license
  (ip-id uint)
  (licensee principal)
  (license-type (string-ascii 50))
  (territory (string-ascii 100))
  (duration-blocks uint)
  (royalty-amount uint)
)
  (let
    (
      (ip-data (unwrap! (map-get? ip-assets { ip-id: ip-id }) err-not-found))
      (license-id (var-get next-license-id))
      (current-time burn-block-height)
      (end-time (+ current-time duration-blocks))
    )
    (asserts! (is-eq (get owner ip-data) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status ip-data) status-verified) err-invalid-status)
    
    ;; Transfer royalty payment
    (try! (stx-transfer? royalty-amount licensee (as-contract tx-sender)))
    (try! (as-contract (stx-transfer? royalty-amount tx-sender tx-sender)))
    
    (map-set licenses
      { license-id: license-id }
      {
        ip-id: ip-id,
        licensor: tx-sender,
        licensee: licensee,
        license-type: license-type,
        territory: territory,
        start-time: current-time,
        end-time: end-time,
        royalty-amount: royalty-amount,
        active: true
      }
    )
    
    (map-set ip-assets
      { ip-id: ip-id }
      (merge ip-data { status: status-licensed })
    )
    
    (var-set next-license-id (+ license-id u1))
    (ok license-id)
  )
)

;; Revoke license (only by licensor)
(define-public (revoke-license (license-id uint))
  (let
    (
      (license-data (unwrap! (map-get? licenses { license-id: license-id }) err-not-found))
    )
    (asserts! (is-eq (get licensor license-data) tx-sender) err-unauthorized)
    (asserts! (get active license-data) err-invalid-status)
    
    (map-set licenses
      { license-id: license-id }
      (merge license-data { active: false })
    )
    (ok true)
  )
)

;; Update user profile
(define-public (update-user-profile
  (display-name (string-ascii 100))
  (organization (string-ascii 200))
)
  (let
    (
      (current-profile (default-to
        {
          display-name: "",
          organization: "",
          verified-entity: false,
          reputation-score: u100,
          total-sales: u0,
          total-purchases: u0
        }
        (map-get? user-profiles { user: tx-sender })
      ))
    )
    (map-set user-profiles
      { user: tx-sender }
      (merge current-profile {
        display-name: display-name,
        organization: organization
      })
    )
    (ok true)
  )
)

;; Admin functions

;; Add authorized verifier
(define-public (add-verifier (verifier principal) (specialization (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-verifiers
      { verifier: verifier }
      { authorized: true, specialization: specialization }
    )
    (ok true)
  )
)

;; Remove verifier
(define-public (remove-verifier (verifier principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-verifiers
      { verifier: verifier }
      { authorized: false, specialization: "" }
    )
    (ok true)
  )
)

;; Update platform fee
(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-price) ;; Max 10%
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)

;; Suspend IP asset (admin only)
(define-public (suspend-ip-asset (ip-id uint))
  (let
    (
      (ip-data (unwrap! (map-get? ip-assets { ip-id: ip-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set ip-assets
      { ip-id: ip-id }
      (merge ip-data { status: status-suspended })
    )
    (ok true)
  )
)
