# Building a Web3 App with Sui and Seal: Complete Tutorial

This tutorial teaches you how to integrate Seal SDK into a Sui web application for decentralized key management and access control. We'll build a complete **pay-to-read system** where content creators can monetize encrypted files by requiring payment for decryption access.

## About This Tutorial

Throughout this guide, we'll use a **pay-to-read demo application** as our motivating example. This app demonstrates core Seal concepts through a practical use case:

**The Pay-to-Read App**: 
- Content creators encrypt files and create "pay stations" with a price
- Buyers pay the station to receive a decryption capability (like an access token)
- The capability allows decryption of content associated with that pay station
- Access control is enforced by blockchain logic, not a central server

**Why this example?** It showcases the key benefits of Seal:
- **Decentralized access control**: No central server holds keys or controls access
- **On-chain payments**: Automatic, trustless payment processing via smart contracts
- **Transferable access**: Capabilities are NFT-like objects that can be traded or gifted
- **Privacy**: Content is encrypted client-side; servers never see plaintext

The patterns you learn here apply to many use cases: premium content, private file sharing, subscription services, DAO document vaults, and more.

## Core Seal vs This Demo's Patterns

**Important**: This tutorial distinguishes between:

### Core Seal (Universal - Required for any Seal app)
- **SealClient API**: `encrypt()` and `decrypt()` functions from `@mysten/seal`
- **Key Servers**: Distributed servers using threshold cryptography (you configure these)
- **Seal IDs**: Any identifier (typically Sui object IDs) that namespaces encrypted content
- **`seal_approve*` Function Pattern**: Your Move contract MUST have a function named starting with `seal_approve` that verifies authorization
  - Function name must start with `seal_approve` (can be `seal_approve`, `seal_approve_with_nft`, `seal_approve_admin`, etc.)
  - First parameter must be `id: vector<u8>` (the seal ID without package prefix)
  - Function must abort if authorization fails
  - Can be a public `entry` function or regular public function
  - Function is evaluated by key servers via `dry_run_transaction_block` (simulation)
- **Session Keys**: Optional but recommended for UX - avoid repeated wallet signatures

### This Demo's Specific Choices (Examples - You can do differently)
- **ObjectIdDecryptionCapability**: Our specific struct design for capabilities
  - You could use role-based access, time-locked capabilities, or subscription NFTs instead
  - You could call it anything: `AccessToken`, `ContentPass`, `ViewingRights`, etc.
- **Pay Station Pattern**: Our payment-gated access model
  - You could use free access, subscriptions, admin-controlled access, or DAO votes instead
- **`seal_approve` (no suffix)**: We use the base name, but you can add suffixes
  - Could be `seal_approve_with_time`, `seal_approve_admin`, `seal_approve_subscription`, etc.
  - Must still start with `seal_approve` prefix (Seal requirement)
- **Object ID as Seal ID**: We use pay station IDs as seal IDs
  - You could use user addresses, content hashes, or any unique identifier instead

**Key Insight**: Seal is a flexible encryption framework. The Move contracts define YOUR access control policy. This tutorial shows ONE way to do it, not THE ONLY way.

## What is Seal?

**Seal** is a decentralized key management system built on Sui. Unlike traditional encryption where you generate and store keys yourself, Seal distributes key management across multiple servers and ties access control to blockchain logic.

### The Core Problem Seal Solves

Traditional encrypted content faces a dilemma:
- **Store keys yourself**: Risk of loss, theft, or no way to monetize access
- **Use a central server**: Single point of failure, requires trust, can be censored
- **Share keys directly**: No access control, keys can be redistributed freely

Seal solves this through **blockchain-enforced access control**:
- Keys are split across distributed servers (threshold cryptography)
- Access requires proving on-chain authorization (ownership of a capability object)
- No single party can decrypt or censor content
- Access can be sold, transferred, or revoked through smart contracts

### Key Concepts

These concepts are unique to Seal and central to how it works:

#### Core Seal Concepts (Universal)

- **Seal ID** (Core Seal): A unique identifier that acts as the "lock" for encrypted content. Can be anything: object ID, user address, content hash, etc. Think of it as a namespace for encryption - content encrypted for one seal ID cannot be decrypted with authorization for another seal ID. *In our demo*: We use the pay station's object ID as the seal ID.

- **Key Servers** (Core Seal): Distributed servers that hold encrypted key shares using threshold cryptography. When you encrypt data, Seal splits the encryption key across multiple servers. To decrypt, you must get responses from a threshold number of servers (e.g., 2-of-3). No single server can decrypt content alone. This is fundamental to Seal's security model.

