;; Volume-Based Discount Marketplace Smart Contract
;; 
;; A decentralized e-commerce platform that enables merchants to create product listings
;; with automatic volume-based pricing tiers. Buyers receive discounts when purchasing
;; in bulk quantities, with real-time inventory management and comprehensive order tracking.
;; Supports both single and multi-item orders with individual discount calculations.

;; Error constants for authorization and access control
(define-constant ERR-UNAUTHORIZED-ACCESS u100)
(define-constant ERR-INVALID-OWNERSHIP-TRANSFER u110)

;; Error constants for product management
(define-constant ERR-PRODUCT-ALREADY-EXISTS u101)
(define-constant ERR-PRODUCT-NOT-FOUND u102)
(define-constant ERR-INVALID-PRODUCT-NAME u111)
(define-constant ERR-PRODUCT-NOT-ACTIVE u113)

;; Error constants for pricing and discounts
(define-constant ERR-INVALID-DISCOUNT-TIER u103)
(define-constant ERR-INVALID-PRICE u104)
(define-constant ERR-DISCOUNT-NOT-CONFIGURED u114)

;; Error constants for transactions and payments
(define-constant ERR-INSUFFICIENT-PAYMENT u105)
(define-constant ERR-TRANSACTION-FAILED u107)
(define-constant ERR-REVENUE-WITHDRAWAL-EXCEEDS-BALANCE u115)

;; Error constants for inventory and stock management
(define-constant ERR-INSUFFICIENT-STOCK u112)
(define-constant ERR-INVALID-QUANTITY u106)

;; Error constants for marketplace state
(define-constant ERR-MARKETPLACE-INACTIVE u108)

;; Error constants for order processing
(define-constant ERR-EMPTY-ORDER u109)
(define-constant ERR-ORDER-SIZE-LIMIT-EXCEEDED u116)

;; Error constants for general validation
(define-constant ERR-INVALID-PARAMETER u117)

;; Product name validation constraints
(define-constant min-product-name-length u1)
(define-constant max-product-name-length u64)

;; Order quantity boundaries
(define-constant min-order-quantity u1)
(define-constant max-order-quantity u1000000)

;; Price range limits in microSTX
(define-constant min-price-microstx u1)
(define-constant max-price-microstx u1000000000)

;; Discount percentage boundaries
(define-constant min-discount-percentage u0)
(define-constant max-discount-percentage u100)
(define-constant no-discount u0)

;; Maximum items allowed in a single bulk order
(define-constant max-items-per-bulk-order u10)

;; Full percentage value for discount calculations
(define-constant full-percent u100)

;; Core product catalog mapping
;; Stores all product information including name, price, inventory, and availability status
(define-map product-catalog
  { product-id: uint }
  {
    name: (string-ascii 64),
    unit-price: uint,
    stock-quantity: uint,
    is-active: bool
  }
)

;; Volume discount tier mapping
;; Links quantity thresholds to discount percentages for bulk purchases
(define-map discount-tiers
  { product-id: uint, min-quantity: uint }
  { 
    discount-percentage: uint,
    is-enabled: bool
  }
)

;; Customer transaction history mapping
;; Records all purchase details including pricing and applied discounts
(define-map purchase-records
  { customer-address: principal, transaction-id: uint }
  {
    product-id: uint,
    quantity: uint,
    total-paid: uint,
    purchase-height: uint,
    applied-discount: uint
  }
)

;; Contract owner with administrative privileges
(define-data-var contract-owner principal tx-sender)

;; Global marketplace operational status
(define-data-var is-marketplace-active bool true)

;; Auto-incrementing product identifier counter
(define-data-var product-id-counter uint u1)

;; Auto-incrementing transaction identifier counter
(define-data-var transaction-id-counter uint u1)

;; Total revenue collected by the marketplace
(define-data-var total-revenue uint u0)

;; Total number of completed purchases
(define-data-var transaction-count uint u0)

;; Checks if a product ID exists in the system
(define-private (is-valid-product-id (product-id uint))
  (and 
    (>= product-id u1) 
    (< product-id (var-get product-id-counter))
  )
)

;; Validates if quantity is within acceptable range
(define-private (is-valid-quantity (quantity uint))
  (and 
    (>= quantity min-order-quantity) 
    (<= quantity max-order-quantity)
  )
)

;; Validates if price is within acceptable range
(define-private (is-valid-price (price uint))
  (and 
    (>= price min-price-microstx) 
    (<= price max-price-microstx)
  )
)

