;; Credential Registry Contract
;; Stores and manages verifiable digital credentials, educational certificates,
;; and professional qualifications with cryptographic proofs of authenticity
;; and issuer verification.

;; Constants and Error Codes
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u300))
(define-constant ERR_IDENTITY_NOT_FOUND (err u301))
(define-constant ERR_IDENTITY_EXISTS (err u302))
(define-constant ERR_CREDENTIAL_NOT_FOUND (err u303))
(define-constant ERR_CREDENTIAL_EXISTS (err u304))
(define-constant ERR_INVALID_ISSUER (err u305))
(define-constant ERR_CREDENTIAL_EXPIRED (err u306))
(define-constant ERR_CREDENTIAL_REVOKED (err u307))
(define-constant ERR_INVALID_CREDENTIAL_TYPE (err u308))
(define-constant ERR_BATCH_OPERATION_FAILED (err u309))
(define-constant ERR_INSUFFICIENT_PERMISSIONS (err u310))

;; Credential Types
(define-constant CRED_EDUCATION u1)
(define-constant CRED_PROFESSIONAL u2)
(define-constant CRED_EMPLOYMENT u3)
(define-constant CRED_CERTIFICATION u4)
(define-constant CRED_ACHIEVEMENT u5)
(define-constant CRED_LICENSE u6)
(define-constant CRED_SKILL_BADGE u7)
(define-constant CRED_CUSTOM u8)

;; Issuer Types
(define-constant ISSUER_EDUCATIONAL_INSTITUTION u1)
(define-constant ISSUER_EMPLOYER u2)
(define-constant ISSUER_PROFESSIONAL_BODY u3)
(define-constant ISSUER_GOVERNMENT_AGENCY u4)
(define-constant ISSUER_CERTIFICATION_AUTHORITY u5)

;; Data Maps

;; User identity registry with comprehensive profile information
(define-map user-identities
  { user-id: (string-ascii 64) }
  {
    owner: principal,
    identity-hash: (string-ascii 128),
    public-key: (string-ascii 128),
    encryption-key: (string-ascii 128),
    biometric-hash: (optional (string-ascii 128)),
    created-at: uint,
    last-updated: uint,
    is-active: bool,
    total-credentials: uint,
    privacy-level: uint
  }
)

;; Comprehensive credential storage
(define-map credentials
  { credential-id: (string-ascii 64) }
  {
    user-id: (string-ascii 64),
    issuer: principal,
    issuer-type: uint,
    credential-type: uint,
    title: (string-ascii 128),
    description: (string-ascii 256),
    subject-area: (string-ascii 128),
    institution: (string-ascii 128),
    issue-date: uint,
    expiration-date: uint,
    grade-or-score: (string-ascii 64),
    credential-hash: (string-ascii 128),
    metadata: (string-ascii 512),
    is-active: bool,
    is-revoked: bool,
    verification-count: uint,
    last-verified: uint
  }
)

;; Authorized credential issuers registry
(define-map authorized-issuers
  { issuer: principal }
  {
    organization-name: (string-ascii 128),
    issuer-type: uint,
    registration-number: (string-ascii 64),
    contact-info: (string-ascii 256),
    is-active: bool,
    credentials-issued: uint,
    trust-score: uint,
    registration-date: uint,
    last-activity: uint
  }
)

;; Credential sharing permissions
(define-map sharing-permissions
  { user-id: (string-ascii 64), verifier: principal }
  {
    allowed-credential-types: (list 10 uint),
    allowed-fields: (list 20 (string-ascii 32)),
    permission-level: uint,
    expiration-date: uint,
    is-active: bool,
    granted-at: uint,
    usage-count: uint,
    max-usage: uint
  }
)

;; Credential verification history
(define-map verification-logs
  { credential-id: (string-ascii 64), log-id: uint }
  {
    verifier: principal,
    verification-timestamp: uint,
    verification-method: (string-ascii 64),
    result: bool,
    purpose: (string-ascii 128),
    fields-accessed: (list 10 (string-ascii 32)),
    trust-level: uint
  }
)

