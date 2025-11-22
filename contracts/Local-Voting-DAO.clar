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
(define-constant ERR-AMENDMENT-NOT-FOUND (err u112))
(define-constant ERR-ALREADY-VOTED-AMENDMENT (err u113))
(define-constant ERR-INSUFFICIENT-AMENDMENT-VOTES (err u114))
(define-constant ERR-AMENDMENT-ALREADY-APPLIED (err u115))

;; Analytics and reputation error constants
(define-constant ERR-NO-ACTIVITY-DATA (err u1000))
(define-constant ERR-INVALID-REPUTATION (err u1001))
(define-constant ERR-ACTIVITY-NOT-FOUND (err u1002))

(define-data-var proposal-counter uint u0)
(define-data-var amendment-counter uint u0)
(define-data-var amendment-threshold uint u30)
(define-data-var voting-period uint u144)
(define-data-var quorum-percentage uint u51)

;; Analytics data variables
(define-data-var activity-counter uint u0)
(define-data-var analytics-enabled bool true)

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

(define-map amendments
    uint
    {
        proposal-id: uint,
        proposer: principal,
        new-title: (optional (string-utf8 100)),
        new-description: (optional (string-utf8 500)),
        new-target-contract: (optional (optional principal)),
        new-function-name: (optional (optional (string-ascii 64))),
        new-function-args: (optional (optional (buff 2048))),
        support-votes: uint,
        applied: bool,
    }
)

(define-map amendment-votes
    {
        amendment-id: uint,
        voter: principal,
    }
    {
        support: bool,
        voting-power: uint,
    }
)

;; Analytics and reputation system data maps
(define-map member-activity-stats
    principal
    {
        total-votes: uint,
        proposals-created: uint,
        amendments-created: uint,
        delegations-made: uint,
        last-activity-block: uint,
        reputation-score: uint,
    }
)

(define-map activity-history
    {
        member: principal,
        activity-id: uint,
    }
    {
        activity-type: (string-ascii 20),
        block-height: uint,
        proposal-id: (optional uint),
    }
)