;; Validates if discount percentage is within acceptable range
(define-private (is-valid-discount (discount uint))
  (and
    (>= discount min-discount-percentage)
    (<= discount max-discount-percentage)
  )
)

;; Checks if product name meets length requirements
(define-private (is-valid-product-name (name (string-ascii 64)))
  (and 
    (>= (len name) min-product-name-length) 
    (<= (len name) max-product-name-length)
  )
)

;; Checks if marketplace is currently accepting orders
(define-private (is-marketplace-operational)
  (var-get is-marketplace-active)
)

;; Verifies if caller is the contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender (var-get contract-owner))
)

;; Retrieves complete product information from catalog
(define-read-only (get-product-info (product-id uint))
  (if (is-valid-product-id product-id)
    (map-get? product-catalog { product-id: product-id })
    none
  )
)

;; Retrieves applicable discount tier for a product and quantity
(define-read-only (get-discount-for-quantity (product-id uint) (quantity uint))
  (if (and (is-valid-product-id product-id) (is-valid-quantity quantity))
    (default-to 
      { discount-percentage: no-discount, is-enabled: false }
      (map-get? discount-tiers { 
        product-id: product-id, 
        min-quantity: quantity 
      })
    )
    { discount-percentage: no-discount, is-enabled: false }
  )
)

;; Calculates final price with automatic discount application
(define-read-only (calculate-order-price (product-id uint) (quantity uint))
  (if (and (is-valid-product-id product-id) (is-valid-quantity quantity))
    (let ((product-data (get-product-info product-id)))
      (if (is-some product-data)
        (let ((product (unwrap-panic product-data))
              (price (get unit-price product))
              (discount-info (get-discount-for-quantity product-id quantity))
              (discount-percent (get discount-percentage discount-info))
              (discount-multiplier (- full-percent discount-percent))
              (subtotal (* price quantity))
              (final-price (/ (* subtotal discount-multiplier) full-percent)))
          
          (ok { 
            unit-price: price,
            quantity: quantity,
            discount-applied: discount-percent, 
            final-total: final-price,
            subtotal: subtotal
          })
        )
        (err ERR-PRODUCT-NOT-FOUND)
      )
    )
    (err ERR-INVALID-PARAMETER)
  )
)

;; Retrieves a specific purchase record for the caller
(define-read-only (get-purchase-record (transaction-id uint))
  (map-get? purchase-records { 
    customer-address: tx-sender, 
    transaction-id: transaction-id 
  })
)

;; Returns the current contract owner address
(define-read-only (get-contract-owner)
  (var-get contract-owner)
)

;; Provides comprehensive marketplace statistics
(define-read-only (get-marketplace-stats)
  {
    total-revenue: (var-get total-revenue),
    total-transactions: (var-get transaction-count),
    is-active: (var-get is-marketplace-active),
    next-product-id: (var-get product-id-counter),
    next-transaction-id: (var-get transaction-id-counter)
  }
)

;; Verifies that a product is active and available for purchase
(define-private (ensure-product-active (product-id uint))
  (if (is-valid-product-id product-id)
    (let ((product-data (get-product-info product-id)))
      (if (is-some product-data)
        (let ((product (unwrap-panic product-data)))
          (if (get is-active product)
            (ok true)
            (err ERR-PRODUCT-NOT-ACTIVE)
          )
        )
        (err ERR-PRODUCT-NOT-FOUND)
      )
    )
    (err ERR-INVALID-PARAMETER)
  )
)

;; Verifies sufficient inventory is available for the requested quantity
(define-private (ensure-sufficient-stock (product-id uint) (needed-quantity uint))
  (let ((product-data (get-product-info product-id)))
    (if (is-some product-data)
      (let ((product (unwrap-panic product-data)))
        (if (>= (get stock-quantity product) needed-quantity)
          (ok true)
          (err ERR-INSUFFICIENT-STOCK)
        )
      )
      (err ERR-PRODUCT-NOT-FOUND)
    )
  )
)

;; Creates a new product listing in the marketplace
(define-public (create-product (name (string-ascii 64)) (price uint) (initial-stock uint))
  (begin
    (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED-ACCESS))
    (asserts! (is-marketplace-operational) (err ERR-MARKETPLACE-INACTIVE))
    (asserts! (is-valid-product-name name) (err ERR-INVALID-PRODUCT-NAME))
    (asserts! (is-valid-price price) (err ERR-INVALID-PRICE))
    (asserts! (is-valid-quantity initial-stock) (err ERR-INVALID-QUANTITY))
    
    (let ((new-product-id (var-get product-id-counter)))
      (map-set product-catalog 
        { product-id: new-product-id }
        { 
          name: name,
          unit-price: price,
          stock-quantity: initial-stock,
          is-active: true
        }
      )
      
      (var-set product-id-counter (+ new-product-id u1))
      (ok new-product-id)
    )
  )
)

