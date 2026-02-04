/// # Seal Pay-to-Read - Payment-Gated Access Control
///
/// This module demonstrates a payment-based access control system for Seal's
/// Identity-Based Encryption (IBE). Content creators can monetize encrypted files
/// by requiring payment before buyers receive decryption capabilities.
///
/// ## Architecture
///
/// **SealPayStation (Shared Object)**: The core payment gateway that anyone can interact with.
/// Being a shared object allows concurrent payments without contention. Each station has:
/// - A price (in any coin type)
/// - A beneficiary who can withdraw funds
/// - An accumulated balance from all payments
///
/// **PayStationTicket (Owned Object)**: Given to the beneficiary upon station creation.
/// Enables easy discovery of owned stations via on-chain queries.
///
/// **ObjectIdDecryptionCapability**: Issued when payment is received (or granted for free).
/// The capability's seal_id matches the pay station's ID, linking payment to decryption rights.
///
/// ## Economic Model
///
/// - **No Escrow**: Payments go directly to station balance (no third party)
/// - **Withdrawal**: Beneficiary can withdraw at any time
/// - **Exact Payment**: Only the required amount is split from the payer's coin
/// - **No Refunds**: Payment is final (capability is immediately created)
/// - **Promotional Access**: Beneficiary can grant free capabilities (e.g., for marketing)
/// - **Price Updates**: Beneficiary can change the price at any time
/// - **Ownership Transfer**: Beneficiary can transfer station ownership to a new address
///
/// ## Workflow
///
/// 1. **Create Pay Station**: Content creator deploys a station with their price
/// 2. **Encrypt Content**: Creator encrypts file using station ID as seal_id
/// 3. **Pay for Access**: Buyers pay the station and receive capability
/// 4. **Grant Access** (Optional): Beneficiary gives free access to specific addresses
/// 5. **Decrypt Content**: Capability owners use Seal SDK to decrypt
/// 6. **Withdraw Funds**: Beneficiary collects accumulated payments
///
/// ## Integration with Seal
///
/// The pay station's object ID becomes the seal_id for encryption:
/// ```
/// // Content creator side:
/// station_id = create_pay_station(...);
/// seal_id = station_id; // Use this with Seal SDK to encrypt
///
/// // Buyer side:
/// capability = pay_for_access(station, payment, ...);
/// seal_id = get_seal_id(capability); // Same as station_id
/// // Use seal_id with Seal SDK to decrypt
/// ```
module seal_object_id_capability::seal_pay_id_capability {
    use sui::coin::{Self, Coin};
    use sui::balance::{Self, Balance};
    use sui::event;
    use seal_object_id_capability::seal_object_id_capability;

    // ==================== Error Codes ====================

    /// Insufficient payment amount
    const EInsufficientPayment: u64 = 0;
    /// Not authorized (not the beneficiary)
    const ENotBeneficiary: u64 = 1;
    /// Ticket does not match the pay station
    const ETicketMismatch: u64 = 2;

    // ==================== Objects ====================

    /// SealPayStation - A pay-to-read station for content access
    ///
    /// **Shared Object**: Allows concurrent payments from multiple users without contention.
    /// The station acts as both a payment gateway and an access control mechanism.
    ///
    /// **Generic COINTYPE**: Can accept any coin type (SUI, USDC, etc.), specified at creation.
    /// All payments and withdrawals must use the same coin type.
    ///
    /// **Object ID = Seal ID**: The station's unique object ID serves as the seal_id for
    /// Seal encryption. Content encrypted with this seal_id can only be decrypted by
    /// those who have paid (or been granted) a capability for this station.
    ///
    /// **Fields**:
    /// - `id`: Unique identifier (also used as seal_id for encryption)
    /// - `beneficiary`: Address authorized to withdraw funds, grant access, and manage station
    /// - `total_payments`: Running counter of payments received (for analytics)
    /// - `amount`: Required payment in COINTYPE (e.g., 1_000_000_000 = 1 SUI)
    /// - `balance`: Accumulated payments awaiting withdrawal
    public struct SealPayStation<phantom COINTYPE> has key {
        id: UID,
        beneficiary: address,
        total_payments: u64,
        amount: u64,
        balance: Balance<COINTYPE>,
    }

