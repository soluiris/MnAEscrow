# MnAEscrow

A highly complex, high-value escrow protocol for merger and acquisition tokenized fund transfers. Built on the Stacks blockchain using Clarity smart contracts, MnAEscrow manages staged releases and liabilities based on structured on-chain conditions.

## Overview

MnAEscrow is designed specifically for large-scale M&A transactions that require:
- Multi-stage fund releases tied to milestone completions
- Multi-party confirmation systems (buyer, seller, arbiter)
- On-chain liability and penalty tracking
- Dispute resolution mechanisms
- Comprehensive transaction logging and auditing
- Automated or manual release conditions

## Features

### Core Escrow Functionality
- **Multi-Stage Releases**: Configure escrows with multiple milestone-based payment stages
- **Flexible Confirmation Requirements**: Each stage can require confirmations from 1-3 parties (buyer, seller, arbiter)
- **Auto-Release Support**: Optional automated fund release when conditions are met
- **Deadline Management**: Set completion deadlines with block-height-based tracking

### Advanced Transaction Management
- **Liability Tracking**: Track buyer and seller liabilities with penalty amounts and detailed notes
- **On-Chain Condition Verification**: Arbiter-verified conditions for transparent milestone validation
- **Dispute Resolution**: Built-in dispute raising and resolution with fund distribution controls
- **Transaction Logging**: Complete audit trail of all escrow activities

### Security Features
- **Multi-Party Authorization**: Separate roles for buyer, seller, and arbiter with distinct permissions
- **Protocol Fees**: Configurable fee structure (default 1%, max 10%)
- **Emergency Controls**: Circuit breaker functionality for contract owner intervention
- **Authorized Arbiters**: Permission system for trusted dispute resolvers
- **Status Locking**: State-based access control prevents unauthorized actions

### Status States
- **Pending**: Initial state after escrow creation, before funding
- **Active**: Funded and operational, stages can be completed
- **Disputed**: Dispute raised, awaiting arbiter resolution
- **Completed**: All stages released or dispute resolved
- **Cancelled**: Escrow terminated before completion

## Technical Specifications

### Blockchain Platform
- **Network**: Stacks Blockchain
- **Language**: Clarity (Version 3)
- **Token Standard**: STX (native Stacks tokens)

### Smart Contract Architecture

#### Data Structures

**Main Escrow Map**
```clarity
{
  buyer: principal,
  seller: principal,
  arbiter: principal,
  total-amount: uint,
  released-amount: uint,
  status: uint,
  created-at: uint,
  completion-deadline: uint,
  stage-count: uint,
  current-stage: uint,
  auto-release-enabled: bool
}
```

**Stage Map**
```clarity
{
  amount: uint,
  description: string-ascii 256,
  release-condition: string-ascii 128,
  is-released: bool,
  released-at: uint,
  required-confirmations: uint,
  buyer-confirmed: bool,
  seller-confirmed: bool,
  arbiter-confirmed: bool
}
```

**Liability Map**
```clarity
{
  buyer-liability: uint,
  seller-liability: uint,
  penalty-amount: uint,
  liability-notes: string-ascii 256
}
```

#### Error Codes
- `u100`: Owner only operation
- `u101`: Escrow not found
- `u102`: Entity already exists
- `u103`: Unauthorized access
- `u104`: Invalid amount
- `u105`: Invalid stage
- `u106`: Stage not ready for release
- `u107`: Escrow locked (wrong status)
- `u108`: Escrow already completed
- `u109`: Insufficient balance
- `u110`: Condition not met
- `u111`: Invalid party
- `u112`: Dispute active
- `u113`: Invalid milestone

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) v2.0+
- Node.js v16+ (for testing)
- npm or yarn

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd MnAEscrow
```

2. Navigate to the contract directory:
```bash
cd MnAEscrow_contract
```

3. Install dependencies:
```bash
npm install
```

4. Verify the installation:
```bash
clarinet check
```

### Running Tests

```bash
# Run all tests
npm test