;; Updates the inventory quantity for an existing product
(define-public (update-stock (product-id uint) (new-stock uint))
  (begin 
    (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED-ACCESS))
    (asserts! (is-marketplace-operational) (err ERR-MARKETPLACE-INACTIVE))
    (asserts! (is-valid-product-id product-id) (err ERR-INVALID-PARAMETER))
    (asserts! (is-valid-quantity new-stock) (err ERR-INVALID-QUANTITY))
    
    (let ((product-data (get-product-info product-id)))
      (if (is-some product-data)
        (let ((product (unwrap-panic product-data)))
          (if (get is-active product)
            (begin
              (map-set product-catalog
                { product-id: product-id }
                (merge product { stock-quantity: new-stock })
              )
              (ok true)
            )
            (err ERR-PRODUCT-NOT-ACTIVE)
          )
        )
        (err ERR-PRODUCT-NOT-FOUND)
      )
    )
  )
)

;; Updates the unit price for an existing product
(define-public (update-price (product-id uint) (new-price uint))
  (begin
    (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED-ACCESS))
    (asserts! (is-marketplace-operational) (err ERR-MARKETPLACE-INACTIVE))
    (asserts! (is-valid-product-id product-id) (err ERR-INVALID-PARAMETER))
    (asserts! (is-valid-price new-price) (err ERR-INVALID-PRICE))
    
    (let ((product-data (get-product-info product-id)))
      (if (is-some product-data)
        (let ((product (unwrap-panic product-data)))
          (if (get is-active product)
            (begin
              (map-set product-catalog
                { product-id: product-id }
                (merge product { unit-price: new-price })
              )
              (ok true)
            )
            (err ERR-PRODUCT-NOT-ACTIVE)
          )
        )
        (err ERR-PRODUCT-NOT-FOUND)
      )
    )
  )
)

;; Deactivates a product listing from the marketplace
(define-public (deactivate-product (product-id uint))
  (begin
    (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED-ACCESS))
    (asserts! (is-marketplace-operational) (err ERR-MARKETPLACE-INACTIVE))
    (asserts! (is-valid-product-id product-id) (err ERR-INVALID-PARAMETER))
    
    (let ((product-data (get-product-info product-id)))
      (if (is-some product-data)
        (let ((product (unwrap-panic product-data)))
          (if (get is-active product)
            (begin
              (map-set product-catalog
                { product-id: product-id }
                (merge product { is-active: false })
              )
              (ok true)
            )
            (err ERR-PRODUCT-NOT-ACTIVE)
          )
        )
        (err ERR-PRODUCT-NOT-FOUND)
      )
    )
  )
)

;; Creates or updates a volume discount tier for a product
(define-public (set-discount-tier 
  (product-id uint) 
  (min-quantity uint) 
  (discount-percent uint))
  (begin
    (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED-ACCESS))
    (asserts! (is-marketplace-operational) (err ERR-MARKETPLACE-INACTIVE))
    (asserts! (is-valid-product-id product-id) (err ERR-INVALID-PARAMETER))
    (asserts! (is-valid-quantity min-quantity) (err ERR-INVALID-QUANTITY))
    (asserts! (is-valid-discount discount-percent) (err ERR-INVALID-DISCOUNT-TIER))
    
    (try! (ensure-product-active product-id))
    
    (map-set discount-tiers
      { product-id: product-id, min-quantity: min-quantity }
      { discount-percentage: discount-percent, is-enabled: true }
    )
    
    (ok true)
  )
)

;; Removes a volume discount tier for a product
(define-public (remove-discount-tier (product-id uint) (min-quantity uint))
  (begin
    (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED-ACCESS))
    (asserts! (is-marketplace-operational) (err ERR-MARKETPLACE-INACTIVE))
    (asserts! (is-valid-product-id product-id) (err ERR-INVALID-PARAMETER))
    (asserts! (is-valid-quantity min-quantity) (err ERR-INVALID-QUANTITY))
    
    (map-delete discount-tiers 
      { product-id: product-id, min-quantity: min-quantity })
    
    (ok true)
  )
)