    /// PayStationTicket - Proof of ownership of a pay station
    ///
    /// **Purpose**: Enables efficient discovery of owned pay stations via on-chain queries.
    /// Without this ticket, the beneficiary would need to search all SealPayStation objects
    /// or track station IDs off-chain.
    ///
    /// **One-to-One**: Each ticket corresponds to exactly one pay station.
    /// The ticket is created atomically with the station and transferred to beneficiary.
    ///
    /// **Required for Admin Operations**: The ticket must be provided when calling
    /// `delete_pay_station` or `update_beneficiary`. This ensures only the ticket
    /// holder (typically the beneficiary) can perform these operations.
    ///
    /// **Fields**:
    /// - `id`: Unique ticket identifier
    /// - `station_id`: Points to the associated SealPayStation
    public struct PayStationTicket has key, store {
        id: UID,
        station_id: ID,
    }

    // ==================== Events ====================
    //
    // Events enable off-chain indexing and monitoring. Use these for:
    // - Building user dashboards (track owned stations, payments received)
    // - Analytics (revenue tracking, conversion rates)
    // - Notifications (alert beneficiary when payment received)
    // - Auditing (complete payment history on-chain)

    /// Emitted when a new pay station is created
    ///
    /// **Use Cases**:
    /// - Index all pay stations for marketplace discovery
    /// - Track creator's published stations
    /// - Monitor total stations deployed
    ///
    /// **Fields**:
    /// - `station_id`: The newly created station (use for lookups)
    /// - `ticket_id`: The beneficiary's ticket (for ownership tracking)
    /// - `beneficiary`: Who can withdraw funds from this station
    /// - `amount`: Required payment amount in COINTYPE base units
    public struct PayStationCreated has copy, drop {
        station_id: ID,
        ticket_id: ID,
        beneficiary: address,
        amount: u64,
    }

    /// Emitted when a user pays for access
    ///
    /// **Use Cases**:
    /// - Revenue tracking for beneficiary
    /// - User purchase history
    /// - Analytics on pricing effectiveness
    /// - Capability issuance audit trail
    ///
    /// **Fields**:
    /// - `station_id`: Which station was paid
    /// - `payer`: Who made the payment (received the capability)
    /// - `amount`: The exact required payment amount taken from the payer's coin
    /// - `payment_number`: Running total of payments (counter value after this payment)
    public struct PaymentReceived has copy, drop {
        station_id: ID,
        payer: address,
        amount: u64,
        payment_number: u64,
    }

    /// Emitted when beneficiary withdraws funds
    ///
    /// **Use Cases**:
    /// - Track beneficiary earnings withdrawal history
    /// - Monitor station balance changes
    /// - Financial reporting and accounting
    ///
    /// **Fields**:
    /// - `station_id`: Which station funds were withdrawn from
    /// - `beneficiary`: Who withdrew (the current beneficiary)
    /// - `amount`: How much was withdrawn (entire balance)
    public struct FundsWithdrawn has copy, drop {
        station_id: ID,
        beneficiary: address,
        amount: u64,
    }

    /// Emitted when beneficiary grants free access to a recipient
    ///
    /// **Use Cases**:
    /// - Track promotional access grants
    /// - Monitor gifted capabilities
    /// - Differentiate paid vs granted access in analytics
    ///
    /// **Fields**:
    /// - `station_id`: Which station capability was granted for
    /// - `beneficiary`: Who granted the access
    /// - `recipient`: Who received the free capability
    public struct AccessGranted has copy, drop {
        station_id: ID,
        beneficiary: address,
        recipient: address,
    }

    /// Emitted when a pay station is deleted
    ///
    /// **Use Cases**:
    /// - Track station lifecycle (creation to deletion)
    /// - Monitor remaining balance at time of deletion
    ///
    /// **Fields**:
    /// - `station_id`: Which station was deleted
    /// - `beneficiary`: Who deleted it (the current beneficiary)
    /// - `remaining_balance`: Balance transferred to beneficiary upon deletion
    public struct PayStationDeleted has copy, drop {
        station_id: ID,
        beneficiary: address,
        remaining_balance: u64,
    }