# Run tests with coverage and cost analysis
npm run test:report

# Watch mode for development
npm run test:watch
```

## Usage Examples

### Creating a New Escrow

```clarity
;; Create an escrow with 3 stages, 1000 STX total, deadline at block 150000
(contract-call? .MnAEscrow create-escrow
  'ST2SELLER...  ;; seller principal
  'ST3ARBITER... ;; arbiter principal
  u1000000000    ;; total amount (1000 STX in microSTX)
  u150000        ;; completion deadline (block height)
  u3             ;; number of stages
  true           ;; auto-release enabled
)
;; Returns: (ok u0) - escrow ID 0
```

### Adding Milestone Stages

```clarity
;; Add first stage: Due diligence completion - 30% of total
(contract-call? .MnAEscrow add-stage
  u0                                    ;; escrow-id
  u0                                    ;; stage-id
  u300000000                            ;; amount (300 STX)
  "Due diligence completion"            ;; description
  "Legal review and audit complete"     ;; release condition
  u2                                    ;; required confirmations (buyer + seller)
)

;; Add second stage: Asset transfer - 40% of total
(contract-call? .MnAEscrow add-stage
  u0                                    ;; escrow-id
  u1                                    ;; stage-id
  u400000000                            ;; amount (400 STX)
  "Asset transfer completion"           ;; description
  "Ownership documents filed"           ;; release condition
  u3                                    ;; required confirmations (all parties)
)

;; Add third stage: Final settlement - 30% of total
(contract-call? .MnAEscrow add-stage
  u0                                    ;; escrow-id
  u2                                    ;; stage-id
  u300000000                            ;; amount (300 STX)
  "Final settlement"                    ;; description
  "All obligations met"                 ;; release condition
  u2                                    ;; required confirmations
)
```

### Funding the Escrow

```clarity
;; Buyer funds the escrow (activates it)
(contract-call? .MnAEscrow fund-escrow u0)
;; Transfers 1000 STX to contract and changes status to Active
```

### Confirming Stage Completion

```clarity
;; Seller confirms stage 0 milestone met
(contract-call? .MnAEscrow confirm-stage-completion u0 u0)

;; Buyer confirms stage 0 milestone met
(contract-call? .MnAEscrow confirm-stage-completion u0 u0)

;; With 2 confirmations (requirement met), funds can be released
```

### Releasing Stage Funds

```clarity
;; Any authorized party can trigger release once confirmations met
(contract-call? .MnAEscrow release-stage-funds u0 u0)
;; Releases 300 STX minus 1% protocol fee (297 STX) to seller
;; Returns: (ok u297000000)
```

### Managing Liabilities

```clarity
;; Arbiter updates liability information
(contract-call? .MnAEscrow update-liability
  u0                                    ;; escrow-id
  u50000000                             ;; buyer liability (50 STX)
  u0                                    ;; seller liability
  u10000000                             ;; penalty amount (10 STX)
  "Late document submission penalty"    ;; notes
)
```

### Handling Disputes

```clarity
;; Buyer raises a dispute
(contract-call? .MnAEscrow raise-dispute
  u0
  "Seller did not provide complete asset documentation as specified in stage 1 conditions"
)

;; Arbiter resolves dispute
(contract-call? .MnAEscrow resolve-dispute
  u0                                    ;; escrow-id
  "Partial completion verified. Split remaining funds 60-40"
  u240000000                            ;; refund to buyer (240 STX)
  u160000000                            ;; release to seller (160 STX)
)
```

### Verifying On-Chain Conditions

```clarity
;; Arbiter verifies a specific condition
(contract-call? .MnAEscrow verify-condition
  u0                                    ;; escrow-id
  u0                                    ;; condition-id
  "ASSET_TRANSFER"                      ;; condition type
  u1                                    ;; condition value (1 = met)
)
```

### Reading Escrow Data

```clarity
;; Get main escrow details
(contract-call? .MnAEscrow get-escrow u0)