;; Processes a single product purchase with automatic discount calculation
(define-public (purchase-product (product-id uint) (quantity uint))
  (begin
    (asserts! (is-marketplace-operational) (err ERR-MARKETPLACE-INACTIVE))
    (asserts! (is-valid-product-id product-id) (err ERR-INVALID-PARAMETER))
    (asserts! (is-valid-quantity quantity) (err ERR-INVALID-QUANTITY))
    
    (try! (ensure-product-active product-id))
    (try! (ensure-sufficient-stock product-id quantity))
    
    (let ((product-data (get-product-info product-id)))
      (if (is-some product-data)
        (let ((product (unwrap-panic product-data))
              (price-calc (calculate-order-price product-id quantity)))
          
          (if (is-ok price-calc)
            (let ((pricing (unwrap-panic price-calc))
                  (payment-amount (get final-total pricing))
                  (txn-id (var-get transaction-id-counter))
                  (current-stock (get stock-quantity product)))
              
              (try! (stx-transfer? payment-amount tx-sender (var-get contract-owner)))
              
              (map-set product-catalog
                { product-id: product-id }
                (merge product { stock-quantity: (- current-stock quantity) })
              )
              
              (map-set purchase-records
                { customer-address: tx-sender, transaction-id: txn-id }
                {
                  product-id: product-id,
                  quantity: quantity,
                  total-paid: payment-amount,
                  purchase-height: block-height,
                  applied-discount: (get discount-applied pricing)
                }
              )
              
              (var-set total-revenue (+ (var-get total-revenue) payment-amount))
              (var-set transaction-count (+ (var-get transaction-count) u1))
              (var-set transaction-id-counter (+ txn-id u1))
              
              (ok {
                transaction-id: txn-id,
                product-id: product-id,
                product-name: (get name product),
                quantity: quantity,
                amount-paid: payment-amount,
                discount: (get discount-applied pricing),
                remaining-stock: (- current-stock quantity)
              })
            )
            (err ERR-TRANSACTION-FAILED)
          )
        )
        (err ERR-PRODUCT-NOT-FOUND)
      )
    )
  )
)

;; Processes a single item within a multi-product order
(define-private (process-order-item
  (item { product-id: uint, quantity: uint })
  (txn-id uint))
  
  (let ((prod-id (get product-id item))
        (qty (get quantity item)))
    
    (if (and 
          (is-valid-product-id prod-id)
          (is-valid-quantity qty))
      
      (let ((product-data (get-product-info prod-id)))
        (if (is-some product-data)
          (let ((product (unwrap-panic product-data))
                (price-calc (calculate-order-price prod-id qty)))
            
            (if (is-ok price-calc)
              (let ((pricing (unwrap-panic price-calc))
                    (prod-name (get name product))
                    (current-stock (get stock-quantity product))
                    (payment (get final-total pricing))
                    (discount (get discount-applied pricing)))
                
                (map-set product-catalog
                  { product-id: prod-id }
                  (merge product { stock-quantity: (- current-stock qty) })
                )
                
                (map-set purchase-records
                  { customer-address: tx-sender, transaction-id: txn-id }
                  {
                    product-id: prod-id,
                    quantity: qty,
                    total-paid: payment,
                    purchase-height: block-height,
                    applied-discount: discount
                  }
                )
                
                (var-set total-revenue (+ (var-get total-revenue) payment))
                (var-set transaction-count (+ (var-get transaction-count) u1))
                
                {
                  transaction-id: txn-id,
                  product-id: prod-id,
                  product-name: prod-name,
                  quantity: qty,
                  amount-paid: payment,
                  discount: discount
                }
              )
              {
                transaction-id: u0,
                product-id: u0,
                product-name: "",
                quantity: u0,
                amount-paid: u0,
                discount: u0
              }
            )
          )
          {
            transaction-id: u0,
            product-id: u0,
            product-name: "",
            quantity: u0,
            amount-paid: u0,
            discount: u0
          }
        )
      )
      {
        transaction-id: u0,
        product-id: u0,
        product-name: "",
        quantity: u0,
        amount-paid: u0,
        discount: u0
      }
    )
  )
)

;; Calculates the total cost for all items in a multi-product order
(define-private (calculate-bulk-order-total
  (items (list 10 { product-id: uint, quantity: uint })))
  
  (fold add-item-cost items u0)
)

;; Adds an individual item's cost to the running total
(define-private (add-item-cost
  (item { product-id: uint, quantity: uint })
  (running-total uint))
  
  (if (and 
        (is-valid-product-id (get product-id item))
        (is-valid-quantity (get quantity item)))
    (let ((prod-id (get product-id item))
          (qty (get quantity item)))
      
      (let ((price-calc (calculate-order-price prod-id qty)))
        (if (is-ok price-calc)
          (let ((pricing (unwrap-panic price-calc))
                (item-total (get final-total pricing)))
            (+ running-total item-total))
          running-total
        )
      )
    )
    running-total
  )
)

