# Security Audit: Seal Pay-to-Read Demo

**Audit Date:** 22 January 2026  
**Auditor:** Security Analysis  
**Scope:** Key generation, randomness, encryption processes, and cryptographic implementation

---

## Executive Summary

This audit examines the cryptographic security of the Seal Pay-to-Read web application, focusing on key generation, randomness sources, encryption algorithms, and key management. The application implements a hybrid encryption scheme combining Web Crypto API (AES-256-GCM) with Seal SDK (Identity-Based Encryption).

**Overall Assessment:** **HIGH SECURITY** *(Updated: 22 Jan 2026)*

**UPDATE:** Critical security improvements have been implemented:
- ✅ **2-of-2 key server threshold** now active (Studio Mirai + Overclock)
- ✅ **Key server verification enabled** - MITM protection in place
- ✅ **Multiple independent operators** - no single point of compromise

The implementation demonstrates strong cryptographic foundations with appropriate use of modern standards and has addressed the most critical security concerns from the initial assessment.

---

## 1. Key Generation Analysis

### 1.1 Symmetric Key Generation (AES-256)

**Location:** `/src/services/file-crypto.js:10-19`

```javascript
export async function generateSymmetricKey() {
    return await crypto.subtle.generateKey(
        {
            name: 'AES-GCM',
            length: 256,
        },
        true, // extractable
        ['encrypt', 'decrypt']
    );
}
```

**✅ STRENGTHS:**
- Uses Web Crypto API (`crypto.subtle`), which leverages OS-level CSPRNG (Cryptographically Secure Pseudo-Random Number Generator)
- 256-bit key length provides strong security margin
- Keys are properly marked as extractable for encryption wrapping

**⚠️ CONCERNS:**
- Keys are marked as `extractable: true`, which allows export. While necessary for the Seal wrapping scheme, this increases risk if JavaScript execution environment is compromised
- No key derivation function (KDF) - relies entirely on RNG quality

**RECOMMENDATION:** 
- Consider implementing key derivation from high-entropy sources if additional security layers are needed
- Document that extractable keys are required for the hybrid encryption scheme

**RISK LEVEL:** LOW (appropriate for use case)

---

### 1.2 Session Key Generation (Seal SDK)

**Location:** `/src/services/seal-encryption.js:74-80`

```javascript
const sessionKey = await SessionKey.create({
    address: userAddress,
    packageId: packageId,
    ttlMin: CONFIG.SESSION_KEY_TTL_MIN,
    suiClient,
});
```

**✅ STRENGTHS:**
- Delegates to Seal SDK, which implements proper ephemeral key generation
- Time-to-live (TTL) of 10 minutes limits exposure window
- Session keys require user signature for activation
- In-memory storage only (localStorage persistence removed) - sessions expire on page reload

**⚠️ CONCERNS:**
- No visibility into Seal SDK's internal key generation - trust in external library
- Session key signature scheme not audited (relies on Seal SDK implementation)

**RECOMMENDATION:**
- Review Seal SDK source code independently
- Consider implementing session key rotation for long-lived sessions
- Document that session keys are ephemeral and non-persistent

**RISK LEVEL:** LOW-MODERATE (external dependency)

---

## 2. Randomness Sources

### 2.1 Initialization Vector (IV) Generation

**Location:** `/src/services/file-crypto.js:57`

```javascript
const iv = crypto.getRandomValues(new Uint8Array(12));
```

**✅ STRENGTHS:**
- Uses `crypto.getRandomValues()`, which is cryptographically secure
- 96-bit (12-byte) IV is optimal for AES-GCM mode
- Fresh IV generated for each encryption operation (no IV reuse)

**⚠️ CONCERNS:**
- None. This is the correct approach for GCM mode IVs

**CRITICAL:** AES-GCM security breaks catastrophically if the same IV is reused with the same key. Current implementation correctly generates unique IVs per encryption.

**RECOMMENDATION:** 
- Add explicit comments warning about IV reuse dangers
- Consider adding IV reuse detection in development/test modes

**RISK LEVEL:** VERY LOW (best practice followed)

---

### 2.2 CSPRNG Quality

**Analysis:**

The application relies on browser-provided `crypto.getRandomValues()` for all randomness:

