# Seal Object Capabilities — Move Contracts

Turnstile's Move contracts are deployed on **Sui mainnet** and provide reusable primitives for building Seal-encrypted applications. You can use them directly — no need to write your own `seal_approve` function or understand Seal's key server protocol.

**Package ID**: `0x83036adcd9010ad52655fd2b9ca9889a90a00eb937427e8d396c4cc5868d0e3f`

## Overview

The package provides two modules:

| Module | Purpose |
|--------|---------|
| `seal_object_id_capability` | Core capability — ties decryption rights to a Sui object ID |
| `seal_pay_id_capability` | Payment-gated access — channels with a price, subscriptions, and withdrawals |

Both modules are generic and composable. You can call them from your own contracts or use them directly from a PTB (Programmable Transaction Block) on the client side.

## Module 1: `seal_object_id_capability`

This is the foundation. It defines a single capability type that grants decryption rights for content encrypted under a specific Sui object ID.

### How It Works

1. You have a Sui object with a `UID`
2. You call `create_capability(&mut object.id, ctx)` to mint a capability
3. The capability's `for_id` field = the object's ID (as bytes) = the **seal_id** used for Seal encryption
4. Anyone holding the capability can decrypt content encrypted with that seal_id
5. Seal key servers verify access by dry-running a transaction that calls `seal_approve`

The `seal_approve` entry function is already implemented. You never need to write one yourself.

### Types

```move
/// Grants decryption rights for content encrypted under a specific object ID.
/// Transferable — whoever owns it can decrypt.
public struct ObjectIdDecryptionCapability has key, store {
    id: UID,
    for_id: vector<u8>,  // The object ID as bytes (= seal_id)
}
```

### Functions

```move
/// Create a new decryption capability tied to a specific object.
/// The object's ID (as bytes) becomes the capability's for_id, which is the
/// seal_id used for Seal encryption and decryption. You need mutable access
/// to the object's UID, which means you can gate capability creation behind
/// any access control logic you implement in your own contract.
/// Emits a CapabilityCreated event.
public fun create_capability(
    for_id: &mut UID,      // The UID of the object to associate with
    ctx: &mut TxContext
): ObjectIdDecryptionCapability

/// Permanently destroy a capability. After burning, the holder can no longer
/// decrypt content associated with this object (unless they hold another
/// capability for the same object). Emits a CapabilityBurned event.
public fun burn_capability(cap: ObjectIdDecryptionCapability)

/// Read the seal_id (object ID as bytes) from a capability.
/// Use this value as the identity parameter when calling the Seal SDK's
/// encrypt() or decrypt() methods.
public fun get_seal_id(cap: &ObjectIdDecryptionCapability): vector<u8>

/// Seal verification entry point — called by Seal key servers during decryption,
/// not by your application code. Key servers dry-run a transaction containing this
/// call to verify that the caller owns a valid capability for the requested seal_id.
/// If this function succeeds (doesn't abort), the key servers cooperatively release
/// the decryption key. You never need to call or implement this yourself.
entry fun seal_approve(
    id: vector<u8>,                       // The seal_id being decrypted
    cap: &ObjectIdDecryptionCapability,   // Caller must own this capability
    ctx: &TxContext
)
```

### Using It From Your Own Contract

If you have a custom object and want to issue decryption capabilities for it:

```move
module your_package::your_module {
    use seal_object_id_capability::seal_object_id_capability;

    public struct MyContent has key {
        id: UID,
        title: vector<u8>,
    }

    /// Issue a decryption capability for this content object.
    /// The caller can then encrypt files using the content's object ID as
    /// the seal_id, and anyone with the capability can decrypt.
    public fun issue_access(
        content: &mut MyContent,
        ctx: &mut TxContext
    ): seal_object_id_capability::ObjectIdDecryptionCapability {
        seal_object_id_capability::create_capability(&mut content.id, ctx)
    }
}
```

That's it. No `seal_approve` to write — the one in `seal_object_id_capability` handles verification automatically, because it checks ownership of the capability object regardless of how it was created.

### Using It From a PTB (Client-Side Only)

You can also use the capability system without writing any Move code. From JavaScript:

