(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-MEMBER (err u101))
(define-constant ERR-ALREADY-MEMBER (err u102))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u103))
(define-constant ERR-ALREADY-VOTED (err u104))
(define-constant ERR-VOTING-ENDED (err u105))
(define-constant ERR-VOTING-NOT-ENDED (err u106))
(define-constant ERR-PROPOSAL-EXECUTED (err u107))
(define-constant ERR-INSUFFICIENT-VOTES (err u108))
(define-constant ERR-INVALID-PROPOSAL (err u109))
(define-constant ERR-SELF-DELEGATION (err u110))
(define-constant ERR-INVALID-DELEGATE (err u111))

(define-data-var proposal-counter uint u0)
(define-data-var voting-period uint u144)
(define-data-var quorum-percentage uint u51)

(define-map members
    principal
    bool
)
(define-map member-voting-power
    principal
    uint
)
(define-map proposals
    uint
    {
        proposer: principal,
        title: (string-utf8 100),
        description: (string-utf8 500),
        votes-for: uint,
        votes-against: uint,
        start-block: uint,
        end-block: uint,
        executed: bool,
        target-contract: (optional principal),
        function-name: (optional (string-ascii 64)),
        function-args: (optional (buff 2048)),
    }
)

(define-map votes
    {
        proposal-id: uint,
        voter: principal,
    }
    {
        vote: bool,
        voting-power: uint,
    }
)

(define-map delegations
    principal
    principal
)

(define-public (initialize)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (map-set members CONTRACT-OWNER true)
        (map-set member-voting-power CONTRACT-OWNER u100)
        (ok true)
    )
)

(define-public (add-member
        (member principal)
        (voting-power uint)
    )
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (not (default-to false (map-get? members member)))
            ERR-ALREADY-MEMBER
        )
        (map-set members member true)
        (map-set member-voting-power member voting-power)
        (ok true)
    )
)

(define-public (remove-member (member principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (default-to false (map-get? members member)) ERR-NOT-MEMBER)
        (map-delete members member)
        (map-delete member-voting-power member)
        (ok true)
    )
)

(define-public (create-proposal
        (title (string-utf8 100))
        (description (string-utf8 500))
        (target-contract (optional principal))
        (function-name (optional (string-ascii 64)))
        (function-args (optional (buff 2048)))
    )
    (let (
            (proposal-id (+ (var-get proposal-counter) u1))
            (current-block stacks-block-height)
            (end-block (+ current-block (var-get voting-period)))
        )
        (asserts! (default-to false (map-get? members tx-sender)) ERR-NOT-MEMBER)
        (asserts! (> (len title) u0) ERR-INVALID-PROPOSAL)
        (asserts! (> (len description) u0) ERR-INVALID-PROPOSAL)

        (map-set proposals proposal-id {
            proposer: tx-sender,
            title: title,
            description: description,
            votes-for: u0,
            votes-against: u0,
            start-block: current-block,
            end-block: end-block,
            executed: false,
            target-contract: target-contract,
            function-name: function-name,
            function-args: function-args,
        })

        (var-set proposal-counter proposal-id)
        (ok proposal-id)
    )
)