1. **Browser Implementation:** Modern browsers (Chrome 11+, Firefox 26+, Safari 6.1+) implement `crypto.getRandomValues()` using:
   - Linux: `/dev/urandom`
   - Windows: `CryptGenRandom` / BCrypt APIs
   - macOS: `SecRandomCopyBytes`

2. **Entropy Sources:**
   - Hardware RNG (RDRAND on x86)
   - OS entropy pools
   - Timing jitter
   - Hardware interrupts

**✅ STRENGTHS:**
- Industry-standard randomness source
- Meets NIST SP 800-90 standards for PRNG
- Automatically reseeded by OS

**⚠️ CONCERNS:**
- No entropy validation in application code
- Vulnerable to browser implementation bugs (though extremely rare)
- No fallback if `crypto.getRandomValues()` unavailable

**RECOMMENDATION:**
- Add runtime check for `crypto.getRandomValues()` availability
- Implement graceful error handling if CSPRNG unavailable
- Consider entropy testing in critical deployments

**RISK LEVEL:** LOW (standard industry practice)

---

## 3. Encryption Algorithm Analysis

### 3.1 AES-256-GCM (Symmetric Encryption)

**Location:** `/src/services/file-crypto.js:51-72`

**Algorithm Specification:**
- **Mode:** GCM (Galois/Counter Mode)
- **Key Size:** 256 bits
- **IV Size:** 96 bits (12 bytes)
- **Tag Size:** 128 bits (default, not explicitly set)

**✅ STRENGTHS:**
- AES-256-GCM is NIST-approved and considered quantum-resistant up to 2^128 security level
- GCM provides authenticated encryption (confidentiality + integrity)
- Parallel encryption/decryption possible
- Detects tampering automatically via authentication tag
- Proper error handling for authentication failures

**⚠️ CONCERNS:**
- Tag size not explicitly specified (defaults to 128 bits, which is good, but should be explicit)
- No additional authenticated data (AAD) used - could add metadata protection
- GCM has 2^32 block limit per key (~64GB at 128-bit blocks) - not enforced

**RECOMMENDATION:**
- Explicitly set tag length to 128 bits in encrypt parameters:
  ```javascript
  {
      name: 'AES-GCM',
      iv: iv,
      tagLength: 128,  // Explicitly set
  }
  ```
- Consider using AAD to authenticate metadata (filename, timestamp, station ID)
- Add max file size validation (already limited to 10MB, which is well within GCM limits)

**RISK LEVEL:** LOW (strong algorithm, minor improvements possible)

---

### 3.2 Seal IBE (Identity-Based Encryption)

**Location:** `/src/services/seal-encryption.js:124-133`

**Current Configuration (Updated 22 Jan 2026):**
```javascript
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
SEAL_THRESHOLD: 2,  // 2-of-2 threshold
verifyKeyServers: true  // ✅ ENABLED
```

**✅ STRENGTHS:**
- Uses threshold IBE, distributing trust across key servers
- Pay station object ID as identity provides strong binding
- Decryption requires both capability ownership AND session signature
- **2-of-2 threshold** - both servers must respond, eliminating single point of compromise
- **Key server verification enabled** - protects against MITM attacks
- **Independent operators** - Studio Mirai and Overclock run separate infrastructure

**⚠️ REMAINING CONCERNS:**
- Seal SDK is external dependency - cryptographic implementation not audited here
- No certificate pinning for key server HTTPS connections (relies on browser CA validation)
- **No redundancy** - if either server goes offline, decryption fails (trade-off for maximum security)

**PREVIOUS CRITICAL FINDINGS (NOW RESOLVED):**

1. ~~**Single Point of Failure**~~ **RESOLVED**: Now uses 2-of-2 threshold with two independent servers
2. ~~**Key Server Trust**~~ **RESOLVED**: Verification now enabled with `verifyKeyServers: true`

**RECOMMENDATION:**
- For maximum availability, add 3rd key server when verified object ID is available for 2-of-3 configuration
- Implement certificate pinning for key server connections
- Document trust model clearly to users
- Monitor key server uptime and consider fallback strategies