;; Validates that all items in a bulk order can be fulfilled
(define-private (validate-bulk-order
  (items (list 10 { product-id: uint, quantity: uint })))
  
  (fold check-item-valid items true)
)

;; Checks if an individual item is valid and can be fulfilled
(define-private (check-item-valid
  (item { product-id: uint, quantity: uint })
  (all-valid bool))
  
  (if (not all-valid)
    false
    (if (and 
          (is-valid-product-id (get product-id item))
          (is-valid-quantity (get quantity item)))
      (let ((prod-id (get product-id item))
            (qty (get quantity item)))
        
        (let ((product-data (get-product-info prod-id)))
          (if (is-some product-data)
            (let ((product (unwrap-panic product-data))
                  (stock (get stock-quantity product))
                  (active (get is-active product)))
              
              (if (and active (>= stock qty))
                (let ((price-calc (calculate-order-price prod-id qty)))
                  (is-ok price-calc)
                )
                false
              )
            )
            false
          )
        )
      )
      false
    )
  )
)

;; Processes all items in a bulk order with sequential transaction IDs
(define-private (process-bulk-order-items
  (items (list 10 { product-id: uint, quantity: uint }))
  (start-txn-id uint))
  
  (fold process-item-with-id 
        items 
        { 
          current-id: start-txn-id, 
          processed: (list)
        })
)

;; Processes an item with an auto-incremented transaction ID
(define-private (process-item-with-id
  (item { product-id: uint, quantity: uint })
  (context { 
    current-id: uint, 
    processed: (list 10 { 
      transaction-id: uint, 
      product-id: uint, 
      product-name: (string-ascii 64), 
      quantity: uint, 
      amount-paid: uint, 
      discount: uint 
    })
  }))
  
  (let ((txn-id (get current-id context))
        (existing (get processed context))
        (result (process-order-item item txn-id)))
    
    {
      current-id: (+ txn-id u1),
      processed: (default-to 
                   existing
                   (as-max-len? 
                     (append existing result)
                     u10))
    }
  )
)

;; Executes a multi-product purchase in a single transaction
(define-public (purchase-bulk-order 
  (items (list 10 { product-id: uint, quantity: uint })))
  (begin
    (asserts! (is-marketplace-operational) (err ERR-MARKETPLACE-INACTIVE))
    (asserts! (> (len items) u0) (err ERR-EMPTY-ORDER))
    (asserts! (<= (len items) max-items-per-bulk-order) (err ERR-ORDER-SIZE-LIMIT-EXCEEDED))
    
    (asserts! (validate-bulk-order items) (err ERR-TRANSACTION-FAILED))
    
    (let ((total-payment (calculate-bulk-order-total items)))
      (try! (stx-transfer? total-payment tx-sender (var-get contract-owner)))
      
      (let ((start-txn-id (var-get transaction-id-counter))
            (result (process-bulk-order-items items start-txn-id)))
        
        (var-set transaction-id-counter (+ start-txn-id (len items)))
        
        (ok { 
          total-paid: total-payment,
          item-count: (len items),
          items: (get processed result),
          success: true
        })
      )
    )
  )
)

;; Transfers contract ownership to a new administrator
(define-public (transfer-ownership (new-owner principal))
  (begin
    (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED-ACCESS))
    (asserts! (not (is-eq new-owner tx-sender)) (err ERR-INVALID-OWNERSHIP-TRANSFER))
    (var-set contract-owner new-owner)
    (ok true)
  )
)

;; Suspends all marketplace operations temporarily
(define-public (pause-marketplace)
  (begin
    (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED-ACCESS))
    (var-set is-marketplace-active false)
    (ok true)
  )
)

;; Resumes marketplace operations after suspension
(define-public (resume-marketplace)
  (begin
    (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED-ACCESS))
    (var-set is-marketplace-active true)
    (ok true)
  )
)

;; Withdraws accumulated revenue to the contract owner
(define-public (withdraw-revenue (amount uint))
  (begin
    (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED-ACCESS))
    (asserts! (is-valid-price amount) (err ERR-INVALID-PRICE))
    (asserts! (<= amount (var-get total-revenue)) (err ERR-REVENUE-WITHDRAWAL-EXCEEDS-BALANCE))
    
    (try! (stx-transfer? amount (var-get contract-owner) tx-sender))
    (var-set total-revenue (- (var-get total-revenue) amount))
    (ok true)
  )
)