# Seal Caching Architecture

## Overview

This application implements a **two-level caching strategy** to optimize decryption performance when using Seal IBE (Identity-Based Encryption).

## Architecture Layers

### Layer 1: IBE User Secret Keys (USK) Cache

**Location**: Managed internally by the Seal SDK

**What is cached**: IBE "derived keys" (User Secret Keys) returned from Seal servers

**Cache Key**: `full_id = SHA3(packageId || id)`

**Scope**: Per pay station identity (all files with same `packageId + id`)

**Storage**: In-memory within the `SealClient` instance

**Lifetime**: Duration of the `SealClient` instance (page reload clears)

#### How it works:

```javascript
// First decryption for a pay station
const client = new SealClient({ ... });

// Seal SDK flow:
// 1. User calls client.decrypt(...)
// 2. SDK computes full_id = hash(packageId + id)
// 3. SDK checks internal cache for full_id
// 4. Cache MISS → query Seal servers via ElGamal-encrypted request
// 5. Servers return IBE user secret keys (USKs) for that full_id
// 6. SDK caches USKs internally by full_id
// 7. SDK uses USKs to decrypt the wrapped symmetric key

// Second decryption for SAME pay station (different file)
// 1. User calls client.decrypt(...) with same packageId+id
// 2. SDK computes same full_id
// 3. SDK checks internal cache for full_id
// 4. Cache HIT → use cached USKs (no server query!)
// 5. SDK uses cached USKs to decrypt the wrapped symmetric key
```

**Performance Impact**:
- **First decrypt**: ~200-500ms (network roundtrip to Seal servers)
- **Subsequent decrypts**: ~10-50ms (local IBE decrypt only)

**Key Insight**: Multiple files encrypted for the same pay station ID can reuse the same cached USKs. This is the power of IBE - one "identity" (pay station) can decrypt many ciphertexts.

---

### Layer 2: Symmetric AES Keys Cache

**Location**: Managed by our application in `localStorage`

**What is cached**: Decrypted AES-256-GCM symmetric keys (32 bytes each)

**Cache Key**: `seal-key-cache-{stationId}-{encryptedKeyFingerprint}`
- `stationId`: Pay station object ID
- `encryptedKeyFingerprint`: First 16 chars of base64-encoded encrypted key

**Scope**: Per individual encrypted file

**Storage**: Browser `localStorage` (persistent across page reloads)

**Lifetime**: Indefinite until manually purged

#### How it works:

```javascript
// First decryption of a file
// 1. Check Layer 2 cache → MISS
// 2. Check Layer 1 cache (Seal SDK) → MISS (first time)
// 3. Query Seal servers for USKs
// 4. Use USKs to decrypt wrapped AES key
// 5. Store AES key in Layer 2 cache
// 6. Use AES key to decrypt file

// Second decryption of SAME file
// 1. Check Layer 2 cache → HIT!
// 2. Use cached AES key to decrypt file (skip ALL crypto operations)

// Second decryption of DIFFERENT file (same pay station)
// 1. Check Layer 2 cache → MISS (different file = different AES key)
// 2. Check Layer 1 cache (Seal SDK) → HIT (same pay station)
// 3. Use cached USKs to decrypt wrapped AES key (no server query)
// 4. Store AES key in Layer 2 cache
// 5. Use AES key to decrypt file
```

**Performance Impact**:
- **First decrypt**: ~200-500ms (Layer 1 query) + ~10ms (AES decrypt)
- **Same file, later**: ~10ms (just AES decrypt, skip all IBE)
- **Different file, same station**: ~50ms (Layer 1 IBE + AES decrypt, no server query)

---

## Implementation Details

### Current Caching Strategy

```javascript
// From main.js - decrypt flow

// Check Layer 2: localStorage cache
const cachedKey = getCachedSymmetricKey(
    encryptedPackage.payStationId, 
    encryptedPackage.encryptedKey
);

if (cachedKey) {
    // Cache HIT - instant decryption
    symmetricKeyBytes = cachedKey;
} else {
    // Cache MISS - decrypt with Seal
    // Layer 1 (SDK) will handle USK caching automatically
    const encryptedKeyBytes = fromBase64(encryptedPackage.encryptedKey);
    symmetricKeyBytes = await decryptSymmetricKey(
        encryptedKeyBytes,
        encryptedPackage.payStationId,
        capabilityId
    );
    
    // Store in Layer 2 cache
    cacheSymmetricKey(
        encryptedPackage.payStationId, 
        encryptedPackage.encryptedKey, 
        symmetricKeyBytes
    );
}
```

