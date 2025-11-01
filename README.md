# Parametric Frost Insurance

Automated payouts to farmers when sub-zero events damage crops.

## Overview

The Parametric Frost Insurance system is a decentralized insurance platform built on the Stacks blockchain using Clarity smart contracts. This system automates insurance payouts to farmers when frost events damage their crops, eliminating the need for manual claims processing and providing rapid financial relief.

## System Architecture

The platform consists of three core smart contracts:

### 1. Temperature Oracle (`temperature-oracle.clar`)
- Pulls minimum temperature data from verified weather stations and satellites
- Validates and stores temperature readings on-chain
- Ensures data integrity through authorized oracle operators
- Provides historical temperature data for policy verification

### 2. Policy Manager (`policy-manager.clar`)
- Issues parametric insurance policies with crop-specific and region-specific frost thresholds
- Manages policy lifecycle (creation, activation, expiration)
- Tracks policy holder information and coverage details
- Configures temperature thresholds based on crop types and geographic regions
- Handles premium payments and policy terms

### 3. Payout Scheduler (`payout-scheduler.clar`)
- Monitors temperature data against policy thresholds
- Calculates payouts based on event severity and insured acreage
- Automates claim processing when frost events are detected
- Manages payout distribution to policy holders
- Tracks claim history and payout records

## How It Works

1. **Policy Purchase**: Farmers purchase frost insurance policies by specifying their crop type, acreage, location, and desired coverage threshold
2. **Data Collection**: Authorized oracles continuously submit temperature readings to the blockchain
3. **Event Detection**: The system automatically detects when temperatures fall below policy thresholds
4. **Payout Calculation**: Payouts are calculated based on severity (how far below threshold), duration, and insured acreage
5. **Automatic Distribution**: Claims are processed and payouts distributed automatically without manual intervention

## Key Features

- **Trustless Automation**: No intermediaries required for claims processing
- **Transparent Operations**: All policies and payouts recorded on-chain
- **Rapid Payouts**: Automated processing ensures quick financial relief
- **Customizable Coverage**: Policies tailored to specific crops and regional conditions
- **Severity-Based Compensation**: Payouts scaled according to frost event intensity

## Use Cases

- Protecting vineyards from spring frost damage
- Insuring fruit orchards against unseasonal cold snaps
- Covering vegetable farms vulnerable to late frost events
- Supporting coffee and tea plantations in frost-prone regions

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Basic understanding of Clarity smart contracts
- Stacks wallet for testnet/mainnet deployment

### Installation

```bash
# Clone the repository
git clone <repository-url>
cd Parametric-Frost-Insurance

# Check contract syntax
clarinet check

# Run tests
npm test
```

### Testing

The project includes comprehensive test suites for all contracts:

```bash
# Run all tests
clarinet test

# Check contracts
clarinet check
```

## Contract Deployment

Deploy contracts in the following order:
1. `temperature-oracle.clar` - Deploy first to enable data feeds
2. `policy-manager.clar` - Deploy second to enable policy creation
3. `payout-scheduler.clar` - Deploy last to enable automated payouts

## Technical Specifications

- **Language**: Clarity
- **Blockchain**: Stacks
- **Smart Contract Framework**: Clarinet
- **Minimum Temperature Unit**: Celsius (scaled by 10 for decimal precision)
- **Payout Currency**: STX (Stacks tokens)

## Security Considerations

- Oracle operators must be whitelisted by contract owner
- Policy modifications restricted after activation
- Payout calculations auditable on-chain
- Time-locked operations prevent front-running

## Future Enhancements

- Multi-oracle consensus mechanism
- Integration with additional weather data sources
- Support for multiple crop-specific risk models
- Reinsurance pool for large-scale events
- Mobile app for farmer interaction

## Contributing

Contributions are welcome! Please feel free to submit pull requests or open issues for bugs and feature requests.

## License

MIT License

## Contact

For questions or support, please open an issue in the repository.

---

**Disclaimer**: This is experimental software. Use at your own risk. Ensure thorough testing before deploying to mainnet.
