# Peer-to-Peer Musical Instrument Rental Network

A decentralized platform built on the Stacks blockchain that enables musicians to rent instruments directly from each other without intermediaries.

## Overview

This project implements a peer-to-peer musical instrument rental system using Clarity smart contracts. The platform allows instrument owners to list their instruments for rent and enables musicians to securely rent instruments with automated condition validation and tokenized rental agreements.

## Architecture

The system consists of two main smart contracts:

### 1. Condition Validator Contract
- **Purpose**: Validates rental conditions, instrument states, and deposit requirements
- **Features**:
  - Instrument condition assessment and validation
  - Rental duration verification
  - Deposit amount calculation and verification
  - Damage assessment protocols
  - Return condition validation

### 2. Rental Token Contract
- **Purpose**: Manages non-fungible tokens representing rental agreements
- **Features**:
  - Mint rental tokens for active agreements
  - Transfer tokens between parties
  - Burn tokens upon rental completion
  - Track rental history and metadata
  - Manage token ownership and permissions

## Key Features

🎵 **Direct P2P Rentals**: Connect instrument owners directly with renters
🔒 **Secure Deposits**: Automated deposit handling based on instrument value
⏱️ **Flexible Terms**: Support for various rental durations and conditions
🛡️ **Condition Validation**: Comprehensive instrument condition tracking
📜 **NFT Agreements**: Tokenized rental contracts for transparency
💰 **Automated Payments**: Smart contract-managed payment distribution

## Smart Contract Details

### Condition Validator
- Validates instrument conditions (excellent, good, fair, poor)
- Calculates appropriate deposit amounts based on instrument value
- Manages rental duration constraints (minimum/maximum periods)
- Handles damage assessment and dispute resolution
- Tracks instrument maintenance history

### Rental Token
- ERC721-like NFT implementation for rental agreements
- Unique token for each rental contract
- Metadata includes instrument details, rental terms, and parties
- Enables rental history tracking and verification
- Supports token transfers for rental assignment changes

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contracts**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Clarinet testing suite
- **Version Control**: Git

## Project Structure

```
├── contracts/
│   ├── condition-validator.clar    # Condition validation logic
│   └── rental-token.clar          # NFT rental token management
├── tests/
│   ├── condition-validator_test.ts # Contract tests
│   └── rental-token_test.ts       # Token tests
├── settings/
│   ├── Devnet.toml               # Development network settings
│   ├── Testnet.toml              # Test network settings
│   └── Mainnet.toml              # Main network settings
├── Clarinet.toml                 # Project configuration
└── package.json                  # Dependencies and scripts
```

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js and npm for testing
- Git for version control

### Installation
1. Clone the repository
2. Install dependencies: `npm install`
3. Run contract checks: `clarinet check`
4. Run tests: `clarinet test`

### Development Workflow
1. Make changes to contracts in `contracts/` directory
2. Run `clarinet check` to validate syntax
3. Run `clarinet test` to execute test suite
4. Deploy to devnet for testing: `clarinet integrate`

## Contract Deployment

### Devnet Deployment
```bash
clarinet integrate
```

### Testnet Deployment
```bash
clarinet deploy --testnet
```

### Mainnet Deployment
```bash
clarinet deploy --mainnet
```

## Usage Examples

### Listing an Instrument for Rent
```clarity
;; List a guitar for rent with condition validation
(contract-call? .condition-validator validate-listing 
  "acoustic-guitar-001" 
  "excellent" 
  u1000000)  ;; 1 STX deposit
```

### Creating a Rental Agreement
```clarity
;; Mint rental token for new agreement
(contract-call? .rental-token mint-rental-token 
  'SP123...' ;; renter address
  "acoustic-guitar-001" 
  u86400)    ;; 24 hours rental
```

## Security Considerations

- All deposit amounts are validated by the condition validator
- Rental tokens are non-transferable during active rentals
- Instrument conditions must be verified before rental completion
- Multi-signature requirements for high-value instrument rentals

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Run the test suite
5. Submit a pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Roadmap

- [ ] Multi-instrument bundle rentals
- [ ] Integration with instrument insurance providers
- [ ] Mobile app development
- [ ] Reputation system for users
- [ ] Geographic-based instrument discovery

## Support

For questions and support, please open an issue in this repository or contact the development team.

---

**Note**: This is a proof-of-concept implementation. Use in production environments requires additional security audits and testing.
