# Gasbit - Smart Gas Metering System

A blockchain-based pay-per-unit gas consumption system built on the Stacks blockchain using Clarity smart contracts.

## Overview

Gasbit is a decentralized smart gas metering system that enables:
- Token-based payments for gas consumption
- Real-time usage tracking and billing
- Automated meter readings and payments
- Transparent and immutable consumption records

## System Architecture

The system consists of two main smart contracts:

### 1. Gas Token Contract (`gas-token.clar`)
- Manages the native Gasbit tokens (GBT) used for payments
- Handles token minting, transfers, and balance management
- Provides administrative controls for token supply

### 2. Gas Meter Contract (`gas-meter.clar`)
- Manages individual gas meters and their readings
- Processes consumption-based payments
- Tracks user accounts and their consumption history
- Handles meter registration and authorization

## Features

- **Pay-per-unit consumption**: Users pay only for the gas they consume
- **Automated billing**: Smart contracts automatically calculate and process payments
- **Transparent pricing**: All rates and calculations are visible on-chain
- **Immutable records**: All consumption data is permanently recorded
- **Admin controls**: System administrators can manage meters and pricing
- **Balance management**: Users can deposit tokens and check their balances

## Token Economics

- **Token Symbol**: GBT (Gasbit Token)
- **Decimals**: 6 (micro-units for precise calculations)
- **Payment Model**: Pre-paid system requiring sufficient balance
- **Rate Setting**: Flexible rate adjustment by administrators

## Usage Flow

1. **Setup**: Administrator registers gas meters in the system
2. **Deposit**: Users deposit GBT tokens to their accounts
3. **Consumption**: Gas usage is recorded by authorized meters
4. **Payment**: System automatically deducts payment based on consumption
5. **Balance**: Users can check remaining balance and top-up as needed

## Contract Functions

### Gas Token Contract
- Token minting and distribution
- Balance queries and transfers
- Administrative token management

### Gas Meter Contract
- Meter registration and management
- Consumption recording and billing
- User account management
- Rate and pricing controls

## Security Features

- **Authorization checks**: Only authorized meters can record consumption
- **Balance verification**: Payments only processed if sufficient balance exists
- **Administrative controls**: Critical functions restricted to contract owner
- **Input validation**: All parameters validated for safety

## Development

Built using:
- **Clarity**: Smart contract language for Stacks blockchain
- **Clarinet**: Development and testing framework
- **GitHub Actions**: Continuous integration and testing

## Getting Started

1. Clone this repository
2. Install Clarinet development tools
3. Run `clarinet check` to verify contract syntax
4. Use `clarinet test` to run the test suite
5. Deploy to testnet for testing

## Testing

The project includes comprehensive tests covering:
- Token operations and transfers
- Meter registration and readings
- Payment processing and validation
- Administrative functions
- Error handling and edge cases

---

*Gasbit: Bringing transparency and efficiency to gas consumption through blockchain technology*