    /// Emitted when a station's price is updated
    ///
    /// **Fields**:
    /// - `station_id`: Which station was updated
    /// - `old_amount`: Previous price
    /// - `new_amount`: New price
    public struct PriceUpdated has copy, drop {
        station_id: ID,
        old_amount: u64,
        new_amount: u64,
    }

    /// Emitted when a station's beneficiary is changed
    ///
    /// **Fields**:
    /// - `station_id`: Which station was updated
    /// - `old_beneficiary`: Previous beneficiary address
    /// - `new_beneficiary`: New beneficiary address
    public struct BeneficiaryUpdated has copy, drop {
        station_id: ID,
        old_beneficiary: address,
        new_beneficiary: address,
    }

    // ==================== Public Functions ====================

    /// Create a new SealPayStation (shared object)
    ///
    /// **Anyone can create**: No special permissions required. Call this to set up
    /// a new pay-to-read access point for your content.
    ///
    /// **Shared Object Pattern**: The station is created as a shared object, allowing
    /// concurrent payments from multiple users without lock contention. This is critical
    /// for scalability when many users want to purchase access simultaneously.
    ///
    /// **Station ID = Seal ID**: After creating the station, use its object ID as the
    /// seal_id when encrypting your content with Seal SDK. Anyone who pays this station
    /// will receive a capability with that same seal_id, granting decryption rights.
    ///
    /// **Ticket for Discovery**: A PayStationTicket is transferred to the beneficiary,
    /// enabling easy queries like "show me all my pay stations" without scanning the
    /// entire blockchain.
    ///
    /// **Parameters**:
    /// - `beneficiary`: Address that can withdraw funds and grant free access (can be changed later via `update_beneficiary`)
    /// - `amount`: Required payment in COINTYPE base units (e.g., 1_000_000_000 MIST = 1 SUI). Can be changed later via `update_price`
    /// - `ctx`: Transaction context
    ///
    /// **Emits**: PayStationCreated event with station_id, ticket_id, beneficiary, and amount
    ///
    /// **Usage**:
    /// ```
    /// // Create a station requiring 1 SUI payment
    /// create_pay_station<SUI>(
    ///     @0xABCD,              // Beneficiary address
    ///     1_000_000_000,        // 1 SUI in MIST
    ///     ctx
    /// );
    ///
    /// // Create a station requiring 5 USDC payment (assuming 6 decimals)
    /// create_pay_station<USDC>(
    ///     @0xABCD,              // Beneficiary address
    ///     5_000_000,            // 5 USDC
    ///     ctx
    /// );
    /// ```
    ///
    /// **Post-Creation Steps**:
    /// 1. Note the station_id from the PayStationCreated event
    /// 2. Encrypt your content using station_id as the seal_id (via Seal SDK)
    /// 3. Distribute the encrypted file and station_id to potential buyers
    /// 4. Buyers pay the station and receive capabilities to decrypt
    public fun create_pay_station<COINTYPE>(
        beneficiary: address,
        amount: u64,
        ctx: &mut TxContext
    ) {
        let station_id = object::new(ctx);
        let station_id_bytes = object::uid_to_inner(&station_id);
        
        let station = SealPayStation<COINTYPE> {
            id: station_id,
            beneficiary,
            total_payments: 0,
            amount,
            balance: balance::zero(),
        };
        
        // Create ticket for beneficiary to track their pay station
        let ticket_id = object::new(ctx);
        let ticket = PayStationTicket {
            id: ticket_id,
            station_id: station_id_bytes,
        };
        
        event::emit(PayStationCreated {
            station_id: station_id_bytes,
            ticket_id: object::uid_to_inner(&ticket.id),
            beneficiary,
            amount,
        });
        
        transfer::share_object(station);
        transfer::transfer(ticket, beneficiary);
    }