### Cache Storage Format

**Layer 1 (Seal SDK internal)**:
```javascript
// Not directly accessible - managed by SDK
// Conceptually:
{
  "full_id_hash": {
    "server_1_object_id": G1Element (USK),
    "server_2_object_id": G1Element (USK)
  }
}
```

**Layer 2 (localStorage)**:
```javascript
{
  "seal-key-cache-0xABC123...-abcd1234": {
    "stationId": "0xABC123...",
    "keyFingerprint": "abcd1234...",
    "symmetricKey": [242, 18, 95, ...], // 32 bytes
    "cachedAt": 1737568234567
  }
}
```

---

## Security Considerations

### Layer 1 (USK Cache)
- **Risk**: Low - keys cleared on page reload
- **Scope**: Keys can decrypt ANY file for that pay station
- **Mitigation**: In-memory only, short-lived (session duration)

### Layer 2 (AES Key Cache)
- **Risk**: Medium - persistent across sessions
- **Scope**: Each key decrypts exactly ONE specific file
- **Mitigation**: 
  - User-controlled (view/purge UI)
  - Per-file granularity limits blast radius
  - Keys useless without corresponding encrypted file

### Cache Leakage Scenarios

1. **Malicious JavaScript**: Could read localStorage and steal Layer 2 keys
   - **Impact**: Attacker can decrypt specific cached files
   - **Limitation**: Still needs the encrypted file packages

2. **XSS Attack**: Could access both cache layers
   - **Impact**: Attacker can decrypt all cached files + new files for cached stations
   - **Mitigation**: Standard XSS protections (CSP, sanitization)

3. **Physical Access**: User's localStorage is readable
   - **Impact**: Cached AES keys exposed
   - **Limitation**: Still need encrypted files + pay station context

---

## Cache Management UI

Users can manage Layer 2 cache via:

1. **View Cached Keys**: Display all cached entries with metadata
2. **Purge All Cache**: Clear all cached AES keys
3. **Remove Individual Key**: Delete specific cache entry

**Note**: Layer 1 (SDK) cache cannot be managed - it's automatically cleared on page reload.

---

## Performance Metrics

### Scenario A: First-time user, new pay station, new file
1. Query Seal servers → 300ms
2. IBE decrypt wrapped key → 20ms
3. AES-GCM decrypt file → 10ms
**Total**: ~330ms

### Scenario B: Same user, same pay station, different file (later in session)
1. Layer 1 cache HIT → 0ms (no server query)
2. IBE decrypt wrapped key → 20ms
3. AES-GCM decrypt file → 10ms
**Total**: ~30ms (90% faster)

### Scenario C: Same user, same file (re-decrypt after page reload)
1. Layer 2 cache HIT → 0ms
2. AES-GCM decrypt file → 10ms
**Total**: ~10ms (97% faster)

---

## Alternative Caching Strategies (Not Implemented)

### Option 1: Cache Only USKs (Layer 1)
**Pros**: 
- Simpler architecture
- Less storage used
- Works for all files per station

**Cons**:
- Still need IBE decrypt (20ms) per file
- No benefit for re-decrypting same file

### Option 2: Cache Only AES Keys (Layer 2) - Current Implementation
**Pros**:
- Fastest for repeat decrypts of same file
- Persistent across sessions
- User-manageable

**Cons**:
- Seal query needed for each unique file
- More storage per file

### Option 3: Both Layers (Current Implementation)
**Pros**:
- Best of both worlds
- Optimal for all usage patterns

**Cons**:
- More complex
- Two caches to manage

---

## Recommendations

### For Developers

1. **Reuse SealClient instances**: Keep one client per pay station package to maximize Layer 1 benefits
2. **Consider TTL for Layer 2**: Add expiration to localStorage keys (e.g., 7-day TTL)
3. **Monitor cache size**: Implement size limits (e.g., max 100 cached keys)
4. **Add cache warming**: Pre-fetch USKs for known pay stations

### For Users

1. **Purge cache regularly**: Use "Purge All Cache" if concerned about security
2. **Understand trade-offs**: Faster decryption vs. cached sensitive material
3. **Per-file risk**: Each cache entry only affects one specific file

---

## References

- Seal SDK Documentation: https://github.com/MystenLabs/seal
- Seal Design Paper: https://github.com/MystenLabs/seal/tree/main/docs/Design.md
- IBE Overview: https://en.wikipedia.org/wiki/Identity-based_encryption