;; Get specific stage information
(contract-call? .MnAEscrow get-stage u0 u1)

;; Get current balance breakdown
(contract-call? .MnAEscrow get-escrow-balance u0)

;; Get liability information
(contract-call? .MnAEscrow get-liability u0)

;; Get dispute details
(contract-call? .MnAEscrow get-dispute u0)

;; Get transaction log
(contract-call? .MnAEscrow get-transaction u0 u5)

;; Calculate release amount after fees
(contract-call? .MnAEscrow calculate-release-amount u1000000000)
;; Returns: (ok u990000000) - 1000 STX minus 1% fee
```

## Contract Functions Documentation

### Public Functions

#### Escrow Management

**create-escrow**
- **Parameters**: `seller`, `arbiter`, `total-amount`, `completion-deadline`, `stage-count`, `auto-release`
- **Returns**: `(ok escrow-id)`
- **Authorization**: Any user (becomes buyer)
- **Description**: Initializes a new escrow with specified parameters

**fund-escrow**
- **Parameters**: `escrow-id`
- **Returns**: `(ok true)`
- **Authorization**: Buyer only
- **Description**: Transfers funds to contract and activates escrow

**cancel-escrow**
- **Parameters**: `escrow-id`
- **Returns**: `(ok true)`
- **Authorization**: Buyer (pre-funding) or arbiter
- **Description**: Cancels escrow and refunds locked funds

**emergency-withdraw**
- **Parameters**: `escrow-id`
- **Returns**: `(ok true)`
- **Authorization**: Contract owner only
- **Description**: Emergency circuit breaker to refund buyer

#### Stage Management

**add-stage**
- **Parameters**: `escrow-id`, `stage-id`, `amount`, `description`, `release-condition`, `required-confirmations`
- **Returns**: `(ok true)`
- **Authorization**: Buyer (pre-funding only)
- **Description**: Defines a milestone stage with release conditions

**confirm-stage-completion**
- **Parameters**: `escrow-id`, `stage-id`
- **Returns**: `(ok true)`
- **Authorization**: Buyer, seller, or arbiter
- **Description**: Records party confirmation that milestone is complete

**release-stage-funds**
- **Parameters**: `escrow-id`, `stage-id`
- **Returns**: `(ok release-amount)`
- **Authorization**: Buyer, seller, arbiter, or auto-release
- **Description**: Releases stage funds to seller after confirmation requirements met

#### Liability & Conditions

**update-liability**
- **Parameters**: `escrow-id`, `buyer-liability`, `seller-liability`, `penalty-amount`, `notes`
- **Returns**: `(ok true)`
- **Authorization**: Arbiter or contract owner
- **Description**: Updates liability tracking information

**verify-condition**
- **Parameters**: `escrow-id`, `condition-id`, `condition-type`, `condition-value`
- **Returns**: `(ok true)`
- **Authorization**: Arbiter or contract owner
- **Description**: Records verification of on-chain conditions

#### Dispute Resolution

**raise-dispute**
- **Parameters**: `escrow-id`, `reason`
- **Returns**: `(ok true)`
- **Authorization**: Buyer or seller
- **Description**: Raises a dispute, changing escrow to disputed status

**resolve-dispute**
- **Parameters**: `escrow-id`, `resolution`, `refund-to-buyer`, `release-to-seller`
- **Returns**: `(ok true)`
- **Authorization**: Arbiter only
- **Description**: Resolves dispute with fund distribution decision

#### Protocol Administration

**set-protocol-fee**
- **Parameters**: `new-fee-percent`
- **Returns**: `(ok true)`
- **Authorization**: Contract owner only
- **Description**: Updates protocol fee (basis points, max 1000 = 10%)

**authorize-arbiter**
- **Parameters**: `arbiter`
- **Returns**: `(ok true)`
- **Authorization**: Contract owner only
- **Description**: Authorizes a principal as trusted arbiter

### Read-Only Functions

- `get-escrow`: Retrieve escrow details
- `get-stage`: Retrieve stage information
- `get-escrow-balance`: Get balance breakdown
- `get-liability`: Get liability information
- `get-dispute`: Get dispute details
- `get-condition`: Get condition verification status
- `get-transaction`: Get transaction log entry
- `get-transaction-count`: Get total transaction count for escrow
- `is-arbiter-authorized`: Check if arbiter is authorized
- `get-current-nonce`: Get next escrow ID
- `get-protocol-fee`: Get current protocol fee percentage
- `calculate-release-amount`: Calculate post-fee release amount

## Deployment Guide

### Testnet Deployment

1. Configure your testnet settings in `settings/Testnet.toml`

2. Check contract syntax:
```bash
clarinet check
```

3. Run integration tests:
```bash
clarinet test
```

4. Deploy to testnet:
```bash
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Review and update `settings/Mainnet.toml`

