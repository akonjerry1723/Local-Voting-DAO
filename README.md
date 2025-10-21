# 🗳️ Local-Voting-DAO

A decentralized autonomous organization (DAO) smart contract built on Stacks that enables local governance through proposal-based voting.

## 🚀 Features

- 📝 **Proposal Creation** - Members can create proposals with descriptions and execution parameters
- 🗳️ **Weighted Voting** - Each member has customizable voting power
- ⏰ **Time-bound Voting** - Configurable voting periods with block-based timing
- 🎯 **Quorum Requirements** - Minimum participation thresholds for proposal execution
- 👥 **Membership Management** - Add/remove members with different voting weights
- 🔒 **Execution Control** - Proposals can only be executed after successful voting

## 📋 Contract Functions

### 🔧 Administrative Functions

- `initialize()` - Initialize the contract (owner only)
- `add-member(member, voting-power)` - Add a new member with voting power
- `remove-member(member)` - Remove a member from the DAO
- `set-voting-period(blocks)` - Set voting duration in blocks
- `set-quorum-percentage(percentage)` - Set minimum participation requirement

### 📊 Governance Functions

- `create-proposal(title, description, target-contract, function-name, function-args)` - Create a new proposal
- `vote(proposal-id, vote-for)` - Vote on a proposal (true for yes, false for no)
- `execute-proposal(proposal-id)` - Execute a successful proposal

### 📖 Read-only Functions

- `get-proposal(proposal-id)` - Get proposal details
- `get-proposal-status(proposal-id)` - Get current proposal status and vote counts
- `get-proposal-results(proposal-id)` - Get detailed voting results
- `is-member(address)` - Check if address is a member
- `get-member-voting-power(address)` - Get member's voting power
- `can-vote(proposal-id, voter)` - Check if voter can vote on proposal

## 🎮 Usage Examples

### Initialize the DAO
```clarity
(contract-call? .Local-Voting-DAO initialize)
```

### Add Members
```clarity
(contract-call? .Local-Voting-DAO add-member 'SP1MEMBER123 u50)
(contract-call? .Local-Voting-DAO add-member 'SP2MEMBER456 u30)
```

### Create a Proposal
```clarity
(contract-call? .Local-Voting-DAO create-proposal 
  u"Upgrade Treasury Contract"
  u"Proposal to upgrade the treasury contract to version 2.0 with enhanced security features"
  (some 'SP123TREASURY)
  (some "upgrade")
  (some 0x1234))
```

### Vote on Proposals
```clarity
;; Vote YES on proposal #1
(contract-call? .Local-Voting-DAO vote u1 true)

;; Vote NO on proposal #1  
(contract-call? .Local-Voting-DAO vote u1 false)
```

### Execute Proposals
```clarity
(contract-call? .Local-Voting-DAO execute-proposal u1)
```

## ⚙️ Configuration

### Default Settings
- **Voting Period**: 144 blocks (~24 hours)
- **Quorum**: 51% of total voting power
- **Owner Voting Power**: 100

### Customization
```clarity
;; Set voting period to 288 blocks (~48 hours)
(contract-call? .Local-Voting-DAO set-voting-period u288)

;; Set quorum to 60%
(contract-call? .Local-Voting-DAO set-quorum-percentage u60)
```

## 🔐 Security Features

- ✅ Owner-only administrative functions
- ✅ Member-only proposal creation and voting
- ✅ One vote per member per proposal
- ✅ Time-bound voting periods
- ✅ Quorum enforcement for execution
- ✅ Execution prevention for failed proposals


### Deployment
```bash
clarinet deploy --testnet
```

## 📊 Proposal Lifecycle

```mermaid
graph LR
    A[Created] --> B[Active Voting]
    B --> C{Voting Ended}
    C -->|Yes| D{Quorum Met?}
    C -->|No| F[Failed]
    D -->|Yes| E{Majority Yes?}
    D -->|No| F
    E -->|Yes| G[Executable]
    E -->|No| F
    G --> H[Executed]
```

## 📄 License

This project is open source and available under the MIT License.