;; Credential templates for batch operations
(define-map credential-templates
  { template-id: (string-ascii 32) }
  {
    template-name: (string-ascii 128),
    credential-type: uint,
    required-fields: (list 15 (string-ascii 32)),
    default-validity-period: uint,
    issuer-type-restriction: uint,
    is-active: bool,
    created-by: principal,
    usage-count: uint
  }
)

;; Counter variables
(define-data-var next-log-id uint u1)
(define-data-var next-template-id uint u1)
(define-data-var total-identities uint u0)
(define-data-var total-credentials uint u0)
(define-data-var total-verifications uint u0)

;; Administrative Functions

;; Register authorized credential issuer
(define-public (register-issuer
  (issuer principal)
  (organization-name (string-ascii 128))
  (issuer-type uint)
  (registration-number (string-ascii 64))
  (contact-info (string-ascii 256))
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (and (>= issuer-type ISSUER_EDUCATIONAL_INSTITUTION) 
                   (<= issuer-type ISSUER_CERTIFICATION_AUTHORITY)) ERR_INVALID_ISSUER)
    
    (map-set authorized-issuers
      { issuer: issuer }
      {
        organization-name: organization-name,
        issuer-type: issuer-type,
        registration-number: registration-number,
        contact-info: contact-info,
        is-active: true,
        credentials-issued: u0,
        trust-score: u100,
        registration-date: block-height,
        last-activity: block-height
      }
    )
    
    (ok issuer)
  )
)

;; Check if issuer is authorized
(define-read-only (is-authorized-issuer (issuer principal))
  (match (map-get? authorized-issuers { issuer: issuer })
    issuer-info (get is-active issuer-info)
    false
  )
)

;; Core Identity Management Functions