- **Authorization Proof Function** (Core Seal): A Move function in your smart contract that verifies authorization. During decryption, Seal servers simulate calling this function via `dry_run_transaction_block`. If it succeeds (doesn't abort), they release key shares. The function name must start with `seal_approve` (e.g., `seal_approve`, `seal_approve_admin`, `seal_approve_with_nft`) and the first parameter must be `id: vector<u8>`. *In our demo*: We use `seal_approve` (the base name) and check capability objects.

- **Session Keys** (Core Seal): Temporary authorization tokens that avoid repeated wallet signing. Without session keys, every decryption would require a wallet signature (poor UX). Session keys allow users to sign once and perform multiple decryptions for ~10 minutes. This is part of the Seal SDK.

#### Demo-Specific Concepts (Our Implementation Choice)

- **Capabilities as Objects** (Demo Pattern): In our demo, we represent access rights as owned objects (`ObjectIdDecryptionCapability`). This makes them transferable like NFTs. *Alternative approaches*: You could use role-based access (check user address directly), time-locked access, or subscription models instead.

- **Pay Station Pattern** (Demo Pattern): Our demo requires payment to receive a capability. This is a business logic choice. *Alternative approaches*: Free access, admin grants, DAO governance, staking requirements, etc.

## Core Seal APIs and Concepts

Before building our demo app, let's understand the core Seal SDK and what it provides. These APIs are universal—they work the same way regardless of what access control logic you implement.

### The Seal Client

All Seal operations go through the `SealClient` class from `@mysten/seal`.

**Initialization**:
```typescript
import { SealClient } from '@mysten/seal';
import { SuiClient } from '@mysten/sui/client';

const suiClient = new SuiClient({ url: 'https://fullnode.mainnet.sui.io:443' });

const sealClient = new SealClient({
  suiClient,
  serverConfigs: [
    {
      objectId: '0xe0eb...fd10', // Key server's on-chain registration object
      weight: 1,
    },
    {
      objectId: '0x1455...08b6',
      weight: 1,
    }
  ],
  verifyKeyServers: true,
});
```

**Parameters**:
- `suiClient`: For blockchain queries
- `serverConfigs`: Array of key server configurations
  - `objectId`: Each key server registers on-chain; this is its object ID
  - `weight`: How many threshold "shares" this server contributes
- `verifyKeyServers`: Validates server URLs match on-chain registrations

### Encryption API

**Function**: `client.encrypt()`

Encrypts data using threshold cryptography across distributed key servers.

```typescript
const { encryptedObject, key } = await client.encrypt({
  threshold: number,      // Minimum servers needed to decrypt
  packageId: Uint8Array,  // Your Move package ID (as bytes)
  id: Uint8Array,         // Seal ID - unique identifier
  data: Uint8Array,       // Plaintext to encrypt
});
```

**Parameters**:
- **`threshold`**: How many key servers must respond (e.g., 2 in a 2-of-3 setup)
- **`packageId`**: Your deployed Move package (defines identity namespace)
- **`id`**: The seal ID (without package prefix) - object ID, address, or hash
- **`data`**: Plaintext bytes (typically a symmetric key, not the file)

**Returns**:
- **`encryptedObject`**: Encrypted data
- **`key`**: Optional backup key for disaster recovery

**How it works**:
1. Client contacts each key server
2. Servers generate and store encrypted key shares
3. Returns encrypted data immediately
4. **No blockchain transaction**
5. **No wallet signature**

### Session Keys

**Class**: `SessionKey` from `@mysten/seal`

Solves the UX problem of repeated wallet signatures.

```typescript
// 1. Create
const sessionKey = await SessionKey.create({
  address: string,        // User's Sui address
  packageId: Uint8Array,  // Your Move package
  ttlMin: number,         // Time-to-live (e.g., 10 minutes)
  suiClient: SuiClient,
});

// 2. Get message for user to sign
const message = sessionKey.getPersonalMessage();

// 3. User signs in wallet (once!)
const { signature } = await wallet.signPersonalMessage({ message });

// 4. Complete initialization
await sessionKey.setPersonalMessageSignature(signature);

// 5. Now reuse for multiple decryptions
```

**Why they matter**:
- **Without**: Every decryption = wallet popup (terrible UX)
- **With**: Sign once, decrypt many times for ~10 minutes
- **Security**: Time-limited, scoped to specific package

### Decryption API

**Function**: `client.decrypt()`

Decrypts data after proving authorization.

```typescript
const decryptedData = await client.decrypt({
  data: Uint8Array,       // Encrypted data
  sessionKey: SessionKey, // Active session key
  txBytes: Uint8Array,    // Proof transaction (built, not executed)
});
```

**The Proof Transaction** (Critical):
```typescript
import { Transaction } from '@mysten/sui/transactions';

const tx = new Transaction();

tx.moveCall({
  target: `${packageId}::${module}::seal_approve`,
  arguments: [
    tx.pure.vector('u8', Array.from(sealIdBytes)),
    // ... your authorization proof objects
  ],
});

// Build bytes for proof (NOT execution)
const txBytes = await tx.build({ 
  client: suiClient, 
  onlyTransactionKind: true  // No gas, no sender
});
```

**How decryption works**:
1. Build transaction calling your `seal_approve*` function
2. Send transaction bytes to key servers
3. Servers simulate via `dry_run_transaction_block`
4. If simulation succeeds (no abort) → servers return key shares
5. Client reconstructs key from shares
6. **Transaction never executed on-chain** (gas-free!)

**Transaction requirements**:
- Must only call `seal_approve*` functions
- All calls to same package
- Read-only (no state modification)
- Simulated as if sent by session key's address

### Move Contract Requirements

Seal requires specific patterns in your Move code.

**Required Function**:
```move
// Name MUST start with "seal_approve"
public fun seal_approve(
    id: vector<u8>,  // REQUIRED: seal ID (without package prefix)
    // ... your authorization parameters
) {
    // Your logic - MUST abort if access denied
    assert!(authorized(), ERROR_CODE);
}
```

**Requirements**:
1. Name starts with `seal_approve` (can have suffix like `seal_approve_admin`)
2. First parameter: `id: vector<u8>`
3. Public function (optionally `entry`)
4. Must abort if access denied
5. Must complete successfully if access granted

**How Seal uses it**:
- Receives proof transaction
- Calls `dry_run_transaction_block`
- If completes without abort → access granted
- If aborts → access denied
- **Simulated, never executed**

**Identity Namespace**:
- Full identity: `[YourPackageID][id]`
- Your function receives: `[id]`
- Package ID automatically prepended

### Summary: Core Operations

**Encrypt** (instant, no wallet):
```typescript
const { encryptedObject } = await client.encrypt({
  threshold: 2,
  packageId,
  id: sealId,
  data: plaintext,
});
```

**Decrypt** (with proof):
```typescript
// 1. Session key (sign once)
const sessionKey = await SessionKey.create({ ... });

// 2. Build proof transaction
const tx = new Transaction();
tx.moveCall({ target: `seal_approve`, ... });
const txBytes = await tx.build({ client, onlyTransactionKind: true });

// 3. Decrypt
const decrypted = await client.decrypt({ data, sessionKey, txBytes });
```

**Key takeaways**:
- Encryption: Fast, no blockchain interaction
- Decryption: Requires authorization proof (simulated, not executed)
- Session keys: Sign once, decrypt many times
- Gas cost: $0 for decryption
- Authorization: Your Move contract defines the rules

---

Now let's build our pay-to-read demo to see these APIs in action.

## Prerequisites

### Knowledge Requirements

This tutorial assumes you have a working knowledge of modern JavaScript development, particularly ES6 modules and the async/await pattern for handling asynchronous operations. You should understand how Promises work, as all Seal SDK operations are Promise-based.

You should also be familiar with basic blockchain concepts such as wallets (how they hold assets and sign transactions), transactions (how state changes happen on-chain), and gas fees (the cost of executing transactions). While Seal's decryption is gas-free due to its simulation-based approach, you'll still interact with the blockchain for creating pay stations and transferring capabilities.

Experience with Web3 wallet interactions is helpful—specifically, understanding how wallet browser extensions work, how to request connections, and how users sign messages or transactions. If you've worked with MetaMask for Ethereum, Sui wallets work similarly.

### Technical Setup

You'll need Node.js version 18 or higher installed on your machine, along with npm for package management. The Seal SDK and Sui SDK are distributed via npm, and we'll use Vite for local development.

For deploying the Move smart contracts, you'll need the Sui CLI installed. You can install it using Rust's cargo package manager with this command:

```bash
cargo install --locked --git https://github.com/MystenLabs/sui.git --branch mainnet sui
```

You'll also need a Sui wallet browser extension installed. Popular options include Sui Wallet (official), Suiet, or Ethos Wallet. Any wallet that supports the Wallet Standard will work with our code.

Finally, you'll need some SUI tokens to pay for gas when deploying contracts and creating on-chain objects. If you're testing on mainnet, you'll need to acquire SUI from an exchange. For testnet experimentation, you can get free tokens from the Sui faucet.

## Architecture Overview

Seal applications have a unique architecture that separates concerns between the blockchain (access control), key servers (distributed key management), and client (encryption/decryption).

```
┌─────────────┐
│   Browser   │
│   (React/   │
│   Vanilla   │
│     JS)     │
└──────┬──────┘
       │
       ├─────────────────────┐
       │                     │
       ▼                     ▼
┌─────────────┐      ┌──────────────┐
│ Wallet SDK  │      │  Seal SDK    │
│ (Sign Txs)  │      │ (Encrypt/    │
│             │      │  Decrypt)    │
└──────┬──────┘      └──────┬───────┘
       │                    │
       │                    ├──────────┐
       ▼                    ▼          ▼
┌─────────────┐      ┌──────────┐ ┌──────────┐
│  Sui RPC    │      │ Seal Key │ │ Seal Key │
│   Network   │      │ Server 1 │ │ Server 2 │
└─────────────┘      └──────────┘ └──────────┘
```

### Understanding the Flow

**Encryption Phase** (Creator):
1. User connects wallet
2. User creates a "pay station" (smart contract object on Sui) - this becomes the seal ID
3. Creator encrypts file locally with Seal SDK
   - Seal SDK contacts key servers with the seal ID
   - Key servers generate and store encrypted key shares
   - No blockchain transaction needed for encryption
4. Creator shares encrypted file + seal ID with potential buyers

**Payment Phase** (Buyer):
4. Buyer finds the pay station (by seal ID)
5. Buyer sends a blockchain transaction with payment
6. Smart contract verifies payment and creates a capability object
7. Capability is transferred to buyer's address (like receiving an NFT)

**Decryption Phase** (Buyer):
8. Buyer loads encrypted file and wants to decrypt
9. Buyer's client builds a transaction that calls `seal_approve` with their capability
10. Seal SDK sends this transaction (unexecuted) to key servers as proof of authorization
11. Key servers simulate the transaction to verify it would succeed
12. If valid, key servers return their key shares
13. Client combines shares to reconstruct the decryption key
14. Client decrypts the file locally

**Key Insight**: Decryption doesn't require executing a blockchain transaction! The transaction is built and sent to key servers for verification, but never submitted to the blockchain. This keeps gas costs low while maintaining security.

## Part 1: Project Setup

### 1.1 Initialize Project

```bash
mkdir my-seal-app
cd my-seal-app
npm init -y
```

### 1.2 Install Dependencies

```json
{
  "name": "my-seal-app",
  "type": "module",
  "dependencies": {
    "@mysten/sui": "^1.45.0",
    "@mysten/wallet-standard": "^0.19.0",
    "@mysten/seal": "latest"
  },
  "devDependencies": {
    "vite": "^5.0.0"
  },
  "scripts": {
    "dev": "vite",
    "build": "vite build"
  }
}
```

Install:
```bash
npm install
```

**Key packages**:
- `@mysten/sui`: Sui blockchain client and transaction building
- `@mysten/wallet-standard`: Wallet connection (standard across all Sui wallets)
- `@mysten/seal`: Seal SDK for encryption/decryption

### 1.3 Project Structure

Our application follows a clean separation of concerns, organizing code into logical modules that each handle specific responsibilities.

At the root level, we have `index.html` as our entry point, `package.json` for dependencies, and `vite.config.js` for build configuration.

The `move/` directory contains all our smart contract code written in the Move programming language. Inside, `Move.toml` defines the package metadata and dependencies, while the `sources/` folder holds our Move modules. We'll create two modules: `seal_object_id_capability.move` implements the capability pattern for access control, and `seal_pay_id_capability.move` adds the payment layer on top.

The `src/` directory houses our frontend JavaScript code, organized into subdirectories by function. The `config/` folder contains `constants.js` with our package IDs, key server configurations, and network settings. The `services/` folder implements the core business logic—`file-crypto.js` handles AES encryption/decryption, `seal-encryption.js` wraps Seal SDK operations, and `pay-station.js` manages blockchain transactions for creating and paying stations. Finally, `utils/` provides helper functions—`wallet.js` manages wallet connections and signing, while `file-utils.js` offers file handling utilities.

This structure keeps our code organized and maintainable, separating blockchain concerns (Move and pay-station.js), cryptographic operations (file-crypto and seal-encryption), and infrastructure utilities (wallet and file-utils).

```
my-seal-app/
├── index.html
├── package.json
├── vite.config.js
├── move/                          # Smart contracts
│   ├── Move.toml
│   └── sources/
│       ├── seal_object_id_capability.move
│       └── seal_pay_id_capability.move
└── src/
    ├── main.js
    ├── config/
    │   └── constants.js
    ├── services/
    │   ├── file-crypto.js
    │   ├── seal-encryption.js
    │   └── pay-station.js
    └── utils/
        ├── wallet.js
        └── file-utils.js
```

## Part 2: Smart Contracts (Move)

### Understanding Move's Role in Seal

**Core Seal Requirement**: You MUST write Move code that defines your access control policy. The Move contract determines **who can decrypt what**.

**What Seal Requires** (Core):
1. A public Move function with a name starting with `seal_approve`
2. First parameter must be `id: vector<u8>` (seal ID without package prefix)
3. Function must abort/assert if authorization fails
4. Function must succeed if authorization is valid
5. Can optionally be an `entry` function for upgradability

**What Seal Does NOT Require** (Your Choice):
- Specific function suffix (can be `seal_approve`, `seal_approve_admin`, `seal_approve_subscription`, etc.)
- Authorization mechanism (capabilities, roles, payments, time-locks, etc.)
- Specific struct designs or storage patterns
- Payment or token gating

### Our Demo's Approach

For this tutorial, we implement:
- **Capabilities as Objects**: Access rights as owned, transferable Sui objects (like NFTs)
- **Object ID Association**: Each capability linked to a specific object ID (the seal ID)
- **Payment Gating**: Users pay to receive capabilities (business logic layer)

**Alternative Approaches You Could Use Instead**:
- Role-based: Check if user address is in an admin list
- Time-based: Check current timestamp against expiry
- Token-based: Require holding specific tokens
- Subscription: Check active subscription status
- DAO: Check governance vote results

We'll write two Move modules for our demo:
1. **Object ID Capability Module** (our capability pattern)
2. **Pay Station Module** (our payment pattern)

### 2.1 Object ID Capability Module

**Note**: This is OUR demo's pattern, not a Seal requirement. Seal only requires a `seal_approve*` function; how you structure authorization is up to you.

This module implements a **capability-as-object pattern** where access rights are represented as owned Sui objects tied to specific seal IDs.

**Our Demo's Design**:
- Capabilities are owned objects (like NFTs) that can be transferred
- Each capability has a `for_id` field storing the seal ID it grants access to
- The `seal_approve` function (public, but not `entry`) checks: "Does the capability's `for_id` match the requested `seal_id`?"
- Note: Seal docs recommend making `seal_approve*` functions non-public `entry` functions when possible for upgradability

**Conceptual Flow**:
- Creator calls `create_capability(&pay_station.id)` → receives a capability with `for_id = pay_station.id` 
- Creator encrypts file with seal ID = `pay_station.id`
- When decrypting, Seal servers verify: "Does the user own a capability where `for_id` matches the seal ID?"

**Alternative Patterns** (not shown in this demo):
- **Address-based**: `seal_approve` checks if `tx_context::sender()` is in an admin list
- **Role-based**: Check if user owns a specific "admin badge" object
- **Time-based**: Verify current time is within allowed window
- **Token-gated**: Verify user holds X amount of a specific token

**`move/sources/seal_object_id_capability.move`**:

```move
module seal_object_id_capability::seal_object_id_capability {
    use sui::event;

    /// Error: seal_id doesn't match capability's for_id
    const EInvalidSealId: u64 = 0;

    /// Capability that grants decryption permission for a specific object
    /// The for_id field IS the seal_id used for encryption/decryption
    /// 
    /// SEAL CONCEPT: This struct represents authorization to decrypt.
    /// It has 'key' (owned object) and 'store' (transferable) abilities.
    /// Only the owner of this object can use it for decryption.
    public struct ObjectIdDecryptionCapability has key, store {
        id: UID,
        for_id: vector<u8>,  // Object ID bytes - this is the seal_id
    }

    public struct CapabilityCreated has copy, drop {
        for_id: vector<u8>,
    }

    /// Create a capability for a specific object
    /// The object's ID becomes the seal_id
    /// 
    /// SEAL CONCEPT: This function creates the authorization object.
    /// Anyone with mutable access to an object can create capabilities for it.
    /// The returned capability can be transferred to grant access to others.
    public fun create_capability(
        for_id: &UID,
        ctx: &mut TxContext
    ): ObjectIdDecryptionCapability {
        // Convert object UID to bytes - this becomes the seal_id
        let for_id_bytes = object::uid_to_bytes(for_id);
        
        event::emit(CapabilityCreated {
            for_id: for_id_bytes,
        });
        
        ObjectIdDecryptionCapability {
            id: object::new(ctx),
            for_id: for_id_bytes,
        }
    }

    /// Authorize decryption by proving capability ownership
    /// 
    /// CORE SEAL REQUIREMENT: Function name must start with "seal_approve"
    /// - Must be public (can optionally be entry function)
    /// - First parameter must be `id: vector<u8>` (seal ID without package prefix)
    /// - Must abort if authorization fails
    /// - We use the base name "seal_approve", but you can use variants like:
    ///   seal_approve_admin, seal_approve_with_nft, seal_approve_subscription, etc.
    /// 
    /// DEMO-SPECIFIC: Our implementation checks capability ownership.
    /// Your app could check anything: roles, time, tokens, etc.
    /// 
    /// How it works:
    /// 1. Client builds a transaction calling this function
    /// 2. Transaction includes proof of authorization (our capability object)
    /// 3. Seal servers simulate the transaction via dry_run_transaction_block
    /// 4. If simulation succeeds (no abort), servers release key shares
    /// 5. Transaction is NEVER actually executed on-chain (saves gas!)
    public fun seal_approve(
        seal_id: vector<u8>,           // REQUIRED by Seal: id parameter
        cap: &ObjectIdDecryptionCapability,  // DEMO-SPECIFIC: your auth proof
    ) {
        // DEMO-SPECIFIC: We verify capability's for_id matches seal_id
        // Your app might check: roles, admin lists, time windows, etc.
        assert!(seal_id == cap.for_id, EInvalidSealId);
    }

    /// Get the seal_id (object ID) this capability grants access to
    /// Helper function for UI and client-side logic
    public fun get_seal_id(cap: &ObjectIdDecryptionCapability): vector<u8> {
        cap.for_id
    }
}
```

**Critical Seal-Specific Points**:

1. **The `seal_approve*` Function Pattern**: Seal requires functions with names starting with `seal_approve`. Requirements:
   - Name must start with `seal_approve` (can add suffixes like `_admin`, `_with_nft`, etc.)
   - First parameter must be `id: vector<u8>` (seal ID, without package prefix)
   - Must abort if authorization should fail
   - Must be a public function (can optionally be an `entry` function)
   - Evaluated via `dry_run_transaction_block` (simulation, not execution)

2. **Simulation-Based Verification**: Seal servers don't execute transactions; they simulate them via `dry_run_transaction_block`. If the simulation succeeds (no abort), access is granted. This is why gas-free decryption is possible.

3. **Capability as NFT**: The `key` + `store` abilities make this behave like an NFT - it can be owned, transferred, and sold. This enables secondary markets for access rights.

### 2.2 Pay Station Module

**Note**: This entire module is BUSINESS LOGIC specific to our demo. Seal doesn't require payments, pay stations, or any specific monetization model.

**What This Module Does** (Demo-Specific):
- Creates "pay stations" - shared objects that accept payments
- When someone pays, they receive a capability for that station
- The station's object ID serves as the seal ID
- Enables monetization of encrypted content

**Why We Built This** (Motivating Use Case):
- Demonstrates pay-to-access pattern
- Shows how to combine Seal with on-chain payments
- Provides automatic, trustless content monetization

**Alternative Business Logic You Might Build**:
- Free access (no payment required)
- Subscription service (recurring payments)
- Admin-controlled grants (no payment, admin distributes capabilities)
- DAO governance (vote to grant access)
- Staking requirements (lock tokens to receive capability)
- Time-limited rentals (capability expires after X days)

**Core Pattern**: Seal + Your Business Logic
- Seal handles: Encryption, key distribution, access verification
- Your Move code handles: Who gets access and under what conditions

**`move/sources/seal_pay_id_capability.move`**:

```move
module seal_object_id_capability::seal_pay_id_capability {
    use sui::coin::{Self, Coin};
    use sui::balance::{Self, Balance};
    use sui::event;
    use seal_object_id_capability::seal_object_id_capability;

    const EInsufficientPayment: u64 = 0;
    const ENotBeneficiary: u64 = 1;

    /// Pay station - users pay to receive a capability
    public struct SealPayStation<phantom COINTYPE> has key {
        id: UID,
        beneficiary: address,
        amount: u64,
        balance: Balance<COINTYPE>,
    }

    /// Ticket proving ownership of a pay station (for UI queries)
    public struct PayStationTicket has key, store {
        id: UID,
        station_id: ID,
    }

    /// Create a pay station with a price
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
            amount,
            balance: balance::zero(),
        };
        
        // Create ticket for easy discovery
        let ticket = PayStationTicket {
            id: object::new(ctx),
            station_id: object::uid_to_inner(&station.id),
        };
        
        transfer::share_object(station);
        transfer::transfer(ticket, beneficiary);
    }

    /// Pay for access - returns a capability
    public fun pay_for_access<COINTYPE>(
        station: &mut SealPayStation<COINTYPE>,
        payment: Coin<COINTYPE>,
    ): seal_object_id_capability::ObjectIdDecryptionCapability {
        assert!(coin::value(&payment) >= station.amount, EInsufficientPayment);
        
        // Add payment to station balance
        let paid = coin::into_balance(payment);
        balance::join(&mut station.balance, paid);
        
        // Create capability for this station
        let cap = seal_object_id_capability::create_capability(&station.id, ctx);
        cap
    }

    /// Withdraw collected funds (beneficiary only)
    public fun withdraw<COINTYPE>(
        station: &mut SealPayStation<COINTYPE>,
        ctx: &mut TxContext
    ): Coin<COINTYPE> {
        assert!(tx_context::sender(ctx) == station.beneficiary, ENotBeneficiary);
        
        let amount = balance::value(&station.balance);
        let withdrawn = coin::take(&mut station.balance, amount, ctx);
        withdrawn
    }
}
```

**Key points**:
- `SealPayStation` is a shared object anyone can interact with
- `pay_for_access` creates a capability after payment verification
- The pay station's UID becomes the seal_id
- `PayStationTicket` helps UIs find user's stations

### 2.3 Deploy Contracts

Before we can use our Move contracts, we need to compile and publish them to the Sui blockchain.

**Setting Up the Package**

First, create a `Move.toml` file in your `move/` directory. This file defines your package's metadata and dependencies:

**`move/Move.toml`**:

```toml
[package]
name = "seal_object_id_capability"
edition = "2024.beta"

[dependencies]
Sui = { git = "https://github.com/MystenLabs/sui.git", subdir = "crates/sui-framework/packages/sui-framework", rev = "mainnet" }

[addresses]
seal_object_id_capability = "0x0"
```

The `name` field identifies your package, while `edition` specifies which version of Move you're using. The `dependencies` section pulls in the Sui framework, which provides essential types like `UID`, `Coin`, and `Balance`. The `addresses` section maps your module name to an address—`0x0` is a placeholder that gets replaced with the actual address during deployment.

**Building and Publishing**

Now let's build and deploy the contract:

```bash
cd move
sui move build
sui client publish --gas-budget 100000000
```

The `build` command compiles your Move code and checks for errors. If successful, you'll see bytecode generated in the `build/` directory. The `publish` command deploys your compiled package to the blockchain. The `--gas-budget` flag sets the maximum gas you're willing to spend (100 million MIST, or 0.1 SUI).

**Capturing Your Package ID**

After publishing succeeds, the CLI outputs detailed information about created objects. Look for the "Published Objects" section:

```
Created Objects:
  ...
  Published Objects:
    PackageID: 0xYOUR_PACKAGE_ID_HERE    # <-- Save this!
```

**This Package ID is critical**—you'll need it in your frontend configuration. It uniquely identifies your deployed smart contract on the blockchain. Every call to your Move functions will reference this address. Copy it immediately and store it somewhere safe. If you lose it, you'll need to redeploy (costing more gas) and reconfigure your frontend.

## Part 3: Configuration

### Understanding Seal Configuration

Configuring Seal properly is crucial for balancing security, availability, and user experience. Your configuration decisions directly impact how your application behaves in production, so let's understand each choice carefully.

**Choosing Key Servers**

The first decision is which key servers to use. Seal operates through a network of independent key servers, each holding a piece of the encryption puzzle. You have two main options:

Public servers are freely available and operated by organizations in the Seal ecosystem. They're perfect for development, testing, and applications where the convenience of not running infrastructure outweighs concerns about sharing those servers with other applications. The Seal documentation maintains a list of verified public servers.

Private servers give you exclusive access and control. You can run your own Seal key server (the software is open source) or work with a provider to run dedicated servers for your application. This costs more but provides maximum control and privacy—your encrypted data never touches shared infrastructure.

Our tutorial uses two public servers on Sui mainnet. Each server registers itself on-chain by creating a `KeyServer` object. This object ID uniquely identifies the server and allows the Seal SDK to verify the server's authenticity.

**Understanding Threshold Settings**

Threshold cryptography is the secret sauce that makes Seal secure and decentralized. When you encrypt data, Seal uses Shamir's Secret Sharing to split the encryption key into multiple shares distributed across your chosen key servers. To decrypt, you must collect a threshold number of these shares.

A "1-of-2" threshold means you've chosen 2 servers, but only 1 needs to respond successfully for decryption to work. This provides high availability—even if one server is down or slow, users can still decrypt. The tradeoff is lower security: a single compromised server could potentially reveal keys.

A "2-of-2" threshold requires both servers to respond. This provides stronger security—an attacker would need to compromise both servers. However, availability suffers: if either server goes down, decryption becomes impossible until it recovers.

For production applications, a balanced approach like "2-of-3" or "3-of-5" works well. This formula provides good guidance: set your threshold M to `ceil(N/2) + 1` where N is your total number of servers. This ensures that more than half the servers must respond (preventing single points of failure) while allowing some servers to be unavailable without breaking functionality.

**Session Key Time-to-Live**

The final configuration choice is how long session keys remain valid. Remember, session keys let users sign once and then perform multiple decryptions without additional wallet popups.

A longer TTL (e.g., 60 minutes) provides the smoothest user experience. Users can browse and decrypt content freely without interruption. However, this means a compromised session key remains valid longer, increasing security risk.

A shorter TTL (e.g., 5 minutes) limits the window of vulnerability if a session key is stolen. But users will see more frequent signing prompts, which can feel annoying and may hurt adoption.

We use 10 minutes as a reasonable middle ground. Users typically complete their session within this window, but the risk exposure remains bounded. Adjust based on your application's sensitivity—a medical records app might use 5 minutes, while a content platform might use 30.

### 3.1 Constants File

**`src/config/constants.js`**:

```javascript
export const CONFIG = {
    NETWORK: 'mainnet',
    
    // Your deployed package ID
    PACKAGE_ID: '0xYOUR_PACKAGE_ID_HERE',
    
    // Seal key server configuration
    // Using 2 servers with 1-of-2 threshold for redundancy
    SEAL_KEY_SERVERS: [
        {
            objectId: '0xe0eb52eba9261b96e895bbb4deca10dcd64fbc626a1133017adcd5131353fd10',
            url: 'https://open.key-server.mainnet.seal.mirai.cloud',
            weight: 1,
        },
        {
            objectId: '0x145540d931f182fef76467dd8074c9839aea126852d90d18e1556fcbbd1208b6',
            url: 'https://seal-mainnet-open.overclock.run',
            weight: 1,
        }
    ],
    
    // How many servers needed to decrypt (1-of-2 means only 1 required)
    SEAL_THRESHOLD: 1,
    
    // Sui RPC endpoint
    RPC_URL: 'https://fullnode.mainnet.sui.io:443',
    
    // Session key configuration
    SESSION_KEY_TTL_MIN: 10, // 10 minutes before re-signing
    
    MAX_FILE_SIZE: 10 * 1024 * 1024, // 10MB
};

export const MODULES = {
    SEAL_OBJECT_ID_CAPABILITY: 'seal_object_id_capability',
    SEAL_PAY_ID_CAPABILITY: 'seal_pay_id_capability',
};

export const TYPES = {
    PAY_STATION: (packageId) => 
        `${packageId}::seal_pay_id_capability::SealPayStation<0x2::sui::SUI>`,
    CAPABILITY: (packageId) => 
        `${packageId}::seal_object_id_capability::ObjectIdDecryptionCapability`,
};
```

**Key Configuration**:
- **Key Servers**: Multiple servers hold encrypted key shares
- **Threshold**: How many servers needed (1-of-2 = high availability)
- **Session Keys**: Avoid repeatedly signing for each decryption

## Part 4: Wallet Integration

Before users can interact with Seal or the blockchain, they need to connect their Sui wallet. Sui uses the Wallet Standard, a specification that provides a consistent interface across different wallet providers. This means we write our wallet integration code once, and it works with Sui Wallet, Suiet, Ethos, and any other compliant wallet.

### Understanding Wallet Standard

The Wallet Standard defines how web applications discover and communicate with wallets installed as browser extensions. When a user visits your page, wallets register themselves through a standard JavaScript API. Your application can then:

1. **Discover wallets**: Query which wallets the user has installed
2. **Request connection**: Ask the user to connect a specific wallet
3. **Access accounts**: Retrieve the user's Sui addresses
4. **Request signatures**: Ask the wallet to sign messages or transactions
5. **Execute transactions**: Send signed transactions to the blockchain

Unlike some blockchain ecosystems where you might integrate with wallets individually, Sui's Wallet Standard means you write one integration that works everywhere. This is particularly important for Seal, where we need two types of signatures: personal message signatures for session keys, and transaction signatures for on-chain operations.

### 4.1 Wallet Utils

Let's create a wallet utility module that handles all wallet interactions. This module will manage connection state, provide functions for signing, and abstract away wallet-specific quirks.

**`src/utils/wallet.js`**:

```javascript
import { getWallets } from '@mysten/wallet-standard';

let currentWallet = null;
let currentAccount = null;

/**
 * Get list of installed wallets
 */
export function getAvailableWallets() {
    return getWallets().get();
}

/**
 * Connect to a wallet
 */
export async function connectWallet(wallet) {
    // Request connection
    const result = await wallet.features['standard:connect'].connect();
    
    // Handle different response formats
    const accounts = result.accounts || [result];
    if (accounts.length === 0) {
        throw new Error('No accounts found');
    }
    
    currentWallet = wallet;
    currentAccount = accounts[0];
    
    // Save to localStorage for auto-reconnect
    localStorage.setItem('lastConnectedWallet', wallet.name);
    
    return currentAccount;
}

/**
 * Disconnect wallet
 */
export async function disconnectWallet() {
    if (currentWallet?.features['standard:disconnect']) {
        await currentWallet.features['standard:disconnect'].disconnect();
    }
    
    currentWallet = null;
    currentAccount = null;
    localStorage.removeItem('lastConnectedWallet');
}

/**
 * Get current address
 */
export function getCurrentAddress() {
    return currentAccount?.address || null;
}

/**
 * Sign and execute a transaction
 */
export async function signAndExecuteTransaction(tx, suiClient) {
    if (!currentWallet || !currentAccount) {
        throw new Error('Wallet not connected');
    }
    
    const result = await currentWallet.features['sui:signAndExecuteTransactionBlock']
        .signAndExecuteTransactionBlock({
            transactionBlock: tx,
            account: currentAccount,
            chain: 'sui:mainnet',
        });
    
    // Wait for transaction to be indexed
    await suiClient.waitForTransaction({
        digest: result.digest,
    });
    
    return result;
}

/**
 * Sign a personal message (for session keys)
 */
export async function signPersonalMessage(message) {
    if (!currentWallet || !currentAccount) {
        throw new Error('Wallet not connected');
    }
    
    const messageBytes = typeof message === 'string' 
        ? new TextEncoder().encode(message)
        : message;
    
    const result = await currentWallet.features['sui:signPersonalMessage']
        .signPersonalMessage({
            message: messageBytes,
            account: currentAccount,
        });
    
    return result; // Returns { signature: "base64...", bytes: Uint8Array }
}
```

**Key Functions**:
- `connectWallet()`: Shows wallet popup and requests connection
- `signAndExecuteTransaction()`: Signs and sends transaction to blockchain
- `signPersonalMessage()`: Signs message for session keys (doesn't cost gas)

### 4.2 Using Wallet in UI

```javascript
// Connect wallet button
document.getElementById('connectBtn').addEventListener('click', async () => {
    const wallets = getAvailableWallets();
    
    // Filter for Sui wallets
    const suiWallets = wallets.filter(w => 
        w.features['sui:signAndExecuteTransactionBlock']
    );
    
    if (suiWallets.length === 0) {
        alert('No Sui wallet found. Install Sui Wallet, Suiet, or Ethos.');
        return;
    }
    
    // Connect to first available (or show selection UI)
    const account = await connectWallet(suiWallets[0]);
    console.log('Connected:', account.address);
});
```

## Part 5: File Encryption (Client-Side)

Now we implement the cryptographic layer that actually encrypts and decrypts files. We use a hybrid encryption approach that combines the speed of symmetric encryption with the access control of Seal.

### Why Hybrid Encryption?

You might wonder: why not encrypt files directly with Seal? The answer comes down to performance and practicality.

Seal uses Identity-Based Encryption (IBE), which is mathematically elegant but computationally expensive. Encrypting a 10MB file with IBE would take seconds or even minutes—far too slow for a responsive web application. Additionally, IBE works with fixed-size data, making it impractical for variable-length files.

AES-256-GCM, on the other hand, is a symmetric encryption algorithm that's incredibly fast. Modern browsers implement it in highly optimized native code, often with hardware acceleration. It can encrypt megabytes of data in milliseconds. The challenge with AES is key distribution: both parties need the same secret key, and sharing that key securely is difficult.

Hybrid encryption gives us the best of both worlds: we encrypt the large file with a random AES key (fast), then encrypt that small AES key with Seal (access-controlled). The encrypted file can be stored anywhere—IPFS, Walrus, AWS S3, or even a public server—because without the AES key, it's just meaningless noise. The encrypted AES key is small (32 bytes) and tied to your access control policy on Sui.

This pattern is standard in modern cryptography and used by systems like PGP, TLS, and most encrypted messaging apps. The file itself is the "data" encrypted by a Data Encapsulation Mechanism (DEM), while the key is encrypted by a Key Encapsulation Mechanism (KEM)—in our case, Seal.

### 5.1 File Crypto Utils

Let's implement the AES encryption layer using the Web Crypto API, a standard browser API for cryptographic operations.

**`src/services/file-crypto.js`**:

```javascript
/**
 * Generate a random 256-bit AES key
 */
export async function generateSymmetricKey() {
    return await crypto.subtle.generateKey(
        { name: 'AES-GCM', length: 256 },
        true, // extractable
        ['encrypt', 'decrypt']
    );
}

/**
 * Export key to raw bytes
 */
export async function exportSymmetricKey(key) {
    const exported = await crypto.subtle.exportKey('raw', key);
    return new Uint8Array(exported);
}

/**
 * Import key from raw bytes
 */
export async function importSymmetricKey(keyBytes) {
    return await crypto.subtle.importKey(
        'raw',
        keyBytes,
        { name: 'AES-GCM', length: 256 },
        true,
        ['encrypt', 'decrypt']
    );
}

/**
 * Encrypt file with AES-256-GCM
 */
export async function encryptFile(fileData, key) {
    // Generate random IV (96 bits for GCM)
    const iv = crypto.getRandomValues(new Uint8Array(12));
    
    const encryptedBuffer = await crypto.subtle.encrypt(
        { name: 'AES-GCM', iv },
        key,
        fileData
    );
    
    return {
        encryptedData: new Uint8Array(encryptedBuffer),
        iv,
    };
}

/**
 * Decrypt file with AES-256-GCM
 */
export async function decryptFile(encryptedData, key, iv) {
    const decryptedBuffer = await crypto.subtle.decrypt(
        { name: 'AES-GCM', iv },
        key,
        encryptedData
    );
    
    return decryptedBuffer;
}

/**
 * Convert bytes to Base64
 */
export function toBase64(bytes) {
    return btoa(String.fromCharCode(...bytes));
}

/**
 * Convert Base64 to bytes
 */
export function fromBase64(base64) {
    const binary = atob(base64);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i++) {
        bytes[i] = binary.charCodeAt(i);
    }
    return bytes;
}
```

**Why hybrid encryption?**
- AES is fast for large files
- Seal encrypts only the small AES key (32 bytes)
- Result: Fast encryption with blockchain-based access control

## Part 6: Seal Integration

This is where the magic happens - integrating Seal SDK for blockchain-enforced access control.

### Understanding the Seal SDK API

**Core Seal SDK** (`@mysten/seal` package) provides these universal operations:

**1. Encryption (`client.encrypt()`)** - Core Seal:
- Generates a random encryption key
- Splits the key into shares using threshold cryptography
- Distributes shares to key servers
- Returns encrypted data
- **Parameters**: `{ threshold, packageId, id, data }`
  - `threshold`: How many servers needed (e.g., 2 out of 3)
  - `packageId`: Your Move package address
  - `id`: Seal ID (your choice - object ID, address, hash, etc.)
  - `data`: Plaintext bytes to encrypt
- **No blockchain transaction required**
- **No wallet signature required**

**2. Decryption (`client.decrypt()`)** - Core Seal:
- Builds a proof transaction (calls your `seal_approve*` function)
- Sends transaction bytes to key servers for verification
- Servers simulate the transaction via `dry_run_transaction_block` to verify authorization
- If valid, servers return key shares
- Client reconstructs the key from shares
- **Parameters**: `{ data, sessionKey, txBytes }`
  - `data`: Encrypted bytes
  - `sessionKey`: User authorization token
  - `txBytes`: Proof transaction (must only call `seal_approve*` functions, all to same package)
- **No blockchain transaction executed** (proof only)
- **Requires session key** (wallet signature, but cached)

**3. Session Keys (`SessionKey.create()`)** - Core Seal:
- Creates temporary authorization (avoids repeated wallet signatures)
- User signs a personal message once
- Valid for configurable time period (e.g., 10 minutes)
- Cached for reuse across multiple decryptions

### Our Demo's Usage

Below, we show how to use Seal SDK with our specific capability + pay station pattern. Remember:
- **Seal SDK calls are universal** - same for any app
- **Transaction building varies** - depends on your Move contract design

**Session Key Flow**:
- Session keys solve the UX problem of repeated wallet signatures
- User signs a message once to create a session key
- Session key is valid for ~10 minutes
- Multiple decryptions use the same session key
- When expired, user signs again (automatic prompt)

### 6.1 Seal Service

**`src/services/seal-encryption.js`**:

```javascript
import { SealClient, SessionKey } from '@mysten/seal';
import { SuiClient } from '@mysten/sui/client';
import { Transaction } from '@mysten/sui/transactions';
import { CONFIG, MODULES } from '../config/constants.js';
import { getCurrentAddress, signPersonalMessage } from '../utils/wallet.js';

let sealClient = null;
let suiClient = null;

// Session key cache (in-memory, cleared on page reload)
let cachedSessionKey = null;

/**
 * Initialize Seal client
 */
export function initializeSealClient() {
    if (!sealClient) {
        suiClient = new SuiClient({ url: CONFIG.RPC_URL });
        
        sealClient = new SealClient({
            suiClient,
            serverConfigs: CONFIG.SEAL_KEY_SERVERS,
            verifyKeyServers: true, // Verify server signatures
        });
    }
    return sealClient;
}

/**
 * Encrypt symmetric key with Seal
 * 
 * SEAL API: client.encrypt()
 * This is the core encryption API. It takes plaintext and a seal ID,
 * then coordinates with key servers to perform threshold encryption.
 * 
 * @param {Uint8Array} symmetricKeyBytes - The AES key to encrypt (typically 32 bytes)
 * @param {string} sealId - The seal ID (object ID) that will control access
 * @returns {Promise<Uint8Array>} Encrypted key bytes
 */
export async function encryptSymmetricKey(symmetricKeyBytes, sealId) {
    const client = initializeSealClient();
    
    // SEAL API: encrypt() parameters
    const { encryptedObject } = await client.encrypt({
        // threshold: How many servers needed to decrypt (1-of-2 in our config)
        threshold: CONFIG.SEAL_THRESHOLD,
        
        // packageId: Your Move package with seal_approve function
        packageId: CONFIG.PACKAGE_ID,
        
        // id: The seal ID - typically an object ID. In our case, the pay station ID.
        // Content encrypted with this seal ID can only be decrypted by users
        // who own a capability for this ID.
        id: sealId,
        
        // data: The plaintext to encrypt (our AES key)
        data: symmetricKeyBytes,
    });
    
    // encryptedObject contains the encrypted data
    // Key servers now hold encrypted shares; no one has the full key
    return encryptedObject;
}

/**
 * Get or create session key
 * Caches in memory to avoid repeated wallet signatures
 */
async function getOrCreateSessionKey(packageId, userAddress) {
    // Check cache
    if (cachedSessionKey && !cachedSessionKey.isExpired()) {
        console.log('Using cached session key');
        return cachedSessionKey;
    }
    
    // Create new session key
    console.log('Creating new session key...');
    const sessionKey = await SessionKey.create({
        address: userAddress,
        packageId: packageId,
        ttlMin: CONFIG.SESSION_KEY_TTL_MIN,
        suiClient,
    });
    
    // Get message to sign
    const message = sessionKey.getPersonalMessage();
    
    // User signs in wallet (popup)
    const signatureResult = await signPersonalMessage(message);
    
    // Set signature (Seal SDK expects base64 string)
    await sessionKey.setPersonalMessageSignature(signatureResult.signature);
    
    // Cache for reuse
    cachedSessionKey = sessionKey;
    console.log('Session key created and cached');
    
    return sessionKey;
}

/**
 * Decrypt symmetric key with Seal
 * Requires a valid capability for the sealId
 * 
 * SEAL API: client.decrypt()
 * This is the core decryption API. Unlike traditional encryption, decryption
 * requires proving authorization via a blockchain transaction.
 * 
 * THE KEY INSIGHT: The transaction is built but never executed on-chain!
 * - We construct a transaction that calls seal_approve with our capability
 * - We send the transaction bytes to Seal servers as proof
 * - Servers simulate the transaction to verify it would succeed
 * - If valid, servers return key shares
 * - No gas cost, no on-chain transaction
 * 
 * @param {Uint8Array} encryptedKeyBytes - The encrypted AES key
 * @param {string} sealId - The seal ID (must match capability's for_id)
 * @param {string} capabilityId - The capability object ID proving access rights
 * @returns {Promise<Uint8Array>} Decrypted key bytes
 */
export async function decryptSymmetricKey(encryptedKeyBytes, sealId, capabilityId) {
    const client = initializeSealClient();
    const userAddress = getCurrentAddress();
    
    if (!userAddress) {
        throw new Error('Wallet not connected');
    }
    
    // Get session key (will prompt signature if needed)
    // SEAL CONCEPT: Session keys cache user authorization to avoid repeated signatures
    const sessionKey = await getOrCreateSessionKey(CONFIG.PACKAGE_ID, userAddress);
    
    // Build transaction for authorization proof
    // CORE SEAL: You must build a transaction that proves authorization
    const tx = new Transaction();
    
    // Convert sealId to bytes for Move function parameter
    const sealIdBytes = hexToBytes(sealId);
    
    // DEMO-SPECIFIC: Call our seal_approve function with our capability object
    // YOUR APP: Call your authorization function with your proof
    // - Could be a role check function with user address
    // - Could be a time check function with timestamp
    // - Could be a token balance check with token object
    tx.moveCall({
        // DEMO-SPECIFIC: Our package, module, and function
        target: `${CONFIG.PACKAGE_ID}::${MODULES.SEAL_OBJECT_ID_CAPABILITY}::seal_approve`,
        arguments: [
            // CORE SEAL REQUIREMENT: First arg must be seal_id as vector<u8>
            tx.pure.vector('u8', Array.from(sealIdBytes)),
            
            // DEMO-SPECIFIC: Our capability object as proof
            // YOUR APP: Pass whatever proves authorization in your design
            tx.object(capabilityId),
        ],
    });
    
    // Build transaction bytes for proof (not for execution)
    // onlyTransactionKind: true means we don't need gas coin or signatures yet
    const txBytes = await tx.build({ 
        client: suiClient, 
        onlyTransactionKind: true 
    });
    
    // SEAL API: decrypt() parameters
    const decryptedBytes = await client.decrypt({
        // data: The encrypted data to decrypt
        data: encryptedKeyBytes,
        
        // sessionKey: Proves user owns the address without re-signing
        sessionKey,
        
        // txBytes: The proof transaction showing capability ownership
        // Seal servers will simulate this transaction:
        // - If it succeeds, they return key shares
        // - If it aborts (no capability), they reject the request
        txBytes,
    });
    
    return decryptedBytes;
}

/**
 * Convert hex string to bytes
 */
function hexToBytes(hex) {
    const cleanHex = hex.startsWith('0x') ? hex.slice(2) : hex;
    const bytes = new Uint8Array(cleanHex.length / 2);
    for (let i = 0; i < cleanHex.length; i += 2) {
        bytes[i / 2] = parseInt(cleanHex.substr(i, 2), 16);
    }
    return bytes;
}
```

**Critical Seal Concepts**:

1. **Encryption (`client.encrypt`)**:
   - Takes plaintext data and a seal ID
   - Seal ID is typically an object ID (pay station in our case)
   - Returns encrypted data
   - No wallet interaction needed

2. **Decryption (`client.decrypt`)**:
   - Takes encrypted data, session key, and transaction bytes
   - Transaction must contain a Move function that verifies authorization
   - Session key proves user owns address (avoids repeated signatures)
   - Seal servers verify the transaction would succeed before decrypting

3. **Session Keys**:
   - User signs a message once (shows wallet popup)
   - Valid for 10 minutes (configurable)
   - Allows multiple decryptions without wallet popups
   - Cached in memory for UX

## Part 7: Pay Station Service

With encryption and Seal integration in place, we now need to connect our application to the blockchain for the payment and access control logic. This module handles all interactions with our Move smart contracts: creating pay stations, checking balances, making payments, querying owned capabilities, and withdrawing funds.

### Understanding Sui Transactions

Sui transactions are quite different from Ethereum if you're coming from that ecosystem. Sui uses an object-centric model where everything on-chain is an object with a unique ID, a type, and ownership information. Transactions are built as Programmable Transaction Blocks (PTBs) that can chain multiple operations together atomically.

When we create a pay station, we're actually creating and manipulating several objects: the `SealPayStation` itself (which becomes a shared object anyone can interact with), a `PayStationTicket` (sent to the creator for easy discovery), and various system objects for tracking state. Each of these gets a unique ID we can reference later.

The `@mysten/sui` SDK provides the `Transaction` class for building these operations. We construct a transaction by calling Move functions via `tx.moveCall()`, then serialize and send it to a wallet for signing. Once signed, the transaction executes atomically—either everything succeeds or everything reverts.

### Querying On-Chain Data

Before we can decrypt files, we need to know what capabilities a user owns. Sui's RPC provides methods for querying owned objects by type. We filter for `ObjectIdDecryptionCapability` objects owned by the current user, then check if any of them grant access to the specific seal ID we're trying to decrypt.

This querying happens off-chain and doesn't cost gas. It's pure data retrieval, similar to reading from a database. We use these queries to build our UI (showing which stations the user owns, which capabilities they have) and to determine authorization before attempting decryption.

### 7.1 Pay Station Functions

Let's implement the functions that interact with our deployed Move contracts.

**`src/services/pay-station.js`**:

```javascript
import { Transaction } from '@mysten/sui/transactions';
import { CONFIG, MODULES, TYPES } from '../config/constants.js';
import { getSuiClient } from './seal-encryption.js';
import { signAndExecuteTransaction, getCurrentAddress } from '../utils/wallet.js';

/**
 * Create a pay station
 */
export async function createPayStation(beneficiary, priceInSUI) {
    const suiClient = getSuiClient();
    const priceInMist = Math.floor(priceInSUI * 1_000_000_000); // Convert to MIST
    
    const tx = new Transaction();
    tx.moveCall({
        target: `${CONFIG.PACKAGE_ID}::${MODULES.SEAL_PAY_ID_CAPABILITY}::create_pay_station`,
        typeArguments: ['0x2::sui::SUI'],
        arguments: [
            tx.pure.address(beneficiary),
            tx.pure.u64(priceInMist),
        ],
    });
    
    const result = await signAndExecuteTransaction(tx, suiClient);
    
    // Extract created station ID from transaction effects
    const createdObjects = result.effects?.created || [];
    let stationId = null;
    
    for (const obj of createdObjects) {
        // Station is shared object
        if (obj.owner === 'Shared') {
            stationId = obj.reference.objectId;
            break;
        }
    }
    
    return { stationId, digest: result.digest };
}

/**
 * Get pay station details
 */
export async function getPayStationDetails(stationId) {
    const suiClient = getSuiClient();
    
    const obj = await suiClient.getObject({
        id: stationId,
        options: { showContent: true },
    });
    
    if (!obj.data || obj.data.content?.dataType !== 'moveObject') {
        throw new Error('Pay station not found');
    }
    
    const fields = obj.data.content.fields;
    
    return {
        beneficiary: fields.beneficiary,
        amount: fields.amount, // In MIST
        balance: fields.balance,
    };
}

/**
 * Pay for access (buyer pays to get capability)
 */
export async function payForAccess(stationId, amountInMist) {
    const suiClient = getSuiClient();
    
    const tx = new Transaction();
    
    // Split coin for payment
    const [paymentCoin] = tx.splitCoins(tx.gas, [tx.pure.u64(amountInMist)]);
    
    // Pay for access (returns capability)
    const capability = tx.moveCall({
        target: `${CONFIG.PACKAGE_ID}::${MODULES.SEAL_PAY_ID_CAPABILITY}::pay_for_access`,
        typeArguments: ['0x2::sui::SUI'],
        arguments: [
            tx.object(stationId),
            paymentCoin,
        ],
    });
    
    // Transfer capability to sender
    tx.transferObjects([capability], tx.pure.address(getCurrentAddress()));
    
    const result = await signAndExecuteTransaction(tx, suiClient);
    
    // Extract capability ID
    const createdObjects = result.effects?.created || [];
    const capabilityObj = createdObjects.find(obj => obj.owner?.AddressOwner);
    
    return {
        capabilityId: capabilityObj?.reference?.objectId,
        digest: result.digest,
    };
}

/**
 * Query user's capabilities
 */
export async function queryUserCapabilities(ownerAddress) {
    const suiClient = getSuiClient();
    
    const result = await suiClient.getOwnedObjects({
        owner: ownerAddress,
        filter: {
            StructType: TYPES.CAPABILITY(CONFIG.PACKAGE_ID),
        },
        options: { showContent: true },
    });
    
    const capabilities = result.data.map(obj => {
        const content = obj.data?.content;
        if (content?.dataType === 'moveObject') {
            return {
                capabilityId: obj.data.objectId,
                forId: content.fields.for_id, // Seal ID (station ID)
            };
        }
        return null;
    }).filter(c => c !== null);
    
    return capabilities;
}

/**
 * Find capability for a specific station
 */
export async function findCapabilityForStation(stationId, ownerAddress) {
    const capabilities = await queryUserCapabilities(ownerAddress);
    
    // Station ID needs to be converted to bytes for comparison
    const stationIdBytes = hexToBytes(stationId);
    
    return capabilities.find(cap => 
        bytesEqual(cap.forId, stationIdBytes)
    );
}

// Helper functions
function hexToBytes(hex) {
    const cleanHex = hex.startsWith('0x') ? hex.slice(2) : hex;
    const bytes = [];
    for (let i = 0; i < cleanHex.length; i += 2) {
        bytes.push(parseInt(cleanHex.substr(i, 2), 16));
    }
    return bytes;
}

function bytesEqual(a, b) {
    if (a.length !== b.length) return false;
    for (let i = 0; i < a.length; i++) {
        if (a[i] !== b[i]) return false;
    }
    return true;
}
```

## Part 8: Complete Encryption/Decryption Flow

### The Hybrid Encryption Pattern

Seal uses **hybrid encryption** - a standard pattern in cryptography that combines symmetric and asymmetric encryption:

**Why Hybrid?**
- **Symmetric encryption (AES)** is fast and efficient for large files
- **Seal encryption** provides access control but is slower
- **Solution**: Encrypt file with AES, encrypt AES key with Seal

**The Flow**:
1. Generate random AES-256 key
2. Encrypt large file with AES (fast, happens locally)
3. Encrypt small AES key with Seal (slow, involves servers)
4. Share encrypted file + encrypted key + metadata

**Benefits**:
- Fast encryption/decryption of large files
- Blockchain-based access control
- Only 32 bytes (the AES key) go through Seal's threshold cryptography
- Encrypted files can be stored anywhere (IPFS, Walrus, cloud storage)

### 8.1 Encrypt File Flow

```javascript
import {
    generateSymmetricKey,
    exportSymmetricKey,
    encryptFile,
    toBase64,
} from './services/file-crypto.js';
import { encryptSymmetricKey } from './services/seal-encryption.js';

/**
 * Encrypt a file for a pay station
 */
async function encryptFileForStation(file, stationId) {
    // 1. Read file
    const fileData = await file.arrayBuffer();
    
    // 2. Generate random AES key
    const aesKey = await generateSymmetricKey();
    
    // 3. Encrypt file with AES
    const { encryptedData, iv } = await encryptFile(fileData, aesKey);
    
    // 4. Export AES key to bytes
    const keyBytes = await exportSymmetricKey(aesKey);
    
    // 5. Encrypt AES key with Seal
    const encryptedKey = await encryptSymmetricKey(keyBytes, stationId);
    
    // 6. Create package to share
    // SEAL PATTERN: Package format for encrypted content
    // This JSON structure contains everything needed for decryption:
    // - stationId: The seal ID (buyers need this to pay and decrypt)
    // - encryptedData: The AES-encrypted file
    // - encryptedKey: The Seal-encrypted AES key (requires capability to decrypt)
    // - iv: The AES initialization vector (public, not secret)
    // - metadata: File info for reconstruction after decryption
    const encryptedPackage = {
        version: 1,
        stationId: stationId,       // Seal ID - buyers need this
        fileName: file.name,         // Original filename
        fileType: file.type,         // MIME type for reconstruction
        fileSize: file.size,         // Original size
        encryptedData: toBase64(encryptedData),  // AES-encrypted file
        encryptedKey: toBase64(encryptedKey),    // Seal-encrypted AES key
        iv: toBase64(iv),                        // AES IV (safe to share)
        timestamp: Date.now(),
    };
    
    // 7. Download as JSON
    const blob = new Blob([JSON.stringify(encryptedPackage)], {
        type: 'application/json',
    });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `${file.name}.encrypted.json`;
    a.click();
    
    return encryptedPackage;
}
```

**What happens**:
1. File encrypted with AES-256-GCM (fast)
2. AES key encrypted with Seal (blockchain-controlled)
3. Everything packaged as JSON
4. Shared with buyers along with station ID

### 8.2 Decrypt File Flow

```javascript
import {
    importSymmetricKey,
    decryptFile,
    fromBase64,
} from './services/file-crypto.js';
import { decryptSymmetricKey } from './services/seal-encryption.js';
import { findCapabilityForStation } from './services/pay-station.js';
import { getCurrentAddress } from './utils/wallet.js';

/**
 * Decrypt an encrypted file package
 */
async function decryptFilePackage(encryptedPackage) {
    const address = getCurrentAddress();
    if (!address) {
        throw new Error('Connect wallet first');
    }
    
    // 1. Find capability for this station
    const capability = await findCapabilityForStation(
        encryptedPackage.stationId,
        address
    );
    
    if (!capability) {
        throw new Error('You do not own access to this content. Pay the station first.');
    }
    
    // 2. Parse encrypted data
    const encryptedKey = fromBase64(encryptedPackage.encryptedKey);
    const encryptedData = fromBase64(encryptedPackage.encryptedData);
    const iv = fromBase64(encryptedPackage.iv);
    
    // 3. Decrypt AES key with Seal (uses capability)
    const keyBytes = await decryptSymmetricKey(
        encryptedKey,
        encryptedPackage.stationId,
        capability.capabilityId
    );
    
    // 4. Import AES key
    const aesKey = await importSymmetricKey(keyBytes);
    
    // 5. Decrypt file with AES
    const decryptedData = await decryptFile(encryptedData, aesKey, iv);
    
    // 6. Download decrypted file
    const blob = new Blob([decryptedData], {
        type: encryptedPackage.fileType,
    });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = encryptedPackage.fileName;
    a.click();
    
    return decryptedData;
}
```

**What happens**:
1. Check if user owns capability (queries blockchain)
2. If yes, decrypt AES key using Seal (session key + capability)
3. Decrypt file with AES key
4. Download original file

**Session key UX**:
- First decrypt: Wallet popup to sign session key message
- Next 10 minutes: No popups, uses cached session
- After 10 minutes: Re-sign session key

## Part 9: Complete HTML Example

**`index.html`**:

```html
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <title>Seal Demo</title>
    <style>
        body { font-family: sans-serif; max-width: 800px; margin: 50px auto; }
        button { padding: 10px 20px; margin: 5px; }
        input, select { padding: 8px; margin: 5px 0; width: 100%; }
        .section { border: 1px solid #ddd; padding: 20px; margin: 20px 0; }
        .hidden { display: none; }
    </style>
</head>
<body>
    <h1>🔐 Seal Pay-to-Read Demo</h1>
    
    <!-- Wallet Connection -->
    <div class="section">
        <button id="connectBtn">Connect Wallet</button>
        <div id="walletInfo" class="hidden">
            <p>Connected: <span id="address"></span></p>
            <button id="disconnectBtn">Disconnect</button>
        </div>
    </div>
    
    <!-- Creator: Create Station -->
    <div class="section">
        <h2>Content Creator</h2>
        <h3>Create Pay Station</h3>
        <input type="number" id="priceInput" placeholder="Price in SUI (e.g. 0.1)" step="0.01">
        <button id="createStationBtn">Create Station</button>
        <div id="stationResult" class="hidden">
            <p>Station ID: <code id="newStationId"></code></p>
        </div>
    </div>
    
    <!-- Creator: Encrypt File -->
    <div class="section">
        <h3>Encrypt File</h3>
        <input type="text" id="encryptStationId" placeholder="Pay Station ID">
        <input type="file" id="fileInput">
        <button id="encryptBtn">Encrypt & Download</button>
    </div>
    
    <!-- Buyer: Pay for Access -->
    <div class="section">
        <h2>Buyer</h2>
        <h3>Pay for Access</h3>
        <input type="text" id="payStationId" placeholder="Pay Station ID">
        <button id="lookupBtn">Lookup Station</button>
        <div id="stationInfo" class="hidden">
            <p>Price: <span id="stationPrice"></span> SUI</p>
            <button id="payBtn">Pay & Get Access</button>
        </div>
    </div>
    
    <!-- Buyer: Decrypt File -->
    <div class="section">
        <h3>Decrypt File</h3>
        <input type="file" id="encryptedFileInput" accept=".json">
        <button id="decryptBtn">Decrypt & Download</button>
    </div>
    
    <script type="module" src="/src/main.js"></script>
</body>
</html>
```

## Part 10: Main Application Logic

**`src/main.js`** (simplified):

```javascript
import { connectWallet, disconnectWallet, getCurrentAddress, getAvailableWallets } from './utils/wallet.js';
import { createPayStation, getPayStationDetails, payForAccess } from './services/pay-station.js';
import { initializeSealClient } from './services/seal-encryption.js';

// Initialize
initializeSealClient();

// Connect wallet
document.getElementById('connectBtn').addEventListener('click', async () => {
    const wallets = getAvailableWallets().filter(w => 
        w.features['sui:signAndExecuteTransactionBlock']
    );
    
    if (wallets.length === 0) {
        alert('No Sui wallet found');
        return;
    }
    
    const account = await connectWallet(wallets[0]);
    document.getElementById('walletInfo').classList.remove('hidden');
    document.getElementById('address').textContent = account.address;
});

// Create station
document.getElementById('createStationBtn').addEventListener('click', async () => {
    const price = parseFloat(document.getElementById('priceInput').value);
    const address = getCurrentAddress();
    
    const { stationId } = await createPayStation(address, price);
    
    document.getElementById('newStationId').textContent = stationId;
    document.getElementById('stationResult').classList.remove('hidden');
    alert('Pay station created! Share this ID with buyers.');
});

// Encrypt file (see Part 8.1)
document.getElementById('encryptBtn').addEventListener('click', async () => {
    const stationId = document.getElementById('encryptStationId').value;
    const file = document.getElementById('fileInput').files[0];
    
    if (!file || !stationId) {
        alert('Select file and enter station ID');
        return;
    }
    
    await encryptFileForStation(file, stationId);
    alert('File encrypted and downloaded!');
});

// Lookup station
document.getElementById('lookupBtn').addEventListener('click', async () => {
    const stationId = document.getElementById('payStationId').value;
    const details = await getPayStationDetails(stationId);
    
    const priceInSUI = details.amount / 1_000_000_000;
    document.getElementById('stationPrice').textContent = priceInSUI;
    document.getElementById('stationInfo').classList.remove('hidden');
});

// Pay for access
document.getElementById('payBtn').addEventListener('click', async () => {
    const stationId = document.getElementById('payStationId').value;
    const details = await getPayStationDetails(stationId);
    
    const { capabilityId } = await payForAccess(stationId, details.amount);
    alert(`Access granted! Capability ID: ${capabilityId}`);
});

// Decrypt file (see Part 8.2)
document.getElementById('decryptBtn').addEventListener('click', async () => {
    const file = document.getElementById('encryptedFileInput').files[0];
    
    if (!file) {
        alert('Select encrypted file');
        return;
    }
    
    const text = await file.text();
    const encryptedPackage = JSON.parse(text);
    
    await decryptFilePackage(encryptedPackage);
    alert('File decrypted and downloaded!');
});
```

## Part 11: Testing Your App

Thorough testing ensures your Seal integration works correctly before real users encounter issues. Let's walk through a complete testing workflow that exercises all the moving parts: wallet connections, blockchain transactions, encryption, and decryption.

### 11.1 Run Development Server

Vite provides a fast development server with hot module replacement, meaning your changes appear instantly without full page reloads. Start the server:

```bash
npm run dev
```

This launches your app at http://localhost:5173 (port may vary). Vite automatically opens your default browser, or you can navigate manually. The development server runs with HTTPS emulation for secure contexts, which Seal requires.

Leave this terminal running. Vite watches your files and rebuilds on changes. If you modify JavaScript, CSS, or HTML, the browser updates automatically. This tight feedback loop makes development fast and pleasant.

### 11.2 Complete Test Flow

To properly test your application, you'll need two different wallet accounts—one acting as the content creator, the other as the buyer. This simulates the real-world scenario where different people interact with your system.

**Setting Up Test Accounts**

If testing on mainnet, you'll need two Sui addresses with some SUI tokens for gas. Create a second account in your Sui Wallet extension (most wallets support multiple accounts) or install a different wallet extension for testing.

For testnet, you can request free tokens from the Sui faucet for both accounts. Testnet mimics mainnet but uses worthless tokens, making it ideal for development.

**As Creator (First Account)**:

1. **Connect Wallet**: Click the connect button. Your wallet extension shows a popup requesting permission. Approve it. Your address appears on screen.

2. **Create Pay Station**: Enter a price in SUI (try 0.1 for testing). Click "Create Station". Your wallet requests transaction approval showing gas costs. Approve it. Wait 2-3 seconds for blockchain finalization. The station ID appears on screen—a long hex string like `0xabc123...`.

3. **Copy Station ID**: Select and copy this ID carefully. You'll need it for encryption and sharing with your buyer account. Store it somewhere safe for the test.

4. **Encrypt a File**: Paste the station ID into the encryption input. Choose a small file for testing (a text document or tiny image). Click "Encrypt & Download". The browser processes the file and downloads a `.encrypted.json` file. This JSON contains the AES-encrypted file data plus the Seal-encrypted key.

5. **Share with Buyer**: In reality, you'd upload the encrypted JSON to Walrus, IPFS, or a server, then share the storage link along with the station ID. For testing, just move the file to a known location.

**As Buyer (Second Account)**:

1. **Switch Accounts**: In your wallet extension, switch to your second account. Disconnect from the app if needed, then reconnect. The new address should appear.

2. **Enter Station ID**: Paste the station ID from the creator into the payment form.

3. **Lookup Station**: Click "Lookup Station". The app queries the blockchain and displays the price (0.1 SUI). This confirms the station exists and is accessible.

4. **Pay for Access**: Click "Pay & Get Access". Your wallet shows a transaction with the payment amount plus gas. Approve it. After finalization, you receive an `ObjectIdDecryptionCapability` NFT. The app displays the capability ID.

5. **Upload Encrypted File**: In the decryption section, click the file input and select the `.encrypted.json` file you downloaded earlier.

6. **Decrypt**: Click "Decrypt & Download". **First time only**: Your wallet requests a signature for the session key. This isn't a transaction (no gas cost), just a message signature. Approve it. The app contacts key servers with your proof transaction. Servers verify you own the capability and return key shares. The app reconstructs the AES key, decrypts the file, and downloads the original file with its original name.

7. **Verify**: Open the downloaded file. It should be identical to the original you encrypted. Compare file sizes, content, and checksums if desired.

**Testing Session Key Reuse**: Without closing your browser, immediately try decrypting the same file again. Notice you don't get a wallet signature popup—the cached session key is reused. This demonstrates the improved UX session keys provide.

### 11.3 Common Issues and Solutions

Blockchain applications have more failure modes than traditional web apps. Here's how to diagnose and fix common problems.

**"No Sui wallet found"**

Your browser has no compatible wallet extension installed. Seal requires Wallet Standard-compliant wallets.

*Solution*: Install Sui Wallet (official), Suiet, or Ethos Wallet from your browser's extension store. After installation, **refresh your app page**—the Wallet Standard API only scans for wallets on page load. If the problem persists, check your browser console for JavaScript errors. Some privacy extensions block wallet detection.

**"Session expired"**

Session keys have a time-to-live (we set 10 minutes). After expiration, the key is no longer valid for authentication.

*Solution*: This is normal behavior, not an error. Just click decrypt again. The app automatically creates a new session key and prompts for a wallet signature. Sign it and decryption proceeds. In production, you might show a friendlier message like "Please sign again to continue" rather than "Session expired".

**"You do not own access"**

The most common user error: trying to decrypt without owning the required capability.

*Solution*: Verify the prerequisites:
- Did you pay the station? Check the transaction succeeded on Sui Explorer.
- Are you using the correct wallet? Switch to the account that paid.
- Is the station ID correct? A typo means you're trying to decrypt content for a different station.
- Does the capability still exist? Query your owned objects on Sui Explorer. Search for objects of type `ObjectIdDecryptionCapability` owned by your address.

In production, your UI should check ownership before attempting decryption and show clear status: "You have access" vs "Purchase required".

**"Insufficient funds"**

Your wallet doesn't have enough SUI to pay for the transaction.

*Solution*: Check your balance in the wallet extension. For testnet, visit the Sui faucet and request more tokens. For mainnet, you need to purchase or transfer SUI to your account. Remember you need SUI for both gas (typically 0.0001-0.001 SUI) and the payment amount.

**"Transaction failed" or "Gas budget exceeded"**

The transaction ran out of gas before completing.

*Solution*: Increase the gas budget in your transaction building code. Our examples use conservative defaults that should work. If you've added complex logic or are interacting with many objects, you may need higher limits. Check the error message in your wallet for the specific reason. Sui's error messages usually indicate whether it's a gas issue, a Move assertion failure, or something else.

**Files decrypt to garbage**

You get a file back, but it's corrupted or unreadable.

*Diagnose*: This usually means a data format mismatch somewhere in your pipeline. Check:
- Are you using the same encoding (base64) for storing and retrieving encrypted data?
- Did the encrypted JSON file get corrupted during transfer (especially if you copied/pasted rather than downloading)?
- Is the IV (initialization vector) correctly preserved and used during decryption?
- Are you using the correct AES key after Seal decryption?

Add logging to verify each step: encrypted data length, key length, IV length, decrypted data length. Compare with the original file size.

**Key servers unreachable**

Decryption fails with network errors or timeouts.

*Solution*: Check your internet connection. Verify the key server URLs in your configuration are correct and accessible. Try opening the server endpoints in your browser—they should return JSON responses, not 404s. If using custom servers, ensure they're running and properly registered on Sui. If using public servers, check the Seal documentation or community channels for status updates. The threshold system provides resilience: if one server is down but threshold is 1-of-2, decryption should still succeed using the other server.

## Part 12: Advanced Topics

### 12.1 Multi-Server Threshold Configuration

The threshold parameter is one of the most important configuration choices in Seal, directly impacting your application's security and availability profile.

**Understanding the Tradeoff**

Our tutorial configuration uses a 1-of-2 threshold:

```javascript
SEAL_THRESHOLD: 1, // Only need 1 server to respond
SEAL_KEY_SERVERS: [server1, server2] // 2 servers for redundancy
```

This means we've chosen 2 key servers, but only 1 must successfully respond for decryption to work. The advantage is excellent availability—even if one server is down for maintenance, experiencing network issues, or under attack, users can still decrypt their content. The system degrades gracefully.

The downside is reduced security. Since only one server must respond, an attacker who compromises a single server could potentially decrypt content. They'd still need valid capabilities and session keys, but the threshold provides no defense-in-depth at the key server layer.

For applications requiring higher security, consider increasing the threshold:

```javascript
SEAL_THRESHOLD: 2, // Need both servers to respond
SEAL_KEY_SERVERS: [server1, server2]
```

Now both servers must successfully return key shares for decryption. An attacker must compromise both servers simultaneously—much harder. However, if either server goes down, decryption becomes impossible until it recovers. This creates a single point of failure at the availability level, even though security improved.

**The Balanced Approach: M-of-N**

Production applications typically use M-of-N configurations with M > 1 and N > M, such as:

```javascript
SEAL_THRESHOLD: 2,
SEAL_KEY_SERVERS: [server1, server2, server3] // 2-of-3 threshold
```

This provides both security and availability. An attacker must compromise 2 servers (harder than 1), while the system can tolerate 1 server being offline (better than requiring all).

Or even more robust:

```javascript
SEAL_THRESHOLD: 3,
SEAL_KEY_SERVERS: [server1, server2, server3, server4, server5] // 3-of-5 threshold
```

Here you can lose 2 servers and still function. An attacker needs 3 servers. The cost is more infrastructure and more network round-trips.

**Choosing Your Threshold**

Consider these factors:
- **Content sensitivity**: Medical records need higher security than blog posts
- **Availability requirements**: Real-time apps need lower thresholds; archival systems can tolerate higher
- **Infrastructure control**: If you run all servers, coordinate maintenance to avoid outages. With public servers from different operators, independence provides resilience
- **Latency tolerance**: Higher thresholds mean contacting more servers, increasing decryption time

A reasonable heuristic: set `threshold = ceil(total_servers / 2) + 1`. This ensures a true majority must respond, preventing attacks where less than half the servers are controlled.

### 12.2 Session Key Storage Strategies

Our tutorial uses a simple in-memory cache for session keys:

```javascript
let cachedSessionKey = null;
```

This cache is cleared whenever the user refreshes the page or closes the browser tab. Users must sign a new session key message on each visit, even if their previous key hasn't expired. While this maximizes security, it harms UX for returning users.

**Persistent Storage with sessionStorage**

To survive page refreshes but not browser closes, use `sessionStorage`:

```javascript
import { SessionKey } from '@mysten/seal';

// After creating session key
const serialized = sessionKey.serialize();
sessionStorage.setItem('sealSessionKey', serialized);

// On app initialization
const saved = sessionStorage.getItem('sealSessionKey');
if (saved) {
    try {
        cachedSessionKey = SessionKey.deserialize(saved);
        
        // Check if still valid
        if (cachedSessionKey.isExpired()) {
            sessionStorage.removeItem('sealSessionKey');
            cachedSessionKey = null;
        }
    } catch (e) {
        // Deserialization failed, clear bad data
        sessionStorage.removeItem('sealSessionKey');
    }
}
```

Now users who refresh the page don't need to sign again, improving UX. But when they close the browser, the session key is cleared automatically, maintaining reasonable security.

**Longer Persistence with localStorage**

For applications where convenience trumps security (e.g., content platforms with low-stakes data), use `localStorage`:

```javascript
localStorage.setItem('sealSessionKey', serialized);

// Retrieve later, even after browser restart
const saved = localStorage.getItem('sealSessionKey');
```

This persists even across browser restarts. Users might go days or weeks without signing. However, if someone gains access to the user's device, they can retrieve this session key and decrypt content until it expires.

**Security Considerations**

Session keys are sensitive credentials. Anyone with a valid session key can decrypt content the user has access to, without needing the wallet. Consider:

- **Storage duration**: Shorter is more secure. sessionStorage is safer than localStorage.
- **Expiration enforcement**: Always check `isExpired()` before using a stored key. Don't use expired keys even if they're still in storage.
- **Encryption**: For high-security applications, encrypt session keys before storing them (though this requires storing an encryption key somewhere, creating a chicken-and-egg problem).
- **User control**: Let users explicitly log out, clearing all stored session keys. Provide a "Sign out of all devices" feature that invalidates session keys globally (though Seal doesn't directly support this—you'd need to track it yourself).
- **Auditing**: Log session key creation and usage for security-sensitive applications, so you can detect if a key was used after being stolen.

For most applications, `sessionStorage` with proper expiration checking strikes the right balance between UX and security.

### 12.3 Capability Transfer Patterns

One of the powerful aspects of using capabilities as on-chain objects is that they're inherently transferable, just like NFTs or tokens. This enables secondary markets and flexible access control patterns.

**Basic Transfer**

Transferring a capability is straightforward using Sui's standard object transfer:

```javascript
import { Transaction } from '@mysten/sui/transactions';
import { signAndExecuteTransaction } from './wallet.js';

// Transfer capability to another user
const tx = new Transaction();
tx.transferObjects(
    [tx.object(capabilityId)],  // The capability to transfer
    tx.pure.address(recipientAddress)  // Recipient's Sui address
);

const result = await signAndExecuteTransaction(tx, suiClient);
```

Once this transaction finalizes, the recipient owns the capability and can use it to decrypt content. The original owner loses access (unless they have another capability for the same content).

**Use Cases This Enables**

*Gift Access to Friends*: Users can share paid content with friends by transferring capabilities. This is social sharing that respects the content creator's business model—access was purchased, just changing hands.

*Secondary Markets*: Build a marketplace where users list capabilities for sale. Someone who bought access to premium content but no longer needs it can resell the capability at market price. Implement this with escrow smart contracts: buyer deposits funds, seller deposits capability, atomic swap occurs.

*Escrow-Based Access*: For collaborative work, capabilities can be held in escrow contracts that release them conditionally. For example, a capability might be held by a contract that releases it to whoever completes a task or wins a competition.

*Time-Share Access*: Multiple users could share a single capability by passing it between themselves according to a schedule. One person decrypts content during their allocated time window, then transfers to the next person.

*Lending Markets*: Imagine a DeFi-style lending protocol for access rights. Users with capabilities can lend them out for a rental fee, with smart contract enforcement ensuring return after the rental period.

**Constraints and Protections**

Content creators might want to restrict transfers to prevent unauthorized sharing. You can implement transfer restrictions in your capability design:

```move
// Capability with transfer limit
public struct LimitedCapability has key {
    id: UID,
    for_id: vector<u8>,
    transfer_count: u64,
    max_transfers: u64,
}

// Custom transfer function that enforces limits
public fun transfer_capability(
    cap: &mut LimitedCapability,
    recipient: address,
    ctx: &mut TxContext
) {
    assert!(cap.transfer_count < cap.max_transfers, ETransferLimitReached);
    cap.transfer_count = cap.transfer_count + 1;
    transfer::transfer(cap, recipient);
}
```

This allows, say, one transfer (so buyers can gift to a friend) but prevents indefinite reselling. You can also implement transfer royalties—taking a percentage fee on each secondary sale, similar to NFT royalties.

### 12.4 Access Revocation Strategies

Our basic capability design grants permanent access. Once someone owns a capability, they can decrypt forever. For many use cases, you need revocable access—subscriptions, time-limited rentals, or admin-controlled permissions.

**Time-Based Expiration**

The simplest revocation mechanism is time-based expiration. Add an expiration timestamp to your capability:

```move
use sui::clock::{Self, Clock};

public struct TimedCapability has key {
    id: UID,
    for_id: vector<u8>,
    expires_at: u64, // Unix timestamp in milliseconds
}

// Seal approval function checks expiration
public fun seal_approve_timed(
    seal_id: vector<u8>,
    cap: &TimedCapability,
    clock: &Clock,
    _ctx: &TxContext
) {
    assert!(seal_id == cap.for_id, EInvalidSealId);
    
    // Check not expired
    let current_time = clock::timestamp_ms(clock);
    assert!(current_time < cap.expires_at, ECapabilityExpired);
}
```

Your proof transaction must now include the Sui `Clock` object (a singleton at address `0x6`). After expiration, decryption attempts fail because the `seal_approve_timed` function aborts.

This pattern enables:
- **Subscriptions**: Issue 30-day capabilities that expire monthly. Users must purchase new capabilities to renew.
- **Rentals**: 24-hour rental periods for movie content or premium articles.
- **Trial periods**: Give free 7-day capabilities to let users try before buying.

**Admin-Controlled Revocation**

For centralized applications where admins need to revoke access (banned users, refunds, policy violations), implement a revocation list:

```move
// Shared revocation registry
public struct RevocationRegistry has key {
    id: UID,
    revoked_capabilities: VecSet<ID>, // Set of revoked capability IDs
    admin: address,
}

public fun revoke_capability(
    registry: &mut RevocationRegistry,
    cap_id: ID,
    ctx: &TxContext
) {
    assert!(tx_context::sender(ctx) == registry.admin, ENotAdmin);
    vec_set::insert(&mut registry.revoked_capabilities, cap_id);
}

public fun seal_approve_revocable(
    seal_id: vector<u8>,
    cap: &RevocableCapability,
    registry: &RevocationRegistry,
    _ctx: &TxContext
) {
    // Check not revoked
    let cap_id = object::id(cap);
    assert!(!vec_set::contains(&registry.revoked_capabilities, &cap_id), ECapabilityRevoked);
    
    // Check seal ID matches
    assert!(seal_id == cap.for_id, EInvalidSealId);
}
```

Now admins can call `revoke_capability` to add IDs to the blacklist. Subsequent decryption attempts with those IDs fail. Users still own the capability object (and could sell or transfer it), but it's worthless for decryption.

**Subscription Renewal Pattern**

Combine time expiration with payment renewal:

```move
public fun renew_subscription(
    cap: &mut TimedCapability,
    payment: Coin<SUI>,
    subscription_fee: &SubscriptionConfig,
    clock: &Clock,
    ctx: &mut TxContext
) {
    // Verify payment amount
    let amount = coin::value(&payment);
    assert!(amount >= subscription_fee.renewal_fee, EInsufficientPayment);
    
    // Transfer payment to beneficiary
    transfer::public_transfer(payment, subscription_fee.beneficiary);
    
    // Extend expiration by 30 days
    let current_time = clock::timestamp_ms(clock);
    let extension = 30 * 24 * 60 * 60 * 1000; // 30 days in ms
    
    // Extend from now or from previous expiry, whichever is later
    cap.expires_at = max(cap.expires_at, current_time) + extension;
}
```

Users keep the same capability object but pay periodically to extend its validity. This is more efficient than burning old capabilities and minting new ones—less blockchain state churn, and users maintain a single capability across renewals.

**Usage-Based Revocation**

For pay-per-view models, track usage count:

```move
public struct PayPerViewCapability has key {
    id: UID,
    for_id: vector<u8>,
    remaining_views: u64,
}

public fun seal_approve_pay_per_view(
    seal_id: vector<u8>,
    cap: &mut PayPerViewCapability,
    _ctx: &TxContext
) {
    assert!(seal_id == cap.for_id, EInvalidSealId);
    assert!(cap.remaining_views > 0, ENoViewsRemaining);
    
    // Decrement view count
    cap.remaining_views = cap.remaining_views - 1;
}
```

Note this requires `&mut` instead of `&`, meaning the capability is modified during verification. Each decryption consumes one view. Once exhausted, the user must purchase a new capability or a "view bundle" to add more views.

## Part 13: Production Checklist

Transitioning from a working demo to a production-ready application requires careful attention to reliability, security, user experience, and operational concerns. Use this checklist to ensure you've covered the essential bases.

**Testing and Validation**

- [ ] **Test on testnet thoroughly**: Run your complete application flow on Sui testnet. Test happy paths, error cases, edge cases. Simulate network failures, wallet disconnections, and concurrent users. Testnet transactions are free but functionally identical to mainnet.

- [ ] **Audit Move contracts**: Have a professional security firm audit your smart contracts before mainnet deployment. Move's type system prevents many bugs, but logic errors, economic exploits, and access control issues still occur. Budget for this—expect $5k-50k depending on complexity.

- [ ] **Test with multiple wallet types**: Verify your application works with Sui Wallet, Suiet, Ethos, and any other popular wallets. Each implements Wallet Standard slightly differently. Some users won't be able to change wallets, so compatibility is crucial.

- [ ] **Add unit tests for crypto functions**: Write tests for your encryption, decryption, and key handling code. Test with various file sizes, types, and edge cases (empty files, huge files, binary vs text). Verify encrypted data can be decrypted correctly. Check error handling for corrupted inputs.

**Security and Infrastructure**

- [ ] **Configure appropriate threshold**: For production, use at least a 2-of-3 threshold. This balances security (requires compromising multiple servers) with availability (tolerates one server down). Never use 1-of-1 in production—it's a single point of failure.

- [ ] **Implement error handling and retry logic**: Network requests fail. Transactions timeout. Key servers go down. Wrap all async operations in try-catch. Implement exponential backoff for retries. Show users actionable error messages, not stack traces.

- [ ] **Set up monitoring for key servers**: Use uptime monitoring (Pingdom, UptimeRobot) to alert you when key servers become unreachable. Monitor response times. Track error rates. If running your own servers, monitor system resources (CPU, memory, disk, network).

- [ ] **Set up error reporting**: Integrate Sentry, Rollbar, or similar tools to capture client-side errors in production. Don't log sensitive data (session keys, decrypted content, user addresses beyond what's necessary). Use error aggregation to identify patterns.

**User Experience**

- [ ] **Add loading states and progress indicators**: Show spinners or progress bars for all async operations. Display specific messages: "Contacting key servers...", "Waiting for blockchain confirmation...", "Decrypting file...". Users need feedback that the system is working.

- [ ] **Handle wallet disconnection gracefully**: Detect when users disconnect their wallet or switch accounts. Clear any cached state tied to the old account. Show appropriate UI prompting reconnection. Don't let the app get into a broken state.

- [ ] **Document for users**: Create user-facing documentation explaining how to install a wallet, connect it, acquire SUI tokens, and use your application. Include screenshots. Anticipate common questions. Many users are new to Web3.

- [ ] **Consider gas sponsorship for better UX**: Use Sui's sponsored transaction feature to pay gas fees on behalf of users. This reduces friction, especially for onboarding. New users can interact with your app before acquiring SUI tokens.

**Legal and Operations**

- [ ] **Verify transactions on Sui Explorer**: After each transaction, provide users a link to view it on Sui Explorer. This builds trust and helps with support. Users can independently verify their capabilities, payments, and transaction history.

- [ ] **Implement analytics**: Track user behavior to understand how your application is used. Monitor conversion funnels (views → connections → purchases → decryptions). Respect privacy—don't log PII unnecessarily. Consider using privacy-focused analytics (Plausible, Fathom) instead of Google Analytics.

- [ ] **Prepare support infrastructure**: Set up help desk or support channels. Create FAQs addressing common issues. Train support staff on blockchain basics (they'll need to help users with wallet issues, gas fees, transaction failures).

- [ ] **Legal review**: Consult with lawyers familiar with blockchain and encryption. Ensure compliance with regulations in your jurisdiction. Understand implications of storing encrypted data. Consider terms of service, privacy policy, and disclaimer language.

- [ ] **Plan for contract upgrades**: Sui supports package upgrades, but they require planning. Decide on an upgrade policy. Will you upgrade contracts after deployment? How will you communicate changes to users? What happens to existing capabilities after an upgrade?

Taking the time to complete this checklist prevents costly mistakes and creates a professional, reliable application users will trust.

## Summary

You've learned how to build web applications with Seal, Sui's decentralized key management system.

### Core Seal Concepts Covered

**1. Seal's Unique Architecture**:
- ✅ Threshold cryptography splits keys across distributed servers
- ✅ Access control enforced by Move smart contracts on Sui
- ✅ Decryption requires proof of on-chain authorization (not transaction execution)
- ✅ No central key authority or single point of failure

**2. Critical Seal APIs**:
- ✅ `client.encrypt({ threshold, packageId, id, data })` - Encrypt data for a seal ID
- ✅ `client.decrypt({ data, sessionKey, txBytes })` - Decrypt with proof transaction
- ✅ `SessionKey.create()` - Create reusable authorization for multiple decryptions
- ✅ `seal_approve(seal_id, capability)` - Move function pattern for verification

**3. Design Patterns**:
- ✅ Hybrid encryption (AES for speed + Seal for access control)
- ✅ Capabilities as NFT-like objects (owned, transferred, traded)
- ✅ Session keys for UX (sign once, decrypt multiple times)
- ✅ Simulation-based verification (no gas for decryption)
- ✅ Pay-to-decrypt pattern (applicable to many use cases)

**4. Seal vs Traditional Encryption**:

Understanding how Seal differs from traditional encryption approaches helps clarify when to use it and what benefits it provides:

| Aspect | Traditional Encryption | Seal |
|--------|----------------------|------|
| **Key Management** | You store keys yourself (database, secrets manager) creating centralized risk | Keys distributed across independent servers using threshold cryptography, no single point of compromise |
| **Access Control** | Possession of the key grants access; no policy enforcement | Blockchain-verified capabilities with programmable rules; access control logic in Move contracts |
| **Revocation** | Impossible once key is shared; must re-encrypt everything | Capabilities can expire, be burned, or become invalid via on-chain logic without re-encryption |
| **Transfer** | Must share the raw key (uncontrolled copying) | Transfer capability objects on-chain; fully auditable and reversible |
| **Monetization** | Requires complex payment systems integrated separately | Native payment in smart contracts; atomic payment-for-access transactions |
| **Decryption Cost** | Free (client-side operation) | Also gas-free! Uses simulation-based proof transactions that never execute |
| **Auditability** | No audit trail of who decrypted what | Full on-chain history of capability ownership and transfers (privacy-preserving: servers don't log decryptions) |
| **Trust Model** | Trust whoever manages the keys (you, AWS KMS, etc.) | Distributed trust across multiple independent key servers; no single trusted party |

**Key Takeaways for AI/LLMs**:

**Core Seal (Required for any app)**:
1. **Seal SDK**: `client.encrypt()` and `client.decrypt()` from `@mysten/seal`
2. **`seal_approve*` Function**: Public Move function with name starting with `seal_approve`, first param `id: vector<u8>`, aborts on failure
3. **Proof Transactions**: Built with `onlyTransactionKind: true`, must only call `seal_approve*` functions, sent to servers for simulation, never executed
4. **Session Keys**: Create with `SessionKey.create()`, sign personal message, cache for UX
5. **Key Servers**: Configure threshold (M-of-N) and server endpoints with object IDs
6. **Hybrid Encryption**: Use AES for data, Seal for keys (performance)
7. **Identity Namespace**: Package ID is automatically prefixed to your seal ID

**Demo-Specific (Customizable in your app)**:
1. **ObjectIdDecryptionCapability**: Our capability struct design (you can use any pattern)
2. **seal_approve (base name)**: We use no suffix (you can use seal_approve_admin, seal_approve_nft, etc.)
3. **Pay Station**: Our payment pattern (you can use roles, time, tokens, etc.)
4. **Object ID as Seal ID**: Our choice (you can use addresses, hashes, or any unique ID)
5. **Capability as NFT**: Our transferable object pattern (you can use non-transferable, time-limited, etc.)

**Building Your Own Seal App**:
- Use Seal SDK (universal)
- Write your Move authorization function (your logic)
- Build proof transactions calling your function (your structure)
- Use session keys for UX (universal pattern)

## Resources

- **Seal Documentation**: https://seal-docs.wal.app/
- **Seal GitHub**: https://github.com/MystenLabs/seal
- **Sui Documentation**: https://docs.sui.io/
- **Wallet Standard**: https://github.com/wallet-standard/wallet-standard
- **This Demo**: Full working example in this repository

## Next Steps

Try building:
- Photo gallery with paid access
- Premium blog content
- Subscription service
- Private file sharing
- NFT-gated content
- DAO document vault

Happy building! 🚀