(define-map participation-metrics
    principal
    {
        participation-rate: uint,
        engagement-level: (string-ascii 10),
        streak-count: uint,
        last-streak-update: uint,
    }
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
        (unwrap-panic (update-member-activity tx-sender "proposal" (some proposal-id)))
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

        (unwrap-panic (update-member-activity tx-sender "vote" (some proposal-id)))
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

(define-public (set-amendment-threshold (new-threshold uint))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (asserts! (<= new-threshold u100) ERR-INVALID-PROPOSAL)
        (var-set amendment-threshold new-threshold)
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
        (unwrap-panic (update-member-activity tx-sender "delegation" none))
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

(define-public (propose-amendment
        (proposal-id uint)
        (new-title (optional (string-utf8 100)))
        (new-description (optional (string-utf8 500)))
        (new-target-contract (optional (optional principal)))
        (new-function-name (optional (optional (string-ascii 64))))
        (new-function-args (optional (optional (buff 2048))))
    )
    (let (
            (amendment-id (+ (var-get amendment-counter) u1))
            (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
            (current-block stacks-block-height)
        )
        (asserts! (default-to false (map-get? members tx-sender)) ERR-NOT-MEMBER)
        (asserts! (<= current-block (get end-block proposal)) ERR-VOTING-ENDED)
        (asserts! (not (get executed proposal)) ERR-PROPOSAL-EXECUTED)
        (asserts!
            (or
                (is-some new-title)
                (is-some new-description)
                (is-some new-target-contract)
                (is-some new-function-name)
                (is-some new-function-args)
            )
            ERR-INVALID-PROPOSAL
        )

        (map-set amendments amendment-id {
            proposal-id: proposal-id,
            proposer: tx-sender,
            new-title: new-title,
            new-description: new-description,
            new-target-contract: new-target-contract,
            new-function-name: new-function-name,
            new-function-args: new-function-args,
            support-votes: u0,
            applied: false,
        })

        (var-set amendment-counter amendment-id)
        (unwrap-panic (update-member-activity tx-sender "amendment" (some proposal-id)))
        (ok amendment-id)
    )
)

(define-public (vote-on-amendment
        (amendment-id uint)
        (support bool)
    )
    (let (
            (amendment (unwrap! (map-get? amendments amendment-id) ERR-AMENDMENT-NOT-FOUND))
            (proposal (unwrap! (map-get? proposals (get proposal-id amendment))
                ERR-PROPOSAL-NOT-FOUND
            ))
            (voter-power (get-effective-voting-power tx-sender))
            (current-block stacks-block-height)
            (vote-key {
                amendment-id: amendment-id,
                voter: tx-sender,
            })
        )
        (asserts! (default-to false (map-get? members tx-sender)) ERR-NOT-MEMBER)
        (asserts! (is-none (map-get? amendment-votes vote-key))
            ERR-ALREADY-VOTED-AMENDMENT
        )
        (asserts! (<= current-block (get end-block proposal)) ERR-VOTING-ENDED)
        (asserts! (not (get applied amendment)) ERR-AMENDMENT-ALREADY-APPLIED)

        (map-set amendment-votes vote-key {
            support: support,
            voting-power: voter-power,
        })

        (if support
            (begin
                (map-set amendments amendment-id
                    (merge amendment { support-votes: (+ (get support-votes amendment) voter-power) })
                )
                (ok true)
            )
            (ok true)
        )
    )
)

(define-public (apply-amendment (amendment-id uint))
    (let (
            (amendment (unwrap! (map-get? amendments amendment-id) ERR-AMENDMENT-NOT-FOUND))
            (proposal (unwrap! (map-get? proposals (get proposal-id amendment))
                ERR-PROPOSAL-NOT-FOUND
            ))
            (total-voting-power (get-total-voting-power))
            (threshold-required (/ (* total-voting-power (var-get amendment-threshold)) u100))
            (current-block stacks-block-height)
        )
        (asserts! (default-to false (map-get? members tx-sender)) ERR-NOT-MEMBER)
        (asserts! (<= current-block (get end-block proposal)) ERR-VOTING-ENDED)
        (asserts! (not (get applied amendment)) ERR-AMENDMENT-ALREADY-APPLIED)
        (asserts! (not (get executed proposal)) ERR-PROPOSAL-EXECUTED)
        (asserts! (>= (get support-votes amendment) threshold-required)
            ERR-INSUFFICIENT-AMENDMENT-VOTES
        )

        (let ((updated-proposal (merge proposal {
                title: (default-to (get title proposal) (get new-title amendment)),
                description: (default-to (get description proposal)
                    (get new-description amendment)
                ),
                target-contract: (default-to (get target-contract proposal)
                    (get new-target-contract amendment)
                ),
                function-name: (default-to (get function-name proposal)
                    (get new-function-name amendment)
                ),
                function-args: (default-to (get function-args proposal)
                    (get new-function-args amendment)
                ),
            })))
            (map-set proposals (get proposal-id amendment) updated-proposal)
            (map-set amendments amendment-id (merge amendment { applied: true }))
            (ok true)
        )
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

(define-read-only (get-amendment (amendment-id uint))
    (map-get? amendments amendment-id)
)

(define-read-only (get-amendment-vote
        (amendment-id uint)
        (voter principal)
    )
    (map-get? amendment-votes {
        amendment-id: amendment-id,
        voter: voter,
    })
)

(define-read-only (get-amendment-counter)
    (var-get amendment-counter)
)

(define-read-only (get-amendment-threshold)
    (var-get amendment-threshold)
)

(define-read-only (get-amendment-status (amendment-id uint))
    (let (
            (amendment (unwrap! (map-get? amendments amendment-id) ERR-AMENDMENT-NOT-FOUND))
            (proposal (unwrap! (map-get? proposals (get proposal-id amendment))
                ERR-PROPOSAL-NOT-FOUND
            ))
            (total-voting-power (get-total-voting-power))
            (threshold-required (/ (* total-voting-power (var-get amendment-threshold)) u100))
            (current-block stacks-block-height)
        )
        (ok {
            amendment-id: amendment-id,
            proposal-id: (get proposal-id amendment),
            proposer: (get proposer amendment),
            support-votes: (get support-votes amendment),
            threshold-required: threshold-required,
            can-apply: (and
                (>= (get support-votes amendment) threshold-required)
                (not (get applied amendment))
                (<= current-block (get end-block proposal))
                (not (get executed proposal))
            ),
            applied: (get applied amendment),
        })
    )
)

;; ============================================
;; ANALYTICS AND REPUTATION SYSTEM FUNCTIONS
;; ============================================

;; Private function to update member activity stats
(define-private (update-member-activity
        (member principal)
        (activity-type (string-ascii 20))
        (proposal-id (optional uint))
    )
    (let (
            (current-stats (default-to {
                total-votes: u0,
                proposals-created: u0,
                amendments-created: u0,
                delegations-made: u0,
                last-activity-block: u0,
                reputation-score: u0,
            }
                (map-get? member-activity-stats member)
            ))
            (activity-id (+ (var-get activity-counter) u1))
            (current-block stacks-block-height)
        )
        ;; Update activity history
        (map-set activity-history {
            member: member,
            activity-id: activity-id,
        } {
            activity-type: activity-type,
            block-height: current-block,
            proposal-id: proposal-id,
        })

        ;; Update activity counter
        (var-set activity-counter activity-id)

        ;; Update member activity stats based on activity type
        (map-set member-activity-stats member
            (if (is-eq activity-type "vote")
                (merge current-stats {
                    total-votes: (+ (get total-votes current-stats) u1),
                    last-activity-block: current-block,
                    reputation-score: (+ (get reputation-score current-stats) u10),
                })
                (if (is-eq activity-type "proposal")
                    (merge current-stats {
                        proposals-created: (+ (get proposals-created current-stats) u1),
                        last-activity-block: current-block,
                        reputation-score: (+ (get reputation-score current-stats) u50),
                    })
                    (if (is-eq activity-type "amendment")
                        (merge current-stats {
                            amendments-created: (+ (get amendments-created current-stats) u1),
                            last-activity-block: current-block,
                            reputation-score: (+ (get reputation-score current-stats) u25),
                        })
                        (if (is-eq activity-type "delegation")
                            (merge current-stats {
                                delegations-made: (+ (get delegations-made current-stats) u1),
                                last-activity-block: current-block,
                                reputation-score: (+ (get reputation-score current-stats) u5),
                            })
                            current-stats
                        )
                    )
                )
            ))

        ;; Update participation metrics
        (unwrap-panic (update-participation-metrics member))

        (ok true)
    )
)

;; Private function to update participation metrics
(define-private (update-participation-metrics (member principal))
    (let (
            (stats (default-to {
                total-votes: u0,
                proposals-created: u0,
                amendments-created: u0,
                delegations-made: u0,
                last-activity-block: u0,
                reputation-score: u0,
            }
                (map-get? member-activity-stats member)
            ))
            (current-metrics (default-to {
                participation-rate: u0,
                engagement-level: "low",
                streak-count: u0,
                last-streak-update: u0,
            }
                (map-get? participation-metrics member)
            ))
            (total-activity (+ (+ (get total-votes stats) (get proposals-created stats))
                (+ (get amendments-created stats) (get delegations-made stats))
            ))
            (current-block stacks-block-height)
        )
        (let (
                (participation-rate (if (> total-activity u0)
                    (if (> (* total-activity u10) u100)
                        u100
                        (* total-activity u10)
                    )
                    u0
                ))
                (engagement-level (if (>= participation-rate u80)
                    "high"
                    (if (>= participation-rate u40)
                        "medium"
                        "low"
                    )
                ))
                (streak-increment (if (and
                        (> (get last-streak-update current-metrics) u0)
                        (<
                            (- current-block
                                (get last-streak-update current-metrics)
                            )
                            u10
                        )
                    )
                    u1
                    u0
                ))
            )
            (map-set participation-metrics member {
                participation-rate: participation-rate,
                engagement-level: engagement-level,
                streak-count: (+ (get streak-count current-metrics) streak-increment),
                last-streak-update: current-block,
            })
        )
        (ok true)
    )
)

;; Read-only function to get member reputation score
(define-read-only (get-reputation-score (member principal))
    (let ((stats (map-get? member-activity-stats member)))
        (if (is-some stats)
            (ok (get reputation-score (unwrap-panic stats)))
            (err ERR-NO-ACTIVITY-DATA)
        )
    )
)

;; Read-only function to get comprehensive member analytics
(define-read-only (get-member-analytics (member principal))
    (let (
            (stats (map-get? member-activity-stats member))
            (metrics (map-get? participation-metrics member))
            (voting-power (map-get? member-voting-power member))
            (is-member-active (default-to false (map-get? members member)))
        )
        (if (and (is-some stats) (is-some metrics))
            (ok {
                member: member,
                is-active-member: is-member-active,
                voting-power: (default-to u0 voting-power),
                total-votes: (get total-votes (unwrap-panic stats)),
                proposals-created: (get proposals-created (unwrap-panic stats)),
                amendments-created: (get amendments-created (unwrap-panic stats)),
                delegations-made: (get delegations-made (unwrap-panic stats)),
                last-activity-block: (get last-activity-block (unwrap-panic stats)),
                reputation-score: (get reputation-score (unwrap-panic stats)),
                participation-rate: (get participation-rate (unwrap-panic metrics)),
                engagement-level: (get engagement-level (unwrap-panic metrics)),
                streak-count: (get streak-count (unwrap-panic metrics)),
            })
            (err ERR-NO-ACTIVITY-DATA)
        )
    )
)

;; Read-only function to get participation metrics for a member
(define-read-only (get-participation-metrics (member principal))
    (let ((metrics (map-get? participation-metrics member)))
        (if (is-some metrics)
            (ok (unwrap-panic metrics))
            (err ERR-NO-ACTIVITY-DATA)
        )
    )
)

;; Read-only function to get activity history for a member (limited)
(define-read-only (get-activity-history
        (member principal)
        (limit uint)
    )
    (let (
            (max-limit (if (> limit u10)
                u10
                limit
            )) ;; Limit to prevent gas issues
            (activities (list))
        )
        ;; Note: This is a simplified implementation
        ;; In production, you'd want a more sophisticated pagination system
        (ok activities)
    )
)

;; Read-only function to calculate real-time participation rate
(define-read-only (calculate-participation-rate (member principal))
    (let (
            (stats (map-get? member-activity-stats member))
            (total-proposals (var-get proposal-counter))
        )
        (if (and (is-some stats) (> total-proposals u0))
            (let (
                    (member-votes (get total-votes (unwrap-panic stats)))
                    (participation-rate (/ (* member-votes u100) total-proposals))
                )
                (ok (if (> participation-rate u100)
                    u100
                    participation-rate
                ))
            )
            (ok u0)
        )
    )
)

;; Read-only function to get member activity stats
(define-read-only (get-member-activity-stats (member principal))
    (let ((stats (map-get? member-activity-stats member)))
        (if (is-some stats)
            (ok (unwrap-panic stats))
            (err ERR-NO-ACTIVITY-DATA)
        )
    )
)

;; Read-only function to check if analytics are enabled
(define-read-only (get-analytics-enabled)
    (var-get analytics-enabled)
)

;; Read-only function to get activity counter
(define-read-only (get-activity-counter)
    (var-get activity-counter)
)

;; Public function to enable/disable analytics (owner only)
(define-public (set-analytics-enabled (enabled bool))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
        (var-set analytics-enabled enabled)
        (ok true)
    )
)

;; Read-only function to get leaderboard data (top members by reputation)
(define-read-only (get-top-members-by-reputation)
    ;; This is a simplified version - in production you'd want proper sorting
    (ok "Leaderboard functionality - implement with off-chain sorting")
)

(define-map member-profiles
    principal
    {
        display-name: (string-utf8 50),
        bio: (optional (string-utf8 280)),
    }
)

(define-public (set-member-profile
        (display-name (string-utf8 50))
        (bio (optional (string-utf8 280)))
    )
    (begin
        (asserts! (default-to false (map-get? members tx-sender)) ERR-NOT-MEMBER)
        (asserts! (> (len display-name) u0) ERR-INVALID-PROPOSAL)
        (map-set member-profiles tx-sender {
            display-name: display-name,
            bio: bio,
        })
        (ok true)
    )
)

(define-read-only (get-member-profile (member principal))
    (map-get? member-profiles member)
)