(define-public (vote
        (proposal-id uint)
        (vote-for bool)
    )
    (let (
            (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
            (voter-power (get-effective-voting-power tx-sender))
            (current-block stacks-block-height)
            (vote-key {
                proposal-id: proposal-id,
                voter: tx-sender,
            })
        )
        (asserts! (default-to false (map-get? members tx-sender)) ERR-NOT-MEMBER)
        (asserts! (is-none (map-get? votes vote-key)) ERR-ALREADY-VOTED)
        (asserts! (<= current-block (get end-block proposal)) ERR-VOTING-ENDED)

        (map-set votes vote-key {
            vote: vote-for,
            voting-power: voter-power,
        })

        (if vote-for
            (map-set proposals proposal-id
                (merge proposal { votes-for: (+ (get votes-for proposal) voter-power) })
            )
            (map-set proposals proposal-id
                (merge proposal { votes-against: (+ (get votes-against proposal) voter-power) })
            )
        )

        (ok true)
    )
)

(define-public (vote-as-delegate
        (proposal-id uint)
        (vote-for bool)
        (delegator principal)
    )
    (let (
            (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
            (delegator-power (default-to u0 (map-get? member-voting-power delegator)))
            (current-block stacks-block-height)
            (vote-key {
                proposal-id: proposal-id,
                voter: delegator,
            })
        )
        (asserts! (default-to false (map-get? members tx-sender)) ERR-NOT-MEMBER)
        (asserts!
            (is-eq (default-to tx-sender (map-get? delegations delegator))
                tx-sender
            )
            ERR-INVALID-DELEGATE
        )
        (asserts! (is-none (map-get? votes vote-key)) ERR-ALREADY-VOTED)
        (asserts! (<= current-block (get end-block proposal)) ERR-VOTING-ENDED)

        (map-set votes vote-key {
            vote: vote-for,
            voting-power: delegator-power,
        })

        (if vote-for
            (map-set proposals proposal-id
                (merge proposal { votes-for: (+ (get votes-for proposal) delegator-power) })
            )
            (map-set proposals proposal-id
                (merge proposal { votes-against: (+ (get votes-against proposal) delegator-power) })
            )
        )

        (ok true)
    )
)

(define-public (execute-proposal (proposal-id uint))
    (let (
            (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
            (current-block stacks-block-height)
            (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
            (total-voting-power (get-total-voting-power))
            (quorum-required (/ (* total-voting-power (var-get quorum-percentage)) u100))
        )
        (asserts! (> current-block (get end-block proposal)) ERR-VOTING-NOT-ENDED)
        (asserts! (not (get executed proposal)) ERR-PROPOSAL-EXECUTED)
        (asserts! (>= total-votes quorum-required) ERR-INSUFFICIENT-VOTES)
        (asserts! (> (get votes-for proposal) (get votes-against proposal))
            ERR-INSUFFICIENT-VOTES
        )

        (map-set proposals proposal-id (merge proposal { executed: true }))

        (ok true)
    )
)

(define-public (set-voting-period (new-period uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (var-set voting-period new-period)
        (ok true)
    )
)

(define-public (set-quorum-percentage (new-percentage uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (<= new-percentage u100) ERR-INVALID-PROPOSAL)
        (var-set quorum-percentage new-percentage)
        (ok true)
    )
)

(define-public (delegate-voting-power (delegate principal))
    (begin
        (asserts! (default-to false (map-get? members tx-sender)) ERR-NOT-MEMBER)
        (asserts! (default-to false (map-get? members delegate))
            ERR-INVALID-DELEGATE
        )
        (asserts! (not (is-eq tx-sender delegate)) ERR-SELF-DELEGATION)
        (map-set delegations tx-sender delegate)
        (ok true)
    )
)

(define-public (revoke-delegation)
    (begin
        (asserts! (default-to false (map-get? members tx-sender)) ERR-NOT-MEMBER)
        (map-delete delegations tx-sender)
        (ok true)
    )
)

(define-read-only (get-proposal (proposal-id uint))
    (map-get? proposals proposal-id)
)

(define-read-only (get-vote
        (proposal-id uint)
        (voter principal)
    )
    (map-get? votes {
        proposal-id: proposal-id,
        voter: voter,
    })
)

(define-read-only (is-member (member principal))
    (default-to false (map-get? members member))
)

(define-read-only (get-member-voting-power (member principal))
    (map-get? member-voting-power member)
)

(define-read-only (get-voting-period)
    (var-get voting-period)
)

(define-read-only (get-quorum-percentage)
    (var-get quorum-percentage)
)

(define-read-only (get-proposal-counter)
    (var-get proposal-counter)
)

(define-read-only (get-proposal-status (proposal-id uint))
    (let (
            (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
            (current-block stacks-block-height)
        )
        (ok {
            proposal-id: proposal-id,
            status: (if (get executed proposal)
                "executed"
                (if (> current-block (get end-block proposal))
                    "ended"
                    "active"
                )
            ),
            votes-for: (get votes-for proposal),
            votes-against: (get votes-against proposal),
            blocks-remaining: (if (> (get end-block proposal) current-block)
                (- (get end-block proposal) current-block)
                u0
            ),
        })
    )
)

(define-private (get-total-voting-power)
    (fold + (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10) u0)
)

(define-read-only (can-vote
        (proposal-id uint)
        (voter principal)
    )
    (let (
            (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
            (current-block stacks-block-height)
            (vote-key {
                proposal-id: proposal-id,
                voter: voter,
            })
        )
        (ok (and
            (default-to false (map-get? members voter))
            (is-none (map-get? votes vote-key))
            (<= current-block (get end-block proposal))
        ))
    )
)

(define-read-only (get-proposal-results (proposal-id uint))
    (let (
            (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
            (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
            (total-voting-power (get-total-voting-power))
        )
        (ok {
            proposal-id: proposal-id,
            votes-for: (get votes-for proposal),
            votes-against: (get votes-against proposal),
            total-votes: total-votes,
            participation-rate: (if (> total-voting-power u0)
                (/ (* total-votes u100) total-voting-power)
                u0
            ),
            passed: (and
                (> (get votes-for proposal) (get votes-against proposal))
                (>= total-votes
                    (/ (* total-voting-power (var-get quorum-percentage)) u100)
                )
            ),
        })
    )
)

(define-read-only (get-delegation (delegator principal))
    (map-get? delegations delegator)
)

(define-read-only (get-effective-voting-power (member principal))
    (default-to u0 (map-get? member-voting-power member))
)
