# Crop Insurance Contract
A decentralized crop insurance platform built on Stacks blockchain that provides automated coverage for farmers against agricultural risks.

## 🎯 Features

- Automated insurance policy creation and management
- Risk-based premium calculation
- Smart contract-powered claim verification
- Oracle integration for weather and crop disease data
- Transparent payout system

## 🔧 Technical Overview

The contract implements:
- Premium collection and pool management
- Policy lifecycle management
- Automated claims processing
- Risk scoring system
- Oracle-based verification

## 🚀 Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet)
- [Stacks CLI](https://docs.stacks.co/references/command-line-interface)

### Installation
```bash
clarinet new crop-insurance
cd crop-insurance
```

### Deploy Contract
```bash
clarinet deploy
```

## 📋 Usage

1. **Purchase Insurance**
```clarity
(contract-call? .crop-insurance purchase-insurance u1000 "WHEAT" "KANSAS-01")
```

2. **Submit Claim**
```clarity
(contract-call? .crop-insurance submit-claim "DROUGHT-DATA-HASH")
```

3. **Verify Claim (Oracle Only)**
```clarity
(contract-call? .crop-insurance verify-claim 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7 "APPROVED")
```

## 🔒 Security Considerations

- Oracle address management
- Premium pool security
- Claim verification process
- Access control mechanisms

## 🧪 Testing

Run the test suite:
```bash
clarinet test
```

## 🔍 Contract Details

- Minimum Premium: 1000 STX
- Coverage Period: 144 blocks
- Payout Multiplier: 3x
- Oracle Integration: Yes

## 📈 Optimizations

- Efficient data storage using maps
- Minimal state changes
- Gas-optimized claim processing