```javascript
import { Transaction } from '@mysten/sui/transactions';

const PACKAGE = '0x83036adcd9010ad52655fd2b9ca9889a90a00eb937427e8d396c4cc5868d0e3f';

// Create a capability for any object you have mutable access to
const tx = new Transaction();
const cap = tx.moveCall({
    target: `${PACKAGE}::seal_object_id_capability::create_capability`,
    arguments: [tx.object(myObjectId)],
});
tx.transferObjects([cap], tx.pure.address(recipientAddress));
```

### Encryption / Decryption Flow

**Encrypt** (creator side):
1. Pick the object whose ID will be the seal_id (e.g., a `MyContent` object or a `SealPayStation`)
2. Call the Seal SDK's `encrypt()` with that object ID as the identity
3. Store or distribute the encrypted blob

**Decrypt** (consumer side):
1. The consumer must own an `ObjectIdDecryptionCapability` with `for_id` matching the seal_id
2. Build a transaction calling `seal_approve(seal_id, &cap, ctx)`
3. Pass the transaction bytes to the Seal SDK's `decrypt()` method
4. Key servers dry-run the transaction — if `seal_approve` succeeds, they release the decryption key

## Module 2: `seal_pay_id_capability`

This module builds on `seal_object_id_capability` to add a payment layer. It provides **channels** (pay stations) where users pay a set price and receive a decryption capability in return.

### Generic Over Any Coin Type

`SealPayStation<COINTYPE>` is generic — the `COINTYPE` parameter determines which coin the channel accepts for payment. You can create channels priced in SUI, USDC, or any other coin type on Sui. All functions that interact with a channel take the same `COINTYPE` parameter, so payments, withdrawals, and balances are all denominated in the coin you choose at creation time.

```move
// A channel that accepts SUI
create_pay_station<0x2::sui::SUI>(beneficiary, 100_000_000, ctx);

// A channel that accepts USDC (hypothetical type)
create_pay_station<0xdba34...::usdc::USDC>(beneficiary, 5_000_000, ctx);
```

### How It Works

1. Creator calls `create_pay_station<COINTYPE>(beneficiary, price, ctx)` — creates a shared channel object that accepts `COINTYPE` for payment
2. Creator encrypts files using the channel's object ID as the seal_id
3. Users call `pay_for_access(&mut station, &mut coin, ctx)` — pays the price in `COINTYPE` and receives an `ObjectIdDecryptionCapability`
4. Users decrypt using the standard `seal_approve` flow (no extra code needed)
5. Creator calls `withdraw(&mut station, ctx)` to collect accumulated `COINTYPE` earnings

### Types

```move
/// A pay-gated channel. Shared object — anyone can pay it concurrently.
/// Generic over COINTYPE (SUI, USDC, or any coin).
public struct SealPayStation<phantom COINTYPE> has key {
    id: UID,
    beneficiary: address,
    total_payments: u64,
    amount: u64,                  // Price in base units (e.g., MIST for SUI)
    balance: Balance<COINTYPE>,   // Accumulated payments
}

/// Ownership proof for a channel. Transferred to the beneficiary on creation.
/// Enables discovery via on-chain queries.
public struct PayStationTicket has key, store {
    id: UID,
    station_id: ID,
}
```

### Functions

**Channel Management** (beneficiary only):

