## Overview

CargoSafe is a decentralized logistics insurance platform built on the Stacks blockchain using Clarity smart contracts. It provides instant freight loss settlements for cargo shipments, eliminating the delays and complexity of traditional insurance claims processing.

## Features

### Core Functionality
- **Policy Creation**: Shippers can create insurance policies for cargo shipments
- **Premium Payments**: Secure premium collection with escrow mechanisms
- **Claim Filing**: Simple claim submission process for damaged or lost freight
- **Instant Settlements**: Automated claim verification and instant payouts
- **Policy Management**: View, update, and cancel policies
- **Claim Verification**: Multi-party verification system for claims
- **Underwriter Pool**: Decentralized risk pool for underwriting policies

### Key Benefits
- Instant claim settlements without intermediaries
- Transparent pricing and terms
- Immutable claim records on blockchain
- Lower overhead costs compared to traditional insurance
- Automated premium calculations based on risk factors

## Smart Contract Architecture

The CargoSafe system consists of a single comprehensive smart contract that handles:

1. **Policy Management**
   - Create, update, and cancel insurance policies
   - Track policy status and coverage details
   - Calculate premiums based on cargo value and risk

2. **Claims Processing**
   - Submit claims with supporting evidence
   - Verify claims through validator consensus
   - Automatic payout upon claim approval
   - Dispute resolution mechanism

3. **Financial Operations**
   - Premium collection and escrow
   - Underwriter pool management
   - Claim settlements and payouts
   - Balance tracking for all participants

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm/yarn
- Basic understanding of Clarity smart contracts

### Installation

```bash
# Clone the repository
cd cargosafe

# Install dependencies
npm install

# Check contract syntax
clarinet check

# Run tests
npm test
```

### Usage

#### Creating a Policy
```clarity
(contract-call? .cargosafe create-policy 
  u1000000  ; cargo-value in micro-STX
  u30       ; coverage-period in days
  "electronics" ; cargo-type
  "origin-destination" ; route
)
```

#### Filing a Claim
```clarity
(contract-call? .cargosafe file-claim
  u1       ; policy-id
  u500000  ; claim-amount
  "Cargo damaged during transit" ; description
)
```

## Contract Functions

### Public Functions
- `create-policy`: Create a new insurance policy
- `pay-premium`: Pay premium for an active policy
- `file-claim`: Submit an insurance claim
- `verify-claim`: Validator verifies a claim
- `approve-claim`: Finalize claim approval
- `reject-claim`: Reject a fraudulent claim
- `cancel-policy`: Cancel an active policy

### Read-Only Functions
- `get-policy`: Retrieve policy details
- `get-claim`: Retrieve claim details
- `get-premium`: Calculate premium for given parameters
- `get-user-policies`: List all policies for a user
- `get-underwriter-balance`: Check underwriter pool balance

## Risk Assessment

The contract automatically calculates premiums based on:
- Cargo value
- Cargo type (hazardous materials have higher premiums)
- Route risk profile
- Coverage period
- Historical claim data

## Security Features

- Principal-based access control
- Claim verification by multiple validators
- Time-locked claim approvals
- Anti-fraud mechanisms
- Escrow protection for premiums

## Development

### Project Structure
```
cargosafe/
├── contracts/
│   └── cargosafe.clar
├── tests/
│   └── cargosafe.test.ts
├── docs/
│   ├── pr-description.md
│   ├── pr-title.txt
│   └── commit-message.txt
├── Clarinet.toml
├── package.json
└── README.md
```

### Testing

Run the test suite:
```bash
clarinet test
```

Check contract syntax:
```bash
clarinet check
```

## Roadmap

- [ ] Multi-signature claim approvals
- [ ] Oracle integration for real-time tracking
- [ ] Automated IoT device integration
- [ ] Reinsurance pool functionality
- [ ] DAO governance for claim disputes

## License

MIT

## Contributing

Contributions are welcome! Please submit pull requests or open issues for bugs and feature requests.

## Contact

For questions or support, please open an issue in the repository.