**RISK LEVEL:** LOW ~~(MODERATE-HIGH)~~ - **Significantly improved from initial assessment**

---

## 4. Key Management

### 4.1 Symmetric Key Wrapping

**Hybrid Encryption Flow:**
1. Generate random AES-256 key
2. Encrypt file with AES-GCM
3. Encrypt AES key with Seal IBE
4. Store encrypted key in package

**✅ STRENGTHS:**
- Proper key separation (data encryption vs key encryption)
- Keys are never stored unencrypted
- Symmetric keys are ephemeral (generated per file)

**⚠️ CONCERNS:**
- AES keys exist in memory as extractable CryptoKey objects
- No explicit memory zeroing after use (relies on garbage collection)
- Keys could be extracted via memory inspection in compromised browser

**RECOMMENDATION:**
- Document that browser environment is trusted execution boundary
- Consider warning users about browser extensions that might access page memory
- For ultra-high security, consider using WebAssembly with sandboxed memory

**RISK LEVEL:** LOW-MODERATE (acceptable for web application threat model)

---

### 4.2 Session Key Storage

**Location:** `/src/services/seal-encryption.js:43-71`

**Current Implementation:**
```javascript
// Note: Session keys are currently not persistable to localStorage
// They work for the current session but users will need to re-sign on page reload
// This provides an extra security layer
```

**✅ STRENGTHS:**
- In-memory only storage prevents persistence attacks
- 10-minute TTL limits exposure window
- Expired keys automatically cleared
- User must re-authenticate on page reload

**⚠️ CONCERNS:**
- Poor user experience (re-sign on every page refresh)
- Code still attempts localStorage operations (failed attempt to serialize remains in codebase)
- No secure enclave or HSM integration (not practical for web app)

**RECOMMENDATION:**
- Clean up localStorage code paths since they don't work
- Consider IndexedDB with Web Crypto for session key encryption at rest
- Implement "remember me" checkbox with clear security warnings
- Document security vs usability tradeoff

**RISK LEVEL:** LOW (conservative approach, UX cost acceptable)

---

### 4.3 Capability Management

**Access Control Flow:**
1. User pays for access → receives `ObjectIdDecryptionCapability` NFT
2. Capability checked on-chain before decryption
3. Session key signs transaction proving capability ownership

**✅ STRENGTHS:**
- Blockchain-based capability verification (tamper-proof)
- Capabilities are transferable (enables secondary markets)
- No central authority can revoke capabilities
- Multi-layer verification (client + Seal server + blockchain)

**⚠️ CONCERNS:**
- Client-side capability check before server check (optimization, but could confuse users if out of sync)
- No capability revocation mechanism (by design, but should be documented)
- Capability object IDs stored in cleartext in encrypted packages (metadata leakage)

**RECOMMENDATION:**
- Add metadata encryption option for package headers
- Document that capabilities are permanent and non-revocable
- Consider implementing capability expiry in smart contracts for time-limited access

**RISK LEVEL:** LOW (blockchain security model appropriate)

---

## 5. Implementation Vulnerabilities

### 5.1 Data Encoding/Decoding

**Base64 Implementation:** `/src/services/file-crypto.js:111-129`

```javascript
export function toBase64(bytes) {
    let binary = '';
    for (let i = 0; i < bytes.length; i++) {
        binary += String.fromCharCode(bytes[i]);
    }
    return btoa(binary);
}
```

**✅ STRENGTHS:**
- Straightforward implementation
- No Unicode issues (binary-safe)

**⚠️ CONCERNS:**
- Inefficient for large files (string concatenation in loop)
- No input validation (could cause issues with invalid data)

**RECOMMENDATION:**
- Use more efficient implementation:
  ```javascript
  return btoa(String.fromCharCode.apply(null, bytes));
  ```
- Add input validation for base64 decoding

**RISK LEVEL:** VERY LOW (performance issue, not security)

---

### 5.2 Hex Conversion

**Location:** `/src/services/file-crypto.js:133-147`

**✅ STRENGTHS:**
- Type checking prevents common errors
- Handles 0x prefix correctly

**⚠️ CONCERNS:**
- Uses deprecated `String.substr()` instead of `substring()` or `slice()`
  ```javascript
  bytes[i / 2] = parseInt(cleanHex.substr(i, 2), 16);
  ```