```move
/// Create a new pay-gated channel.
/// The channel is created as a shared object so multiple users can pay concurrently.
/// A PayStationTicket is automatically transferred to the beneficiary for discovery
/// and admin operations. The channel's object ID becomes the seal_id for encryption.
public fun create_pay_station<COINTYPE>(
    beneficiary: address,  // Address that receives payments and manages the channel
    amount: u64,           // Subscription price in COINTYPE base units (e.g., MIST for SUI)
    ctx: &mut TxContext
)

/// Permanently delete a channel and its ticket.
/// Any remaining balance is transferred to the beneficiary as a coin.
/// Existing capabilities remain valid for decryption, but no new ones can be issued.
/// Aborts if sender is not the beneficiary or ticket doesn't match the station.
public fun delete_pay_station<COINTYPE>(
    station: SealPayStation<COINTYPE>,  // Consumed — station ceases to exist
    ticket: PayStationTicket,           // Consumed — must match the station
    ctx: &mut TxContext
)

/// Change the subscription price. Takes effect immediately for all future payments.
/// Existing subscribers are not affected. Aborts if sender is not the beneficiary.
public fun update_price<COINTYPE>(
    station: &mut SealPayStation<COINTYPE>,
    new_amount: u64,  // New price in COINTYPE base units
    ctx: &mut TxContext
)

/// Transfer channel ownership to a new address.
/// The new beneficiary receives the PayStationTicket and gains all admin rights:
/// withdraw, grant access, update price, and delete.
/// Aborts if sender is not the current beneficiary or ticket doesn't match.
public fun update_beneficiary<COINTYPE>(
    station: &mut SealPayStation<COINTYPE>,
    ticket: PayStationTicket,      // Transferred to the new beneficiary
    new_beneficiary: address,
    ctx: &mut TxContext
)

/// Withdraw the entire accumulated balance from the channel.
/// The channel remains operational — new payments continue to accumulate.
/// Returns a Coin<COINTYPE> that the caller must transfer or merge.
/// Aborts if sender is not the beneficiary.
public fun withdraw<COINTYPE>(
    station: &mut SealPayStation<COINTYPE>,
    ctx: &mut TxContext
): Coin<COINTYPE>

/// Grant free access to a specific address without payment.
/// Creates an ObjectIdDecryptionCapability and transfers it to the recipient.
/// Useful for promotional access, team members, or custom off-chain payment logic.
/// Aborts if sender is not the beneficiary.
public fun grant_access<COINTYPE>(
    station: &mut SealPayStation<COINTYPE>,
    recipient: address,  // Address that will receive the decryption capability
    ctx: &mut TxContext
)
```

**Subscription** (anyone):

```move
/// Pay the channel's subscription price and receive a decryption capability.
/// Splits exactly station.amount from the provided coin — the remainder stays
/// in the caller's coin. The returned ObjectIdDecryptionCapability has a seal_id
/// matching the channel's object ID, granting decryption rights for all content
/// encrypted under that channel. Payment is final — no refunds.
/// Aborts if the coin's balance is less than the required amount.
public fun pay_for_access<COINTYPE>(
    station: &mut SealPayStation<COINTYPE>,
    payment: &mut Coin<COINTYPE>,  // Must have at least station.amount balance
    ctx: &mut TxContext
): ObjectIdDecryptionCapability
```

**View Functions**:

```move
/// Returns the subscription price in COINTYPE base units.
/// For SUI: 1_000_000_000 = 1.0 SUI. For USDC (6 decimals): 1_000_000 = 1.0 USDC.
public fun get_amount<COINTYPE>(station: &SealPayStation<COINTYPE>): u64

/// Returns the address authorized to withdraw funds and manage the channel.
public fun get_beneficiary<COINTYPE>(station: &SealPayStation<COINTYPE>): address

/// Returns the current accumulated balance available for withdrawal.
public fun get_balance<COINTYPE>(station: &SealPayStation<COINTYPE>): u64

/// Returns the total number of paid subscriptions received (lifetime counter).
public fun get_total_payments<COINTYPE>(station: &SealPayStation<COINTYPE>): u64

/// Returns the channel ID that a ticket is associated with.
/// Use this to look up channel details after querying a user's owned tickets.
public fun get_station_id(ticket: &PayStationTicket): ID
```

### Events

All state changes emit events for off-chain indexing:

| Event | When |
|-------|------|
| `PayStationCreated` | Channel created |
| `PaymentReceived` | Someone subscribed |
| `FundsWithdrawn` | Beneficiary withdrew earnings |
| `AccessGranted` | Beneficiary granted free access |
| `PayStationDeleted` | Channel deleted |
| `PriceUpdated` | Price changed |
| `BeneficiaryUpdated` | Ownership transferred |

### Using Pay Stations From a PTB

Complete example — creating a channel, subscribing, and decrypting — all from JavaScript:

