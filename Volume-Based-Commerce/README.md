# Volume-Based Discount Marketplace Contract

A decentralized e-commerce platform built on the Stacks blockchain that enables merchants to create product listings with automatic volume-based pricing tiers. The platform provides real-time inventory management, comprehensive order tracking, and supports both single and multi-item orders with individual discount calculations.

## Overview

This smart contract implements a fully-featured marketplace where:

- Merchants can list products with customizable pricing and inventory
- Buyers automatically receive discounts when purchasing in bulk quantities
- All transactions are recorded on-chain with complete transparency
- Orders can contain single or multiple products with independent discount tiers

## Key Features

### Product Management

- Create and manage product listings with name, price, and stock quantity
- Update product prices and inventory in real-time
- Activate or deactivate products from the marketplace
- Automatic product ID generation for each listing

### Volume-Based Discounts

- Configure multiple discount tiers per product based on minimum quantities
- Automatic discount calculation and application during purchase
- Flexible discount percentages from 0% to 100%
- Independent discount configurations for each product

### Order Processing

- Single product purchases with automatic discount application
- Bulk orders supporting up to 10 different products in one transaction
- Real-time inventory updates and stock validation
- Comprehensive transaction records for every purchase

### Marketplace Administration

- Contract ownership transfer functionality
- Marketplace pause and resume capabilities
- Revenue tracking and withdrawal system
- Complete marketplace statistics and analytics

## Technical Specifications

### Constants and Limits

**Product Names:**
- Minimum length: 1 character
- Maximum length: 64 characters

**Order Quantities:**
- Minimum: 1 unit
- Maximum: 1,000,000 units

**Pricing:**
- Minimum: 1 microSTX
- Maximum: 1,000,000,000 microSTX

**Discounts:**
- Range: 0% to 100%

**Bulk Orders:**
- Maximum items per order: 10 products

### Data Structures

**Product Catalog**
Stores core product information:
- Product name (ASCII string, max 64 chars)
- Unit price in microSTX
- Stock quantity
- Active status

**Discount Tiers**
Maps quantity thresholds to discounts:
- Product ID
- Minimum quantity threshold
- Discount percentage
- Enabled status

**Purchase Records**
Tracks all customer transactions:
- Customer address
- Transaction ID
- Product ID
- Quantity purchased
- Total amount paid
- Block height of purchase
- Applied discount percentage

## Core Functions

### Administrative Functions

**create-product**
```clarity
(create-product (name (string-ascii 64)) (price uint) (initial-stock uint))
```
Creates a new product listing in the marketplace. Only callable by contract owner.

**update-stock**
```clarity
(update-stock (product-id uint) (new-stock uint))
```
Updates the inventory quantity for an existing product.

**update-price**
```clarity
(update-price (product-id uint) (new-price uint))
```
Modifies the unit price for a product.

**deactivate-product**
```clarity
(deactivate-product (product-id uint))
```
Removes a product from active listings without deleting it.

**set-discount-tier**
```clarity
(set-discount-tier (product-id uint) (min-quantity uint) (discount-percent uint))
```
Creates or updates a volume discount tier for a product.

**remove-discount-tier**
```clarity
(remove-discount-tier (product-id uint) (min-quantity uint))
```
Deletes a specific discount tier for a product.

**transfer-ownership**
```clarity
(transfer-ownership (new-owner principal))
```
Transfers contract ownership to a new administrator.

**pause-marketplace**
```clarity
(pause-marketplace)
```
Temporarily suspends all marketplace operations.

**resume-marketplace**
```clarity
(resume-marketplace)
```
Reactivates marketplace operations after a pause.

**withdraw-revenue**
```clarity
(withdraw-revenue (amount uint))
```
Allows owner to withdraw accumulated marketplace revenue.

### Customer Functions

**purchase-product**
```clarity
(purchase-product (product-id uint) (quantity uint))
```
Processes a single product purchase with automatic discount calculation. Returns transaction details including applied discount and remaining stock.

**purchase-bulk-order**
```clarity
(purchase-bulk-order (items (list 10 { product-id: uint, quantity: uint })))
```
Processes multiple products in a single transaction. Each item receives its own discount calculation and transaction record.

### Read-Only Functions

**get-product-info**
```clarity
(get-product-info (product-id uint))
```
Retrieves complete product information from the catalog.

