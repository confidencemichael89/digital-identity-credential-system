;; Identity Verification Oracle Contract
;; Facilitates secure credential verification requests between users and third parties,
;; managing consent protocols and providing real-time validation services for
;; employers and institutions.

;; Constants and Error Codes
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u400))
(define-constant ERR_REQUEST_NOT_FOUND (err u401))
(define-constant ERR_REQUEST_EXISTS (err u402))
(define-constant ERR_REQUEST_EXPIRED (err u403))
(define-constant ERR_INVALID_STATUS (err u404))
(define-constant ERR_CONSENT_DENIED (err u405))
(define-constant ERR_VERIFICATION_FAILED (err u406))
(define-constant ERR_INVALID_VERIFIER (err u407))
(define-constant ERR_PROOF_GENERATION_FAILED (err u408))
(define-constant ERR_INSUFFICIENT_PERMISSIONS (err u409))

;; Request Status Types
(define-constant STATUS_PENDING u1)
(define-constant STATUS_APPROVED u2)
(define-constant STATUS_DENIED u3)
(define-constant STATUS_COMPLETED u4)
(define-constant STATUS_EXPIRED u5)
(define-constant STATUS_CANCELLED u6)

;; Verification Types
(define-constant VERIFY_EDUCATION u1)
(define-constant VERIFY_EMPLOYMENT u2)
(define-constant VERIFY_PROFESSIONAL u3)
(define-constant VERIFY_IDENTITY u4)
(define-constant VERIFY_COMPREHENSIVE u5)

;; Privacy Levels
(define-constant PRIVACY_PUBLIC u1)
(define-constant PRIVACY_SELECTIVE u2)
(define-constant PRIVACY_ZERO_KNOWLEDGE u3)
(define-constant PRIVACY_ANONYMOUS u4)

;; Data Maps

;; Verification request management
(define-map verification-requests
  { request-id: (string-ascii 64) }
  {
    user-id: (string-ascii 64),
    verifier: principal,
    verification-type: uint,
    requested-credentials: (list 10 (string-ascii 64)),
    requested-fields: (list 20 (string-ascii 32)),
    purpose: (string-ascii 256),
    privacy-level: uint,
    expiration-date: uint,
    status: uint,
    created-at: uint,
    updated-at: uint,
    user-response-deadline: uint,
    metadata: (string-ascii 512)
  }
)

;; User consent and approval records
(define-map consent-records
  { request-id: (string-ascii 64) }
  {
    user-approval: bool,
    approved-credentials: (list 10 (string-ascii 64)),
    approved-fields: (list 20 (string-ascii 32)),
    consent-timestamp: uint,
    consent-signature: (string-ascii 128),
    privacy-preferences: (string-ascii 256),
    sharing-limitations: (string-ascii 256),
    revocable: bool
  }
)

;; Verification proofs and results
(define-map verification-proofs
  { request-id: (string-ascii 64) }
  {
    proof-hash: (string-ascii 128),
    proof-method: (string-ascii 64),
    verification-result: bool,
    verified-fields: (list 20 {
      field-name: (string-ascii 32),
      field-value-hash: (string-ascii 64),
      is-verified: bool
    }),
    trust-score: uint,
    generated-at: uint,
    valid-until: uint,
    verifier-signature: (string-ascii 128)
  }
)

;; Authorized verifiers registry
(define-map authorized-verifiers
  { verifier: principal }
  {
    organization-name: (string-ascii 128),
    verifier-type: (string-ascii 64),
    registration-number: (string-ascii 64),
    verification-capabilities: (list 10 uint),
    is-active: bool,
    trust-score: uint,
    total-verifications: uint,
    successful-verifications: uint,
    registration-date: uint,
    last-activity: uint
  }
)

;; Verification history and audit trail
(define-map verification-history
  { user-id: (string-ascii 64), history-id: uint }
  {
    request-id: (string-ascii 64),
    verifier: principal,
    verification-type: uint,
    timestamp: uint,
    result: bool,
    fields-shared: (list 10 (string-ascii 32)),
    purpose: (string-ascii 128),
    privacy-level: uint
  }
)

;; Zero-knowledge proof templates
(define-map zk-proof-templates
  { template-id: (string-ascii 32) }
  {
    template-name: (string-ascii 128),
    proof-type: (string-ascii 64),
    required-fields: (list 15 (string-ascii 32)),
    privacy-level: uint,
    verification-method: (string-ascii 64),
    is-active: bool,
    created-by: principal,
    usage-count: uint
  }
)

;; Counter variables
(define-data-var next-history-id uint u1)
(define-data-var next-template-id uint u1)
(define-data-var total-requests uint u0)
(define-data-var total-verifications uint u0)
(define-data-var total-proofs-generated uint u0)

;; Administrative Functions