    /// Delete a pay station and its ticket, transferring remaining balance to beneficiary
    ///
    /// **Authorization**: Only the station's beneficiary can delete it. The caller must
    /// also provide the matching PayStationTicket, which is consumed along with the station.
    ///
    /// **Consumes Both Objects**: The station and ticket are taken by value and destroyed.
    /// After deletion, neither exists on-chain. Any existing capabilities remain valid for
    /// decryption but no new capabilities can be issued.
    ///
    /// **Balance Transfer**: Any remaining balance is converted to a coin and transferred
    /// to the beneficiary. If the balance is zero, it is simply destroyed.
    ///
    /// **Parameters**:
    /// - `station`: The pay station to delete (taken by value, consumed)
    /// - `ticket`: The matching PayStationTicket (taken by value, consumed)
    /// - `ctx`: Transaction context (sender must be beneficiary)
    ///
    /// **Aborts**:
    /// - `ENotBeneficiary` if `ctx.sender() != station.beneficiary`
    /// - `ETicketMismatch` if ticket doesn't match the station
    ///
    /// **Emits**: PayStationDeleted event with station_id, beneficiary, and remaining balance
    public fun delete_pay_station<COINTYPE>(
        station: SealPayStation<COINTYPE>,
        ticket: PayStationTicket,
        ctx: &mut TxContext
    ) {
        assert!(ctx.sender() == station.beneficiary, ENotBeneficiary);
        assert!(ticket.station_id == object::id(&station), ETicketMismatch);

        let SealPayStation { id, beneficiary, total_payments: _, amount: _, balance } = station;
        let PayStationTicket { id: ticket_id, station_id: _ } = ticket;

        let remaining = balance::value(&balance);

        event::emit(PayStationDeleted {
            station_id: object::uid_to_inner(&id),
            beneficiary,
            remaining_balance: remaining,
        });

        // Transfer remaining balance to beneficiary (if any)
        if (remaining > 0) {
            let coin = coin::from_balance(balance, ctx);
            transfer::public_transfer(coin, beneficiary);
        } else {
            balance::destroy_zero(balance);
        };

        object::delete(id);
        object::delete(ticket_id);
    }

    /// Update the price of a pay station (beneficiary only)
    ///
    /// **Parameters**:
    /// - `station`: Mutable reference to the pay station
    /// - `new_amount`: New price in COINTYPE base units
    /// - `ctx`: Transaction context (sender must be beneficiary)
    ///
    /// **Aborts**: If `ctx.sender() != station.beneficiary` (ENotBeneficiary)
    ///
    /// **Emits**: PriceUpdated event with station_id, old and new amounts
    public fun update_price<COINTYPE>(
        station: &mut SealPayStation<COINTYPE>,
        new_amount: u64,
        ctx: &mut TxContext
    ) {
        assert!(ctx.sender() == station.beneficiary, ENotBeneficiary);

        let old_amount = station.amount;
        station.amount = new_amount;

        event::emit(PriceUpdated {
            station_id: object::id(station),
            old_amount,
            new_amount,
        });
    }

    /// Transfer beneficiary rights to a new address (current beneficiary only)
    ///
    /// **Authorization**: Only the current beneficiary can transfer ownership. The
    /// PayStationTicket must be provided and is transferred to the new beneficiary
    /// for station discovery.
    ///
    /// **Parameters**:
    /// - `station`: Mutable reference to the pay station
    /// - `ticket`: The PayStationTicket (transferred to new beneficiary)
    /// - `new_beneficiary`: Address of the new beneficiary
    /// - `ctx`: Transaction context (sender must be current beneficiary)
    ///
    /// **Aborts**:
    /// - `ENotBeneficiary` if `ctx.sender() != station.beneficiary`
    /// - `ETicketMismatch` if ticket doesn't match the station
    ///
    /// **Emits**: BeneficiaryUpdated event with station_id, old and new beneficiary
    public fun update_beneficiary<COINTYPE>(
        station: &mut SealPayStation<COINTYPE>,
        ticket: PayStationTicket,
        new_beneficiary: address,
        ctx: &mut TxContext
    ) {
        assert!(ctx.sender() == station.beneficiary, ENotBeneficiary);
        assert!(ticket.station_id == object::id(station), ETicketMismatch);

        let old_beneficiary = station.beneficiary;
        station.beneficiary = new_beneficiary;

        event::emit(BeneficiaryUpdated {
            station_id: object::id(station),
            old_beneficiary,
            new_beneficiary,
        });

        // Transfer ticket to the new beneficiary
        transfer::public_transfer(ticket, new_beneficiary);
    }