**get-discount-for-quantity**
```clarity
(get-discount-for-quantity (product-id uint) (quantity uint))
```
Returns the applicable discount tier for a specific quantity.

**calculate-order-price**
```clarity
(calculate-order-price (product-id uint) (quantity uint))
```
Calculates final price with automatic discount application, including:
- Unit price
- Quantity
- Discount percentage applied
- Subtotal before discount
- Final total after discount

**get-purchase-record**
```clarity
(get-purchase-record (transaction-id uint))
```
Retrieves a specific purchase record for the caller.

**get-contract-owner**
```clarity
(get-contract-owner)
```
Returns the current contract owner address.

**get-marketplace-stats**
```clarity
(get-marketplace-stats)
```
Provides comprehensive marketplace statistics including total revenue, transaction count, active status, and next IDs.

## Error Codes

### Authorization Errors
- `ERR-UNAUTHORIZED-ACCESS (u100)`: Caller lacks required permissions
- `ERR-INVALID-OWNERSHIP-TRANSFER (u110)`: Invalid ownership transfer attempt

### Product Errors
- `ERR-PRODUCT-ALREADY-EXISTS (u101)`: Product ID already in use
- `ERR-PRODUCT-NOT-FOUND (u102)`: Product ID does not exist
- `ERR-INVALID-PRODUCT-NAME (u111)`: Product name violates length constraints
- `ERR-PRODUCT-NOT-ACTIVE (u113)`: Product is deactivated

### Pricing Errors
- `ERR-INVALID-DISCOUNT-TIER (u103)`: Discount percentage out of range
- `ERR-INVALID-PRICE (u104)`: Price outside acceptable limits
- `ERR-DISCOUNT-NOT-CONFIGURED (u114)`: No discount tier configured

### Transaction Errors
- `ERR-INSUFFICIENT-PAYMENT (u105)`: Payment amount too low
- `ERR-TRANSACTION-FAILED (u107)`: Transaction processing failed
- `ERR-REVENUE-WITHDRAWAL-EXCEEDS-BALANCE (u115)`: Withdrawal exceeds available revenue

### Inventory Errors
- `ERR-INSUFFICIENT-STOCK (u112)`: Not enough inventory available
- `ERR-INVALID-QUANTITY (u106)`: Quantity outside acceptable range

### Marketplace Errors
- `ERR-MARKETPLACE-INACTIVE (u108)`: Marketplace is paused

### Order Errors
- `ERR-EMPTY-ORDER (u109)`: Bulk order contains no items
- `ERR-ORDER-SIZE-LIMIT-EXCEEDED (u116)`: Bulk order exceeds maximum items

### Validation Errors
- `ERR-INVALID-PARAMETER (u117)`: General parameter validation failure

## Usage Examples

### Setting Up a Product with Discount Tiers

```clarity
;; Create a product
(contract-call? .marketplace create-product "Premium Widget" u1000000 u500)
;; Returns: (ok u1)

;; Set discount tiers
(contract-call? .marketplace set-discount-tier u1 u10 u5)   ;; 5% off for 10+ units
(contract-call? .marketplace set-discount-tier u1 u50 u10)  ;; 10% off for 50+ units
(contract-call? .marketplace set-discount-tier u1 u100 u15) ;; 15% off for 100+ units
```

### Making a Purchase

```clarity
;; Calculate price for 75 units (should get 10% discount)
(contract-call? .marketplace calculate-order-price u1 u75)
;; Returns: (ok { unit-price: u1000000, quantity: u75, discount-applied: u10, 
;;                 final-total: u67500000, subtotal: u75000000 })

;; Purchase the product
(contract-call? .marketplace purchase-product u1 u75)
```

### Bulk Order Processing

```clarity
(contract-call? .marketplace purchase-bulk-order 
  (list 
    { product-id: u1, quantity: u50 }
    { product-id: u2, quantity: u25 }
    { product-id: u3, quantity: u10 }
  )
)
```

## Security Considerations

- All administrative functions are protected by owner-only access control
- Marketplace can be paused in emergency situations
- All transactions require sufficient payment before processing
- Stock levels are validated before order confirmation
- Revenue tracking prevents over-withdrawal
- Product and order validation prevents invalid states