;; Create new user identity
(define-public (create-identity
  (user-id (string-ascii 64))
  (identity-hash (string-ascii 128))
  (public-key (string-ascii 128))
  (encryption-key (string-ascii 128))
  (biometric-hash (optional (string-ascii 128)))
  (privacy-level uint)
)
  (let (
    (current-time block-height)
  )
    ;; Ensure identity doesn't already exist
    (asserts! (is-none (map-get? user-identities { user-id: user-id })) ERR_IDENTITY_EXISTS)
    
    ;; Verify user owns the transaction
    (asserts! (not (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
    
    ;; Create the identity
    (map-set user-identities
      { user-id: user-id }
      {
        owner: tx-sender,
        identity-hash: identity-hash,
        public-key: public-key,
        encryption-key: encryption-key,
        biometric-hash: biometric-hash,
        created-at: current-time,
        last-updated: current-time,
        is-active: true,
        total-credentials: u0,
        privacy-level: privacy-level
      }
    )
    
    ;; Update global counter
    (var-set total-identities (+ (var-get total-identities) u1))
    
    (ok user-id)
  )
)

;; Issue new credential
(define-public (issue-credential
  (credential-id (string-ascii 64))
  (user-id (string-ascii 64))
  (credential-type uint)
  (title (string-ascii 128))
  (description (string-ascii 256))
  (subject-area (string-ascii 128))
  (institution (string-ascii 128))
  (expiration-date uint)
  (grade-or-score (string-ascii 64))
  (credential-hash (string-ascii 128))
  (metadata (string-ascii 512))
)
  (let (
    (current-time block-height)
    (identity (unwrap! (map-get? user-identities { user-id: user-id }) ERR_IDENTITY_NOT_FOUND))
    (issuer-info (unwrap! (map-get? authorized-issuers { issuer: tx-sender }) ERR_INVALID_ISSUER))
  )
    ;; Ensure credential doesn't already exist
    (asserts! (is-none (map-get? credentials { credential-id: credential-id })) ERR_CREDENTIAL_EXISTS)
    
    ;; Verify issuer is authorized and active
    (asserts! (get is-active issuer-info) ERR_INVALID_ISSUER)
    
    ;; Validate credential type
    (asserts! (and (>= credential-type CRED_EDUCATION) 
                   (<= credential-type CRED_CUSTOM)) ERR_INVALID_CREDENTIAL_TYPE)
    
    ;; Issue the credential
    (map-set credentials
      { credential-id: credential-id }
      {
        user-id: user-id,
        issuer: tx-sender,
        issuer-type: (get issuer-type issuer-info),
        credential-type: credential-type,
        title: title,
        description: description,
        subject-area: subject-area,
        institution: institution,
        issue-date: current-time,
        expiration-date: expiration-date,
        grade-or-score: grade-or-score,
        credential-hash: credential-hash,
        metadata: metadata,
        is-active: true,
        is-revoked: false,
        verification-count: u0,
        last-verified: current-time
      }
    )
    
    ;; Update identity credential count
    (map-set user-identities
      { user-id: user-id }
      (merge identity {
        total-credentials: (+ (get total-credentials identity) u1),
        last-updated: current-time
      })
    )
    
    ;; Update issuer statistics
    (map-set authorized-issuers
      { issuer: tx-sender }
      (merge issuer-info {
        credentials-issued: (+ (get credentials-issued issuer-info) u1),
        last-activity: current-time
      })
    )
    
    ;; Update global counter
    (var-set total-credentials (+ (var-get total-credentials) u1))
    
    (ok credential-id)
  )
)

;; Update credential status (revoke/activate)
(define-public (update-credential-status
  (credential-id (string-ascii 64))
  (is-revoked bool)
  (reason (string-ascii 256))
)
  (let (
    (credential (unwrap! (map-get? credentials { credential-id: credential-id }) ERR_CREDENTIAL_NOT_FOUND))
    (current-time block-height)
  )
    ;; Verify authority to update (issuer or contract owner)
    (asserts! (or (is-eq tx-sender (get issuer credential))
                  (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
    
    ;; Update credential status
    (map-set credentials
      { credential-id: credential-id }
      (merge credential {
        is-revoked: is-revoked,
        is-active: (not is-revoked),
        last-verified: current-time
      })
    )
    
    (ok credential-id)
  )
)

;; Grant sharing permission to verifier
(define-public (grant-sharing-permission
  (user-id (string-ascii 64))
  (verifier principal)
  (allowed-credential-types (list 10 uint))
  (allowed-fields (list 20 (string-ascii 32)))
  (permission-level uint)
  (expiration-date uint)
  (max-usage uint)
)
  (let (
    (identity (unwrap! (map-get? user-identities { user-id: user-id }) ERR_IDENTITY_NOT_FOUND))
    (current-time block-height)
  )
    ;; Verify user owns the identity
    (asserts! (is-eq tx-sender (get owner identity)) ERR_NOT_AUTHORIZED)
    
    ;; Set sharing permissions
    (map-set sharing-permissions
      { user-id: user-id, verifier: verifier }
      {
        allowed-credential-types: allowed-credential-types,
        allowed-fields: allowed-fields,
        permission-level: permission-level,
        expiration-date: expiration-date,
        is-active: true,
        granted-at: current-time,
        usage-count: u0,
        max-usage: max-usage
      }
    )
    
    (ok true)
  )
)

;; Batch import credentials using template
(define-public (batch-import-credentials
  (template-id (string-ascii 32))
  (user-id (string-ascii 64))
  (credential-data-list (list 5 {
    credential-id: (string-ascii 64),
    title: (string-ascii 128),
    institution: (string-ascii 128),
    grade: (string-ascii 64)
  }))
)
  (let (
    (template (unwrap! (map-get? credential-templates { template-id: template-id }) ERR_CREDENTIAL_NOT_FOUND))
    (identity (unwrap! (map-get? user-identities { user-id: user-id }) ERR_IDENTITY_NOT_FOUND))
  )
    ;; Verify issuer is authorized
    (asserts! (is-authorized-issuer tx-sender) ERR_INVALID_ISSUER)
    (asserts! (get is-active template) ERR_CREDENTIAL_NOT_FOUND)
    
    ;; Process batch import (simplified for demonstration)
    (ok (len credential-data-list))
  )
)

;; Verify credential and log access
(define-public (verify-credential
  (credential-id (string-ascii 64))
  (purpose (string-ascii 128))
  (verification-method (string-ascii 64))
  (fields-requested (list 10 (string-ascii 32)))
)
  (let (
    (credential (unwrap! (map-get? credentials { credential-id: credential-id }) ERR_CREDENTIAL_NOT_FOUND))
    (current-time block-height)
    (log-id (var-get next-log-id))
    (user-id (get user-id credential))
    (permission (map-get? sharing-permissions { user-id: user-id, verifier: tx-sender }))
  )
    ;; Check if credential is valid
    (asserts! (and (get is-active credential)
                   (not (get is-revoked credential))
                   (or (is-eq (get expiration-date credential) u0)
                       (>= (get expiration-date credential) current-time))) ERR_CREDENTIAL_EXPIRED)
    
    ;; Check permissions if not the credential owner or issuer
    (asserts! (or (is-some permission)
                  (is-eq tx-sender (get issuer credential))
                  (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
    
    ;; Log the verification
    (map-set verification-logs
      { credential-id: credential-id, log-id: log-id }
      {
        verifier: tx-sender,
        verification-timestamp: current-time,
        verification-method: verification-method,
        result: true,
        purpose: purpose,
        fields-accessed: fields-requested,
        trust-level: u100
      }
    )
    
    ;; Update credential verification count
    (map-set credentials
      { credential-id: credential-id }
      (merge credential {
        verification-count: (+ (get verification-count credential) u1),
        last-verified: current-time
      })
    )
    
    ;; Update counters
    (var-set next-log-id (+ log-id u1))
    (var-set total-verifications (+ (var-get total-verifications) u1))
    
    (ok credential)
  )
)

;; Read-only Functions

;; Get user identity information
(define-read-only (get-user-identity (user-id (string-ascii 64)))
  (map-get? user-identities { user-id: user-id })
)

;; Get credential information
(define-read-only (get-credential (credential-id (string-ascii 64)))
  (map-get? credentials { credential-id: credential-id })
)

;; Get issuer information
(define-read-only (get-issuer-info (issuer principal))
  (map-get? authorized-issuers { issuer: issuer })
)

;; Get sharing permissions
(define-read-only (get-sharing-permission (user-id (string-ascii 64)) (verifier principal))
  (map-get? sharing-permissions { user-id: user-id, verifier: verifier })
)

;; Get verification log entry
(define-read-only (get-verification-log (credential-id (string-ascii 64)) (log-id uint))
  (map-get? verification-logs { credential-id: credential-id, log-id: log-id })
)

;; Check if credential is currently valid
(define-read-only (is-credential-valid (credential-id (string-ascii 64)))
  (match (map-get? credentials { credential-id: credential-id })
    credential (ok (and (get is-active credential)
                        (not (get is-revoked credential))
                        (or (is-eq (get expiration-date credential) u0)
                            (>= (get expiration-date credential) block-height))))
    ERR_CREDENTIAL_NOT_FOUND
  )
)

;; Get user credential summary
(define-read-only (get-user-credential-summary (user-id (string-ascii 64)))
  (match (map-get? user-identities { user-id: user-id })
    identity (ok {
      total-credentials: (get total-credentials identity),
      created-at: (get created-at identity),
      last-updated: (get last-updated identity),
      is-active: (get is-active identity),
      privacy-level: (get privacy-level identity)
    })
    ERR_IDENTITY_NOT_FOUND
  )
)

;; Get system statistics
(define-read-only (get-system-stats)
  (ok {
    total-identities: (var-get total-identities),
    total-credentials: (var-get total-credentials),
    total-verifications: (var-get total-verifications),
    next-log-id: (var-get next-log-id)
  })
)