    /// Pay for access to encrypted content
    ///
    /// **Payment Processing**: Splits exactly `station.amount` from the provided coin
    /// and adds it to the station's balance. The remainder stays in the user's coin.
    /// This is more convenient than requiring users to manually split coins before calling.
    ///
    /// **Capability Issuance**: Upon successful payment, a new ObjectIdDecryptionCapability
    /// is created and returned. This capability's seal_id matches the pay station's ID,
    /// granting decryption rights for content encrypted with that seal_id.
    ///
    /// **Immediate Transfer**: The capability is returned to the caller (transaction sender),
    /// not automatically transferred to another address. If purchasing for someone else,
    /// you'll need to transfer it in a subsequent transaction.
    ///
    /// **No Refunds**: Once paid, the capability is issued immediately and payment is
    /// final. There's no built-in refund mechanism.
    ///
    /// **Parameters**:
    /// - `station`: Mutable reference to the pay station (shared object)
    /// - `payment`: Mutable reference to coin with at least `station.amount` value
    /// - `ctx`: Transaction context (sender receives capability)
    ///
    /// **Returns**: ObjectIdDecryptionCapability with seal_id = station's object ID
    ///
    /// **Aborts**: If `coin::value(payment) < station.amount` (EInsufficientPayment)
    ///
    /// **Emits**: PaymentReceived event with station_id, payer address, and amount paid
    ///
    /// **Usage**:
    /// ```
    /// // 1. Look up the station by ID
    /// let station = /* get shared SealPayStation<SUI> */;
    ///
    /// // 2. Pay directly from your coin (no manual splitting needed)
    /// let capability = seal_pay_id_capability::pay_for_access(
    ///     &mut station,
    ///     &mut my_sui_coin,  // Mutable reference - only required amount is taken
    ///     ctx
    /// );
    ///
    /// // 3. Extract seal_id for Seal SDK
    /// let seal_id = seal_object_id_capability::get_seal_id(&capability);
    ///
    /// // 4. Keep capability (needed for decryption)
    /// transfer::public_transfer(capability, tx_context::sender(ctx));
    ///
    /// // Note: my_sui_coin now has (original_value - station.amount) remaining
    /// ```
    ///
    /// **Comparison to Old Pattern**:
    /// ```
    /// // Old: Required manual coin splitting
    /// let payment_coin = coin::split(&mut my_coin, price, ctx);
    /// let cap = pay_for_access(&mut station, payment_coin, ctx);
    ///
    /// // New: Automatic splitting inside the function
    /// let cap = pay_for_access(&mut station, &mut my_coin, ctx);
    /// ```
    public fun pay_for_access<COINTYPE>(
        station: &mut SealPayStation<COINTYPE>,
        payment: &mut Coin<COINTYPE>,
        ctx: &mut TxContext
    ): seal_object_id_capability::ObjectIdDecryptionCapability {
        // Verify sufficient balance
        let available = coin::value(payment);
        assert!(available >= station.amount, EInsufficientPayment);

        // Split exact required amount from user's coin
        let payment_coin = coin::split(payment, station.amount, ctx);

        // Add payment to station balance
        let payment_balance = coin::into_balance(payment_coin);
        balance::join(&mut station.balance, payment_balance);

        // Increment payment counter
        station.total_payments = station.total_payments + 1;

        // Create capability for the payer associated with this pay station
        let capability = seal_object_id_capability::create_capability(
            &mut station.id,
            ctx
        );

        event::emit(PaymentReceived {
            station_id: object::id(station),
            payer: ctx.sender(),
            amount: station.amount,
            payment_number: station.total_payments,
        });

        capability
    }