```javascript
import { Transaction } from '@mysten/sui/transactions';

const PACKAGE = '0x83036adcd9010ad52655fd2b9ca9889a90a00eb937427e8d396c4cc5868d0e3f';

// --- Creator: Create a channel ---
const createTx = new Transaction();
createTx.moveCall({
    target: `${PACKAGE}::seal_pay_id_capability::create_pay_station`,
    typeArguments: ['0x2::sui::SUI'],
    arguments: [
        createTx.pure.address(myAddress),
        createTx.pure.u64(100_000_000), // 0.1 SUI
    ],
});

// --- Subscriber: Pay and get capability ---
const payTx = new Transaction();
const [paymentCoin] = payTx.splitCoins(payTx.gas, [100_000_000]);
const cap = payTx.moveCall({
    target: `${PACKAGE}::seal_pay_id_capability::pay_for_access`,
    typeArguments: ['0x2::sui::SUI'],
    arguments: [
        payTx.object(channelId),
        paymentCoin,
    ],
});
payTx.transferObjects([cap], payTx.pure.address(subscriberAddress));

// --- Subscriber: Build seal_approve transaction for decryption ---
const approveTx = new Transaction();
approveTx.moveCall({
    target: `${PACKAGE}::seal_object_id_capability::seal_approve`,
    arguments: [
        approveTx.pure.vector('u8', sealIdBytes),
        approveTx.object(capabilityId),
    ],
});
// Pass approveTx bytes to Seal SDK's decrypt() method
```

### Using Pay Stations From Your Own Contract

You can compose the pay station module into your own contract logic:

```move
module your_package::premium_content {
    use seal_object_id_capability::seal_pay_id_capability;

    /// Create a premium content channel with a fixed price.
    /// The channel's object ID is the seal_id for all content in this channel.
    public fun create_premium_channel(
        price_mist: u64,
        ctx: &mut TxContext
    ) {
        seal_pay_id_capability::create_pay_station<sui::sui::SUI>(
            ctx.sender(),
            price_mist,
            ctx
        );
    }
}
```

Or build entirely custom payment logic while reusing the capability system:

```move
module your_package::auction_access {
    use seal_object_id_capability::seal_object_id_capability;

    public struct Auction has key {
        id: UID,
        highest_bid: u64,
        winner: Option<address>,
    }

    /// Winner of the auction gets a decryption capability.
    /// Uses the same seal_approve as everything else — no custom
    /// Seal integration needed.
    public fun claim_prize(
        auction: &mut Auction,
        ctx: &mut TxContext
    ): seal_object_id_capability::ObjectIdDecryptionCapability {
        assert!(option::contains(&auction.winner, &ctx.sender()), 0);
        seal_object_id_capability::create_capability(&mut auction.id, ctx)
    }
}
```

## Building Your Own Access Control

The key insight: **any access control logic you can express in Move can gate Seal decryption**, as long as the end result is an `ObjectIdDecryptionCapability`.

Examples of what you could build:

- **Time-limited access**: Create a wrapper that burns capabilities after an expiry epoch
- **NFT-gated access**: Check NFT ownership before calling `create_capability`
- **DAO voting**: Grant capabilities only after a governance vote passes
- **Subscription tiers**: Multiple channels at different price points for the same content
- **Revenue splitting**: Custom payment logic that splits funds between multiple parties before calling `create_capability`
- **Auction access**: Highest bidder wins the decryption capability

In all cases, the pattern is:

1. Implement your custom access control logic in Move
2. When access is granted, call `seal_object_id_capability::create_capability(&mut your_object.id, ctx)`
3. Transfer the capability to the authorized user
4. The user decrypts using the standard `seal_approve` — you don't need to implement it

## Deployed Contract Details

| Field | Value |
|-------|-------|
| Network | Sui Mainnet |
| Package ID | `0x83036adcd9010ad52655fd2b9ca9889a90a00eb937427e8d396c4cc5868d0e3f` |
| `seal_object_id_capability` module | Core capability + `seal_approve` |
| `seal_pay_id_capability` module | Payment channels + subscriptions |
| Coin type | Generic (`COINTYPE`) — works with SUI, USDC, or any coin |

## Resources

- [Seal Documentation](https://seal-docs.wal.app/)
- [Sui Move Reference](https://docs.sui.io/concepts/sui-move-concepts)
- [Turnstile Source Code](https://github.com/gdanezis/Turnstile)