;; Register authorized verifier
(define-public (register-verifier
  (verifier principal)
  (organization-name (string-ascii 128))
  (verifier-type (string-ascii 64))
  (registration-number (string-ascii 64))
  (verification-capabilities (list 10 uint))
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    
    (map-set authorized-verifiers
      { verifier: verifier }
      {
        organization-name: organization-name,
        verifier-type: verifier-type,
        registration-number: registration-number,
        verification-capabilities: verification-capabilities,
        is-active: true,
        trust-score: u100,
        total-verifications: u0,
        successful-verifications: u0,
        registration-date: block-height,
        last-activity: block-height
      }
    )
    
    (ok verifier)
  )
)

;; Check if verifier is authorized
(define-read-only (is-authorized-verifier (verifier principal))
  (match (map-get? authorized-verifiers { verifier: verifier })
    verifier-info (get is-active verifier-info)
    false
  )
)

;; Core Verification Request Functions

;; Submit verification request
(define-public (request-verification
  (request-id (string-ascii 64))
  (user-id (string-ascii 64))
  (verification-type uint)
  (requested-credentials (list 10 (string-ascii 64)))
  (requested-fields (list 20 (string-ascii 32)))
  (purpose (string-ascii 256))
  (privacy-level uint)
  (user-response-deadline uint)
  (metadata (string-ascii 512))
)
  (let (
    (current-time block-height)
    (verifier-info (unwrap! (map-get? authorized-verifiers { verifier: tx-sender }) ERR_INVALID_VERIFIER))
  )
    ;; Ensure request doesn't already exist
    (asserts! (is-none (map-get? verification-requests { request-id: request-id })) ERR_REQUEST_EXISTS)
    
    ;; Verify verifier is authorized and active
    (asserts! (get is-active verifier-info) ERR_INVALID_VERIFIER)
    
    ;; Validate verification type
    (asserts! (and (>= verification-type VERIFY_EDUCATION) 
                   (<= verification-type VERIFY_COMPREHENSIVE)) ERR_INVALID_STATUS)
    
    ;; Create verification request
    (map-set verification-requests
      { request-id: request-id }
      {
        user-id: user-id,
        verifier: tx-sender,
        verification-type: verification-type,
        requested-credentials: requested-credentials,
        requested-fields: requested-fields,
        purpose: purpose,
        privacy-level: privacy-level,
        expiration-date: (+ current-time u1440), ;; 24 hours default
        status: STATUS_PENDING,
        created-at: current-time,
        updated-at: current-time,
        user-response-deadline: user-response-deadline,
        metadata: metadata
      }
    )
    
    ;; Update global counter
    (var-set total-requests (+ (var-get total-requests) u1))
    
    (ok request-id)
  )
)

;; User approves or denies verification request
(define-public (approve-verification-request
  (request-id (string-ascii 64))
  (user-approval bool)
  (approved-credentials (list 10 (string-ascii 64)))
  (approved-fields (list 20 (string-ascii 32)))
  (consent-signature (string-ascii 128))
  (privacy-preferences (string-ascii 256))
  (sharing-limitations (string-ascii 256))
)
  (let (
    (request (unwrap! (map-get? verification-requests { request-id: request-id }) ERR_REQUEST_NOT_FOUND))
    (current-time block-height)
  )
    ;; Verify request is still valid and pending
    (asserts! (is-eq (get status request) STATUS_PENDING) ERR_INVALID_STATUS)
    (asserts! (>= (get user-response-deadline request) current-time) ERR_REQUEST_EXPIRED)
    
    ;; Record user consent
    (map-set consent-records
      { request-id: request-id }
      {
        user-approval: user-approval,
        approved-credentials: approved-credentials,
        approved-fields: approved-fields,
        consent-timestamp: current-time,
        consent-signature: consent-signature,
        privacy-preferences: privacy-preferences,
        sharing-limitations: sharing-limitations,
        revocable: true
      }
    )
    
    ;; Update request status
    (map-set verification-requests
      { request-id: request-id }
      (merge request {
        status: (if user-approval STATUS_APPROVED STATUS_DENIED),
        updated-at: current-time
      })
    )
    
    (ok user-approval)
  )
)