    /// Grant free access to a specific recipient (beneficiary only)
    ///
    /// **Authorization**: Only the station's beneficiary can call this function.
    /// This is enforced by checking `ctx.sender() == station.beneficiary`.
    ///
    /// **Free Capability**: Creates the same ObjectIdDecryptionCapability that
    /// `pay_for_access` would return, but without requiring payment. The capability
    /// grants identical decryption rights.
    ///
    /// **Automatic Transfer**: Unlike `pay_for_access`, this function automatically
    /// transfers the capability to the recipient. The beneficiary doesn't keep it.
    ///
    /// **Use Cases**:
    /// - **Promotional Access**: Give free trials to influencers or early adopters
    /// - **Team Members**: Grant access to collaborators or employees
    /// - **Rewards**: Give access as a prize or reward
    /// - **Recovery**: Re-issue capability if user lost theirs
    /// - **Bundle Deals**: Create custom payment logic off-chain, then grant access
    ///
    /// **No Balance Impact**: Station balance is unaffected. This doesn't deduct or
    /// add any funds.
    ///
    /// **Parameters**:
    /// - `station`: Mutable reference to the pay station (shared object)
    /// - `recipient`: Address to receive the free capability
    /// - `ctx`: Transaction context (sender must be beneficiary)
    ///
    /// **Aborts**: If `ctx.sender() != station.beneficiary` (ENotBeneficiary)
    ///
    /// **Emits**: AccessGranted event with station_id, beneficiary, and recipient
    ///
    /// **Usage**:
    /// ```
    /// // Beneficiary grants free access to a user
    /// seal_pay_id_capability::grant_access(
    ///     &mut station,
    ///     @0xRecipientAddress,
    ///     ctx
    /// );
    /// // Recipient now owns a capability and can decrypt
    /// ```
    ///
    /// **Security Note**: There's no limit on how many free capabilities can be granted.
    /// The beneficiary could grant unlimited access, which may or may not align with
    /// their content monetization strategy.
    public fun grant_access<COINTYPE>(
        station: &mut SealPayStation<COINTYPE>,
        recipient: address,
        ctx: &mut TxContext
    ) {
        // Verify caller is the beneficiary
        assert!(ctx.sender() == station.beneficiary, ENotBeneficiary);

        // Create capability for the recipient associated with this pay station
        let capability = seal_object_id_capability::create_capability(
            &mut station.id,
            ctx
        );

        event::emit(AccessGranted {
            station_id: object::id(station),
            beneficiary: ctx.sender(),
            recipient,
        });

        // Transfer capability to the recipient
        transfer::public_transfer(capability, recipient);
    }

    /// Withdraw collected funds (beneficiary only)
    ///
    /// **Authorization**: Only the station's current beneficiary can call this function.
    ///
    /// **Full Withdrawal**: Withdraws the ENTIRE accumulated balance. There's no
    /// partial withdrawal function - it's all or nothing. If you want to leave
    /// funds in the station, you'll need to send some back after withdrawing.
    ///
    /// **Station Still Operational**: After withdrawal, the station continues to
    /// function normally. New payments accumulate in the balance, and the beneficiary
    /// can withdraw again later.
    ///
    /// **No Minimum**: Can withdraw any amount, even 0 (though this is pointless).
    /// The function doesn't require a minimum balance threshold.
    ///
    /// **Gas Consideration**: The beneficiary pays gas to withdraw. If the balance
    /// is very small, gas costs might exceed the withdrawal amount. Plan accordingly.
    ///
    /// **Parameters**:
    /// - `station`: Mutable reference to the pay station (shared object)
    /// - `ctx`: Transaction context (sender must be beneficiary)
    ///
    /// **Returns**: Coin<COINTYPE> containing the entire withdrawn balance
    ///
    /// **Aborts**: If `ctx.sender() != station.beneficiary` (ENotBeneficiary)
    ///
    /// **Emits**: FundsWithdrawn event with station_id, beneficiary, and amount withdrawn
    ///
    /// **Usage**:
    /// ```
    /// // Beneficiary withdraws all funds
    /// let earnings = seal_pay_id_capability::withdraw<SUI>(
    ///     &mut station,
    ///     ctx
    /// );
    ///
    /// // earnings is a Coin<SUI> that beneficiary now owns
    /// // Can transfer to an address or merge with another coin
    /// transfer::public_transfer(earnings, tx_context::sender(ctx));
    /// ```
    ///
    /// **Pattern for Partial Withdrawal**:
    /// ```
    /// // If you want to withdraw only some funds:
    /// let total = seal_pay_id_capability::withdraw<SUI>(&mut station, ctx);
    /// let to_keep = coin::value(&total) / 2; // Keep half
    /// let mut keep_coin = coin::split(&mut total, to_keep, ctx);
    ///
    /// // Send half back to station by paying and burning capability
    /// let cap = seal_pay_id_capability::pay_for_access(&mut station, &mut keep_coin, ctx);
    /// seal_object_id_capability::burn_capability(cap);
    ///
    /// // keep_coin now has 0 value, destroy or merge it
    /// // Keep the other half
    /// transfer::public_transfer(total, tx_context::sender(ctx));
    /// ```
    public fun withdraw<COINTYPE>(
        station: &mut SealPayStation<COINTYPE>,
        ctx: &mut TxContext
    ): Coin<COINTYPE> {
        // Verify caller is the beneficiary
        assert!(ctx.sender() == station.beneficiary, ENotBeneficiary);

        // Withdraw entire balance
        let amount = balance::value(&station.balance);
        let withdrawn_balance = balance::split(&mut station.balance, amount);

        event::emit(FundsWithdrawn {
            station_id: object::id(station),
            beneficiary: ctx.sender(),
            amount,
        });

        coin::from_balance(withdrawn_balance, ctx)
    }

