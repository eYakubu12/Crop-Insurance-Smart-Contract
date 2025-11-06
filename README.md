# 🌾 Crop Insurance Smart Contract

A decentralized crop insurance platform built on Stacks blockchain using Clarity smart contracts. Farmers can purchase insurance policies and receive automated payouts based on verified weather events.

## 🚀 Features

- 📋 **Policy Creation**: Farmers can create customized insurance policies
- 🌦️ **Weather Oracle Integration**: Automated weather event reporting
- 💰 **Automatic Payouts**: Claims processed automatically based on weather severity
- 🔒 **Secure & Transparent**: All transactions recorded on blockchain
- 📊 **Policy Management**: View, cancel, and track insurance policies

## 🛠️ How It Works

### For Farmers 👨‍🌾

1. **Create Policy**: Pay premium and specify coverage details
2. **Monitor Weather**: Weather events are reported by authorized oracles
3. **File Claims**: Submit claims when qualifying weather events occur
4. **Receive Payouts**: Automatic STX transfers for approved claims

### For Oracles 🌡️

1. **Report Events**: Submit verified weather data with severity ratings
2. **Location Matching**: Events must match policy locations
3. **Severity Thresholds**: Events rated 6+ trigger claim eligibility

## 📋 Contract Functions

### Public Functions

| Function | Description | Parameters |
|----------|-------------|------------|
| `create-policy` | Create new insurance policy | premium, coverage-amount, duration-blocks, crop-type, location |
| `report-weather-event` | Report weather event (oracle only) | event-type, location, severity |
| `file-claim` | Submit insurance claim | policy-id, event-id |
| `cancel-policy` | Cancel active policy (50% refund) | policy-id |
| `set-oracle` | Update oracle address (owner only) | new-oracle |
| `withdraw-funds` | Withdraw contract funds (owner only) | amount |

### Read-Only Functions

| Function | Description | Returns |
|----------|-------------|---------|
| `get-policy` | Get policy details | Policy data |
| `get-weather-event` | Get weather event details | Event data |
| `get-farmer-policies` | Get farmer's policy list | Policy IDs |
| `get-contract-balance` | Get contract STX balance | Balance amount |
| `is-policy-eligible-for-claim` | Check claim eligibility | Boolean |
| `calculate-potential-payout` | Calculate payout amount | Payout amount |

## 💡 Payout Structure

| Severity Level | Payout Percentage |
|----------------|-------------------|
| 9-10 (Extreme) | 100% of coverage |
| 7-8 (High) | 75% of coverage |
| 6 (Moderate) | 50% of coverage |
| 1-5 (Low) | No payout |

## 🔧 Usage Examples

### Creating a Policy
```clarity
(contract-call? .crop-insurance create-policy u1000000 u5000000 u1000 "corn" "Iowa-County-A")
```

### Reporting Weather Event (Oracle)
```clarity
(contract-call? .crop-insurance report-weather-event "drought" "Iowa-County-A" u8)
```

### Filing a Claim
```clarity
(contract-call? .crop-insurance file-claim u1 u1)
```

## 🚦 Getting Started

1. **Deploy Contract**: Deploy to Stacks testnet/mainnet
2. **Set Oracle**: Configure trusted weather data provider
3. **Fund Contract**: Ensure sufficient STX for payouts
4. **Create Policies**: Farmers can start purchasing insurance

## ⚠️ Important Notes

- Minimum coverage must be 2x the premium amount
- Policies expire after specified duration
- Claims must be filed before policy expiration
- Weather events must occur during policy period
- Only one claim per policy allowed

## 🔐 Security Features

- Owner-only administrative functions
- Oracle authorization for weather reporting
- Policy validation and eligibility checks
- Automatic fund management and balance tracking

## 📈 Contract Economics

- Farmers pay premiums upfront
- Contract pools premiums for payouts
- Unused premiums remain in contract
- Owner can withdraw excess funds
- 50% refund available for policy cancellation

---

*Built with ❤️ for farmers worldwide* 🌍
```