;; Generate verification proof
(define-public (create-verification-proof
  (request-id (string-ascii 64))
  (proof-hash (string-ascii 128))
  (proof-method (string-ascii 64))
  (verified-fields (list 20 {
    field-name: (string-ascii 32),
    field-value-hash: (string-ascii 64),
    is-verified: bool
  }))
  (trust-score uint)
  (valid-until uint)
  (verifier-signature (string-ascii 128))
)
  (let (
    (request (unwrap! (map-get? verification-requests { request-id: request-id }) ERR_REQUEST_NOT_FOUND))
    (consent (unwrap! (map-get? consent-records { request-id: request-id }) ERR_CONSENT_DENIED))
    (current-time block-height)
  )
    ;; Verify request is approved and verifier is authorized
    (asserts! (is-eq (get status request) STATUS_APPROVED) ERR_INVALID_STATUS)
    (asserts! (is-eq tx-sender (get verifier request)) ERR_NOT_AUTHORIZED)
    (asserts! (get user-approval consent) ERR_CONSENT_DENIED)
    
    ;; Create verification proof
    (map-set verification-proofs
      { request-id: request-id }
      {
        proof-hash: proof-hash,
        proof-method: proof-method,
        verification-result: true,
        verified-fields: verified-fields,
        trust-score: trust-score,
        generated-at: current-time,
        valid-until: valid-until,
        verifier-signature: verifier-signature
      }
    )
    
    ;; Update request status to completed
    (map-set verification-requests
      { request-id: request-id }
      (merge request {
        status: STATUS_COMPLETED,
        updated-at: current-time
      })
    )
    
    ;; Record verification in history
    (let (
      (history-id (var-get next-history-id))
      (user-id (get user-id request))
    )
      (map-set verification-history
        { user-id: user-id, history-id: history-id }
        {
          request-id: request-id,
          verifier: tx-sender,
          verification-type: (get verification-type request),
          timestamp: current-time,
          result: true,
          fields-shared: (get approved-fields consent),
          purpose: (get purpose request),
          privacy-level: (get privacy-level request)
        }
      )
      
      ;; Update counters
      (var-set next-history-id (+ history-id u1))
    )
    
    ;; Update verifier statistics
    (match (map-get? authorized-verifiers { verifier: tx-sender })
      verifier-info (map-set authorized-verifiers
        { verifier: tx-sender }
        (merge verifier-info {
          total-verifications: (+ (get total-verifications verifier-info) u1),
          successful-verifications: (+ (get successful-verifications verifier-info) u1),
          last-activity: current-time
        })
      )
      true ;; Skip if verifier not found
    )
    
    ;; Update global counters
    (var-set total-verifications (+ (var-get total-verifications) u1))
    (var-set total-proofs-generated (+ (var-get total-proofs-generated) u1))
    
    (ok request-id)
  )
)

;; Validate existing verification proof
(define-public (validate-verification-proof
  (request-id (string-ascii 64))
  (proof-hash (string-ascii 128))
)
  (let (
    (proof (unwrap! (map-get? verification-proofs { request-id: request-id }) ERR_REQUEST_NOT_FOUND))
    (current-time block-height)
  )
    ;; Verify proof hash matches and is still valid
    (asserts! (is-eq (get proof-hash proof) proof-hash) ERR_VERIFICATION_FAILED)
    (asserts! (>= (get valid-until proof) current-time) ERR_REQUEST_EXPIRED)
    
    (ok {
      verified: true,
      trust-score: (get trust-score proof),
      generated-at: (get generated-at proof),
      valid-until: (get valid-until proof),
      verification-result: (get verification-result proof)
    })
  )
)

;; Cancel verification request
(define-public (cancel-verification-request (request-id (string-ascii 64)))
  (let (
    (request (unwrap! (map-get? verification-requests { request-id: request-id }) ERR_REQUEST_NOT_FOUND))
    (current-time block-height)
  )
    ;; Verify request can be cancelled (pending status)
    (asserts! (is-eq (get status request) STATUS_PENDING) ERR_INVALID_STATUS)
    
    ;; Verify authority to cancel (user or verifier)
    (asserts! (or (is-eq tx-sender (get verifier request))
                  ;; Note: In a real implementation, we'd verify the user identity
                  (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
    
    ;; Update request status
    (map-set verification-requests
      { request-id: request-id }
      (merge request {
        status: STATUS_CANCELLED,
        updated-at: current-time
      })
    )
    
    (ok request-id)
  )
)

;; Read-only Functions

;; Get verification request details
(define-read-only (get-verification-request (request-id (string-ascii 64)))
  (map-get? verification-requests { request-id: request-id })
)

;; Get consent record
(define-read-only (get-consent-record (request-id (string-ascii 64)))
  (map-get? consent-records { request-id: request-id })
)

;; Get verification proof
(define-read-only (get-verification-proof (request-id (string-ascii 64)))
  (map-get? verification-proofs { request-id: request-id })
)

;; Get verifier information
(define-read-only (get-verifier-info (verifier principal))
  (map-get? authorized-verifiers { verifier: verifier })
)

;; Get verification history entry
(define-read-only (get-verification-history (user-id (string-ascii 64)) (history-id uint))
  (map-get? verification-history { user-id: user-id, history-id: history-id })
)

;; Check request status
(define-read-only (get-request-status (request-id (string-ascii 64)))
  (match (map-get? verification-requests { request-id: request-id })
    request (ok (get status request))
    ERR_REQUEST_NOT_FOUND
  )
)

;; Get verification request summary
(define-read-only (get-request-summary (request-id (string-ascii 64)))
  (match (map-get? verification-requests { request-id: request-id })
    request (ok {
      verifier: (get verifier request),
      verification-type: (get verification-type request),
      status: (get status request),
      created-at: (get created-at request),
      updated-at: (get updated-at request),
      privacy-level: (get privacy-level request)
    })
    ERR_REQUEST_NOT_FOUND
  )
)

;; Get system statistics
(define-read-only (get-oracle-stats)
  (ok {
    total-requests: (var-get total-requests),
    total-verifications: (var-get total-verifications),
    total-proofs-generated: (var-get total-proofs-generated),
    next-history-id: (var-get next-history-id)
  })
)