    // ==================== View Functions ====================
    //
    // These read-only functions allow querying station state without modifying it.
    // Useful for UI display, validation before transactions, and off-chain indexing.

    /// Get the required payment amount for a station
    ///
    /// Returns the amount in COINTYPE base units (e.g., MIST for SUI).
    /// To convert to whole units: `amount / 1_000_000_000` for SUI (9 decimals).
    ///
    /// **Parameters**:
    /// - `station`: Reference to the pay station
    ///
    /// **Returns**: Required payment amount in base units
    ///
    /// **Example**:
    /// ```
    /// let price_mist = get_amount(&station);
    /// // If price_mist == 1_000_000_000, that's 1.0 SUI
    /// ```
    public fun get_amount<COINTYPE>(station: &SealPayStation<COINTYPE>): u64 {
        station.amount
    }

    /// Get the beneficiary address of a station
    ///
    /// The beneficiary has special privileges:
    /// 1. Can withdraw all accumulated funds
    /// 2. Can grant free access capabilities to any address
    /// 3. Can update the price via `update_price`
    /// 4. Can transfer ownership via `update_beneficiary`
    /// 5. Can delete the station via `delete_pay_station`
    ///
    /// **Parameters**:
    /// - `station`: Reference to the pay station
    ///
    /// **Returns**: The beneficiary's address
    public fun get_beneficiary<COINTYPE>(station: &SealPayStation<COINTYPE>): address {
        station.beneficiary
    }

    /// Get the current accumulated balance of a station
    ///
    /// Returns the total of all payments received minus any withdrawals.
    /// The beneficiary can withdraw this entire balance at any time.
    ///
    /// **Parameters**:
    /// - `station`: Reference to the pay station
    ///
    /// **Returns**: Current balance in COINTYPE base units
    ///
    /// **Example**:
    /// ```
    /// let balance_mist = get_balance(&station);
    /// // If balance_mist == 5_000_000_000, that's 5.0 SUI available to withdraw
    /// ```
    public fun get_balance<COINTYPE>(station: &SealPayStation<COINTYPE>): u64 {
        balance::value(&station.balance)
    }

    /// Get the total number of payments received by a station
    ///
    /// **Parameters**:
    /// - `station`: Reference to the pay station
    ///
    /// **Returns**: Total payment count (incremented on each `pay_for_access` call)
    public fun get_total_payments<COINTYPE>(station: &SealPayStation<COINTYPE>): u64 {
        station.total_payments
    }

    /// Get the pay station ID from a ticket
    ///
    /// Tickets are ownership receipts that point to pay stations.
    /// Use this to look up the associated station for UI queries.
    ///
    /// **Parameters**:
    /// - `ticket`: Reference to the pay station ticket
    ///
    /// **Returns**: ID of the associated SealPayStation
    ///
    /// **Usage Pattern**:
    /// ```
    /// // 1. Query user's owned PayStationTicket objects
    /// // 2. Call get_station_id() on each ticket
    /// // 3. Look up each SealPayStation by ID
    /// // 4. Display station details (price, balance, etc.)
    /// ```
    public fun get_station_id(ticket: &PayStationTicket): ID {
        ticket.station_id
    }
}