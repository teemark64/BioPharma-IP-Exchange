;; BioPharma IP Exchange - Test Suite

;; Test Constants
(define-constant deployer tx-sender)
(define-constant wallet-1 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
(define-constant wallet-2 'ST1SJ3DTE5DN7X54YDH5D64R3BCB6A2AG2ZQ8YPD5)
(define-constant wallet-3 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG)

;; Test 1: Register IP Asset
(define-public (test-register-ip-asset)
  (let
    (
      (result (contract-call? .biopharma-ip-exchange register-ip-asset
        "Novel Cancer Treatment Patent"
        "A breakthrough immunotherapy approach for treating melanoma using CRISPR-modified T-cells"
        "patent"
        "oncology"
        "ipfs://QmXyz123..."
        u500 ;; 5% royalty
      ))
    )
    (print { test: "test-register-ip-asset", result: result })
    result
  )
)

;; Test 2: Submit for Verification
(define-public (test-submit-for-verification)
  (let
    (
      (result (contract-call? .biopharma-ip-exchange submit-for-verification u1))
    )
    (print { test: "test-submit-for-verification", result: result })
    result
  )
)

;; Test 3: Add Authorized Verifier (as contract owner)
(define-public (test-add-verifier)
  (let
    (
      (result (contract-call? .biopharma-ip-exchange add-verifier
        wallet-2
        "Oncology & Biotechnology"
      ))
    )
    (print { test: "test-add-verifier", result: result })
    result
  )
)

;; Test 4: Get IP Asset Details
(define-public (test-get-ip-asset)
  (let
    (
      (result (contract-call? .biopharma-ip-exchange get-ip-asset u1))
    )
    (print { test: "test-get-ip-asset", result: result })
    (ok result)
  )
)

;; Test 5: Update User Profile
(define-public (test-update-profile)
  (let
    (
      (result (contract-call? .biopharma-ip-exchange update-user-profile
        "Dr. Jane Smith"
        "BioTech Innovations Inc."
      ))
    )
    (print { test: "test-update-profile", result: result })
    result
  )
)

;; Test 6: Calculate Platform Fee
(define-public (test-calculate-fee)
  (let
    (
      (fee (contract-call? .biopharma-ip-exchange calculate-platform-fee u1000000))
    )
    (print { test: "test-calculate-fee", fee: fee })
    (ok fee)
  )
)

;; Test 7: Check Verifier Authorization
(define-public (test-check-verifier)
  (let
    (
      (is-authorized (contract-call? .biopharma-ip-exchange is-authorized-verifier wallet-2))
    )
    (print { test: "test-check-verifier", is-authorized: is-authorized })
    (ok is-authorized)
  )
)

;; Test 8: List IP for Sale
(define-public (test-list-for-sale)
  (let
    (
      (result (contract-call? .biopharma-ip-exchange list-ip-for-sale
        u1
        u5000000 ;; 5 STX
      ))
    )
    (print { test: "test-list-for-sale", result: result })
    result
  )
)

;; Run all tests
(define-public (run-all-tests)
  (begin
    (try! (test-register-ip-asset))
    (try! (test-submit-for-verification))
    (try! (test-add-verifier))
    (try! (test-get-ip-asset))
    (try! (test-update-profile))
    (try! (test-calculate-fee))
    (try! (test-check-verifier))
    (ok "All tests completed")
  )
)