2. Audit the contract thoroughly (recommended: professional audit)

3. Test on testnet extensively with realistic scenarios

4. Deploy to mainnet:
```bash
clarinet deployments apply --mainnet
```

5. Verify deployment:
```bash
clarinet deployments verify --mainnet
```

### Post-Deployment Configuration

After deployment, the contract owner should:

1. Set appropriate protocol fee:
```clarity
(contract-call? .MnAEscrow set-protocol-fee u100) ;; 1%
```

2. Authorize trusted arbiters:
```clarity
(contract-call? .MnAEscrow authorize-arbiter 'ST1ARBITER...)
```

3. Document the contract address and share with stakeholders

## Security Considerations

### Access Control
- **Buyer**: Can create escrow, add stages (pre-funding), fund escrow, confirm stages, cancel (pre-funding)
- **Seller**: Can confirm stages, raise disputes
- **Arbiter**: Can confirm stages, update liabilities, verify conditions, resolve disputes, cancel escrow
- **Contract Owner**: Can set fees, authorize arbiters, emergency withdraw

### Best Practices

1. **Arbiter Selection**: Choose neutral, trusted parties with technical capability
2. **Stage Configuration**: Define clear, verifiable milestone conditions
3. **Confirmation Requirements**: Use 3-party confirmation for high-value stages
4. **Deadline Setting**: Allow sufficient time for complex M&A processes
5. **Testing**: Test complete workflows on testnet before mainnet use

### Known Limitations

1. **No Native Multi-Sig**: Relies on single-key control for each role
2. **Manual Condition Verification**: Arbiter must manually verify off-chain conditions
3. **No Built-in Oracle**: External data must be submitted by arbiter
4. **Block-Height Deadlines**: Uses block height, not timestamp
5. **Protocol Fee**: Deducted from each stage release, not from total upfront

### Audit Recommendations

Before mainnet deployment with significant value:
- Formal security audit by qualified Clarity auditors
- Penetration testing of edge cases
- Economic analysis of fee structure
- Legal review of escrow mechanics
- Testing with maximum expected transaction values

### Emergency Procedures

In case of critical issues:
1. Contract owner can execute `emergency-withdraw` to return funds to buyer
2. All transaction history is preserved on-chain for audit
3. Disputes should be resolved through arbiter when possible
4. Emergency withdrawal is logged for transparency

## License

This contract is provided as-is for review and use. Ensure you have appropriate legal rights and have conducted security audits before deploying with real funds.

## Support and Contact

For questions, issues, or contributions:
- Review the code in `MnAEscrow_contract/contracts/MnAEscrow.clar`
- Check test cases in `MnAEscrow_contract/tests/`
- Consult Stacks documentation at https://docs.stacks.co/

## Version History

**v1.0.0** - Initial release
- Multi-stage escrow with milestone tracking
- Liability and penalty management
- Dispute resolution system
- Comprehensive transaction logging
- Protocol fee mechanism