**RECOMMENDATION:**
- Replace `substr()` with `slice()`:
  ```javascript
  bytes[i / 2] = parseInt(cleanHex.slice(i, i+2), 16);
  ```

**RISK LEVEL:** VERY LOW (deprecated API, still functional)

---

### 5.3 Error Handling and Information Disclosure

**Decryption Error:** `/src/services/file-crypto.js:86-93`

```javascript
} catch (error) {
    console.error('Decryption failed:', error);
    throw new Error('Failed to decrypt file. The key or IV may be incorrect.');
}
```

**✅ STRENGTHS:**
- Generic error message prevents information leakage
- Original error logged for debugging

**⚠️ CONCERNS:**
- Console logs might expose sensitive information in production
- No distinction between authentication failure vs other errors

**RECOMMENDATION:**
- Remove detailed error logging in production builds
- Add build-time flag to disable debug logging
- Consider structured error types for better error handling

**RISK LEVEL:** LOW (minor information disclosure)

---

## 6. Protocol-Level Security

### 6.1 Encrypted Package Format

```json
{
  "version": "1.0",
  "filename": "original-filename.txt",
  "payStationId": "0x...",
  "encryptedFile": "base64-encoded-aes-encrypted-data",
  "encryptedKey": "base64-encoded-seal-encrypted-symmetric-key",
  "iv": "base64-12-byte-initialization-vector"
}
```

**✅ STRENGTHS:**
- Self-contained format (all necessary data included)
- Version field enables future format changes
- Clear separation of encrypted data and encrypted key

**⚠️ CONCERNS:**
- **Metadata Leakage:** Filename and station ID visible in cleartext
- **No Package Authentication:** Package itself not signed (can be modified, though decryption would fail)
- **No Timestamp:** No creation/expiry timestamp
- **Format Version Not Validated:** No check that version is supported

**CRITICAL:** File metadata (filename, station ID) is not encrypted, revealing information about the content without decryption.

**RECOMMENDATION:**
- Encrypt entire package including metadata
- Add HMAC or signature for package integrity
- Include timestamp and version validation
- Consider format: `{version, signature, encryptedPayload}` where payload contains all metadata

**RISK LEVEL:** MODERATE (metadata leakage, no package integrity)

---

### 6.2 Authentication Flow

**Signature Process:** `/src/utils/wallet.js:144-161`

```javascript
export async function signPersonalMessage(message) {
    const messageBytes = typeof message === 'string' 
        ? new TextEncoder().encode(message)
        : message;
    
    const result = await currentWallet.features['sui:signPersonalMessage']
        .signPersonalMessage({
            message: messageBytes,
            account: currentAccount,
        });
    
    return result;
}
```

**✅ STRENGTHS:**
- Uses wallet's native signing (private keys never exposed to web app)
- Handles both string and binary messages correctly
- Signature verification delegated to blockchain

**⚠️ CONCERNS:**
- No message prefix to prevent cross-protocol replay attacks
- User sees raw message in wallet popup (not human-readable)
- No domain separation between different signing contexts

**RECOMMENDATION:**
- Add structured message format with context:
  ```javascript
  const structuredMsg = {
      domain: "seal-pay-to-read",
      action: "session-key-authorization",
      timestamp: Date.now(),
      message: message
  };
  ```
- Implement EIP-712 style structured signing if Sui wallets support it

**RISK LEVEL:** LOW-MODERATE (wallet popup provides some protection)

---

## 7. Side-Channel and Timing Attacks

### 7.1 Constant-Time Operations

**Analysis:** Web Crypto API operations are implemented by browser in native code (typically OpenSSL or BoringSSL), which includes constant-time protections for AES and other primitives.

**✅ STRENGTHS:**
- Browser crypto implementations resistant to timing attacks
- No custom crypto implementations (avoids common pitfalls)

**⚠️ CONCERNS:**
- JavaScript comparisons not constant-time:
  ```javascript
  if (imported.getAddress() === userAddress)
  ```
- Capability checking reveals ownership timing differences

**RECOMMENDATION:**
- Accept that JavaScript timing leaks are inherent to web environment
- Document that application not designed for environments with local attackers
- Consider this acceptable risk for web application threat model

**RISK LEVEL:** LOW (acceptable for web application)

---

### 7.2 Cache Timing

**Observation:** Application loads Seal SDK and other dependencies from CDN.

**⚠️ CONCERNS:**
- CDN compromise could inject malicious code
- Resource loading timing might leak information
- No Subresource Integrity (SRI) hashes visible in build

**RECOMMENDATION:**
- Use SRI hashes for all external scripts:
  ```html
  <script src="..." integrity="sha384-..." crossorigin="anonymous"></script>
  ```
- Consider self-hosting all dependencies
- Implement Content Security Policy (CSP) headers

**RISK LEVEL:** MODERATE (supply chain security)

---

## 8. Smart Contract Security

### 8.1 Move Contract Review

**Key Functions:**
- `create_pay_station`: Creates station with specified price
- `pay_for_access`: Issues capability for payment
- `seal_approve`: Verifies capability ownership for decryption

**✅ STRENGTHS:**
- Type-safe Move language prevents many vulnerabilities
- Object capabilities model provides strong access control
- Station balance protected by ownership checks
- 15/15 tests passing indicates good coverage

**⚠️ CONCERNS:**
- Reentrancy: Not applicable to Move (no callbacks)
- Integer overflow: Move has checked arithmetic
- Access control: Appears properly implemented
- **Not audited in this review** - separate smart contract audit recommended

**RECOMMENDATION:**
- Conduct formal Move contract audit by blockchain security firm
- Add fuzz testing for contract functions
- Consider formal verification for critical paths

**RISK LEVEL:** LOW-MODERATE (requires dedicated smart contract audit)

---

## 9. Threat Model Assessment

### 9.1 Attacker Capabilities

**Passive Network Attacker:**
- ✅ **Protected:** Encrypted packages reveal no plaintext (metadata leaks only)
- ✅ **Protected:** HTTPS prevents passive eavesdropping
- ⚠️ **Vulnerable:** Metadata (filename, station ID) visible

**Active Network Attacker (MITM):**
- ✅ **Protected:** HTTPS with Certificate Transparency
- ⚠️ **Vulnerable:** No certificate pinning for key servers
- ⚠️ **Vulnerable:** No SRI for external dependencies

**Malicious Key Server:**
- ❌ **Vulnerable:** Single key server can refuse decryption (DoS)
- ❌ **Vulnerable:** Key server sees which files are accessed (privacy leak)
- ✅ **Protected:** Key server cannot decrypt without capability proof

**Compromised Browser/Extension:**
- ❌ **Vulnerable:** Can extract keys from memory
- ❌ **Vulnerable:** Can modify JavaScript execution
- ✅ **Protected:** Cannot forge blockchain transactions (wallet signing required)

**Blockchain Attacker:**
- ✅ **Protected:** Move's type safety prevents common exploits
- ✅ **Protected:** Capabilities are on-chain and tamper-proof
- ⚠️ **Vulnerable:** Front-running attacks possible (standard blockchain risk)

---

### 9.2 Security Guarantees

**What the System Protects:**
1. ✅ File confidentiality (with capability proof)
2. ✅ File integrity (AES-GCM authentication)
3. ✅ Pay-per-access enforcement (blockchain verification)
4. ✅ Capability ownership proof (session signatures)

**What the System Does NOT Protect:**
1. ❌ Metadata privacy (filename, station ID visible)
2. ❌ Access pattern privacy (key server sees requests)
3. ❌ Browser-based attacks (memory inspection, XSS)
4. ❌ Key server availability (single server = single point of failure)

---

## 10. Recommendations Summary

### ~~CRITICAL~~ COMPLETED ✅ (Implemented 22 Jan 2026)

1. ~~**Multiple Key Servers**~~ **✅ IMPLEMENTED:** Now using 2-of-2 threshold with Studio Mirai and Overclock servers
   - ~~Risk: Single key server compromise or failure affects all users~~
   - Status: RESOLVED - requires both servers to be compromised
   - Effort: Completed

2. ~~**Enable Key Server Verification**~~ **✅ IMPLEMENTED:** Set `verifyKeyServers: true`
   - ~~Risk: MITM attacks on key server communication~~
   - Status: RESOLVED - verification now active
   - Effort: Completed

3. **Package Integrity:** Add HMAC or signature to encrypted packages
   - Risk: Package tampering, metadata manipulation
   - Effort: Medium (code changes)
   - **Priority: UPGRADED TO CRITICAL**

### HIGH PRIORITY (Improve Security Posture)

4. **Encrypt Metadata:** Include filename and station ID in encrypted payload
   - Risk: Information leakage from package headers
   - Effort: Low (format change)

5. **Subresource Integrity:** Add SRI hashes for all external scripts
   - Risk: CDN compromise, supply chain attacks
   - Effort: Low (build configuration)

6. **Structured Signing:** Implement domain-separated message signing
   - Risk: Cross-protocol replay attacks
   - Effort: Medium (wallet integration)

7. **Smart Contract Audit:** Conduct professional audit of Move contracts
   - Risk: Financial loss, access control bypass
   - Effort: High (external engagement)

### MEDIUM PRIORITY (Hardening)

8. **Content Security Policy:** Implement strict CSP headers
   - Risk: XSS attacks, malicious script injection
   - Effort: Medium (deployment configuration)

9. **Explicit Tag Length:** Set GCM tag length to 128 bits explicitly
   - Risk: Reduced authentication security if defaults change
   - Effort: Very Low (code change)

10. **Certificate Pinning:** Pin key server certificates
    - Risk: MITM on key server connections
    - Effort: Medium (deployment infrastructure)

### LOW PRIORITY (Improvements)

11. **Production Logging:** Remove console.log in production builds
    - Risk: Minor information disclosure
    - Effort: Low (build configuration)

12. **Code Modernization:** Replace deprecated `substr()` with `slice()`
    - Risk: Future compatibility issues
    - Effort: Very Low (code cleanup)

13. **Entropy Validation:** Add CSPRNG availability checks
    - Risk: Graceful degradation if crypto unavailable
    - Effort: Low (defensive programming)

---

## 11. Conclusion

### Overall Security Rating: **8.5/10** *(Upgraded from 7.5/10)*

**Recent Improvements (22 Jan 2026):**
- ✅ Implemented 2-of-2 key server threshold
- ✅ Enabled key server verification
- ✅ Eliminated single point of compromise

**Strengths:**
- Strong foundational cryptography (AES-256-GCM, Web Crypto API)
- Proper use of CSPRNG for IVs and keys
- Multi-layer access control (client, key server, blockchain)
- Conservative session key management
- Well-structured hybrid encryption scheme
- **Multiple independent key servers with verification**
- **Threshold encryption requiring both servers**

**Remaining Weaknesses:**
- Metadata not encrypted
- No package integrity verification
- Supply chain security gaps (no SRI)
- No availability redundancy (2-of-2 means both servers must be online)

### Production Readiness

**Current State:** Suitable for **production deployment** with informed users who understand the trust model and availability requirements.

**Completed Critical Items:**
1. ✅ Implement multiple key servers (2-of-2)
2. ✅ Enable key server verification

**Remaining Production Requirements:**
1. Add package integrity protection (HMAC/signatures)
2. Encrypt all metadata
3. Implement SRI for dependencies
4. Deploy with strict CSP
5. Conduct smart contract audit
6. Add 3rd key server for 2-of-3 redundancy (optional but recommended)

**Estimated Effort to Full Production:** 2-3 weeks development + 2-3 weeks security audit

---

## 12. Audit Methodology

This audit examined:
- ✅ Source code review of all cryptographic implementations
- ✅ Algorithm selection and parameter choices
- ✅ Randomness sources and key generation
- ✅ Key management and storage
- ✅ Threat model analysis
- ✅ Common vulnerability patterns

This audit did NOT include:
- ❌ Seal SDK source code review (external dependency)
- ❌ Smart contract formal verification
- ❌ Penetration testing
- ❌ Runtime fuzzing
- ❌ Side-channel attack measurement

**Recommendation:** Conduct full security assessment including penetration testing and smart contract audit before production launch.

---

**Audit Completed:** 22 January 2026  
**Next Review Recommended:** After implementing critical recommendations or before production deployment
