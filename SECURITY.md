# Security Policy

## Overview

This is an **educational demonstration** of Seal SDK integration with Sui blockchain. While the implementation follows security best practices, it is designed for learning and prototyping purposes.

## Threat Model

### What This Demo Protects Against

✅ **Unauthorized Decryption**: Only users with valid capabilities can decrypt content
✅ **Key Exposure**: Symmetric keys are encrypted with Seal IBE, never transmitted in cleartext
✅ **MITM Attacks**: Key server verification enabled
✅ **High Availability**: 1-of-2 threshold - only one key server needed, two for redundancy (Studio Mirai + Overclock)
✅ **Tampered Ciphertext**: AES-GCM authentication detects modifications

### Known Limitations

⚠️ **Metadata Leakage**: Pay station ID, filename, and file size are not encrypted in the package format
⚠️ **Package Integrity**: No HMAC or digital signature to verify package authenticity
⚠️ **Browser Security**: Relies on Web Crypto API and browser security model
⚠️ **Key Server Trust**: 1-of-2 threshold means compromise of any single key server could expose decryption keys (tradeoff for higher availability)
⚠️ **No Capability Revocation**: Once issued, capabilities cannot be revoked (by design)

## Scope

### Suitable For

- ✅ Educational and learning purposes
- ✅ Prototyping access control patterns
- ✅ Understanding Seal SDK integration
- ✅ Non-critical content with moderate access control needs
- ✅ Testnet and development environments

### Requires Additional Security For

- ⚠️ Production deployments with financial transactions
- ⚠️ High-value content (trade secrets, personal data)
- ⚠️ Compliance-critical applications (HIPAA, GDPR)
- ⚠️ Applications requiring auditability
- ⚠️ Long-term archival with strong guarantees

## Trust Assumptions

This implementation requires trust in:

1. **Seal SDK** (`@mysten/seal`): External dependency maintained by Mysten Labs
2. **Key Servers**:
   - Studio Mirai (https://open.key-server.mainnet.seal.mirai.cloud)
   - Overclock (https://seal-mainnet-open.overclock.run)
3. **Web Crypto API**: Browser implementation of cryptographic primitives
4. **Sui Blockchain**: Smart contract execution and state management
5. **Wallet Extensions**: User authentication and transaction signing

## Security Features

### Implemented

- **Hybrid Encryption**: AES-256-GCM for files, Seal IBE for key wrapping
- **1-of-2 Threshold**: Only one key server needed for availability, two configured for redundancy
- **Key Server Verification**: MITM protection enabled (`verifyKeyServers: true`)
- **Session Keys**: 10-minute TTL limits exposure window
- **In-Memory Storage**: Session keys cleared on page reload
- **Type Safety**: Move contracts prevent many vulnerability classes
- **Test Coverage**: 15 passing tests for smart contracts

### Not Implemented (Production Requirements)

- ❌ Package integrity verification (HMAC/signatures)
- ❌ Metadata encryption
- ❌ Subresource Integrity (SRI) for external dependencies
- ❌ Content Security Policy (CSP) headers
- ❌ Rate limiting on contract calls
- ❌ Automated security scanning
- ❌ Formal security audit of contracts

## Reporting Vulnerabilities

### Security Issues

If you discover a security vulnerability, please:

1. **Do NOT** open a public GitHub issue
2. Contact the repository maintainer privately
3. Allow reasonable time for a fix before public disclosure
4. Provide detailed steps to reproduce

### What to Report

- Smart contract vulnerabilities
- Cryptographic implementation flaws
- Authentication/authorization bypasses
- Key management issues
- Dependency vulnerabilities

### Out of Scope

- Social engineering attacks
- Physical access to user devices
- Browser/OS vulnerabilities
- Third-party service availability
- Economic/game-theoretic attacks on pricing

## Production Deployment Checklist

Before using this code in production:

- [ ] Conduct professional security audit of Move contracts
- [ ] Implement package integrity verification (HMAC)
- [ ] Encrypt metadata in package format
- [ ] Consider 2-of-3 threshold with 3rd key server for enhanced security (reduces single point of compromise)
- [ ] Deploy with strict CSP headers
- [ ] Enable Subresource Integrity for CDN assets
- [ ] Implement logging and monitoring
- [ ] Create incident response plan
- [ ] Document key server failover procedures
- [ ] Test disaster recovery scenarios
- [ ] Review and update dependencies regularly
- [ ] Establish bug bounty program

## Recommendations by Risk Level

### 🔴 Critical (for production use)

1. **Add Package Integrity**: Implement HMAC-SHA256 over encrypted package
2. **Encrypt Metadata**: Include filename and station ID in encrypted blob
3. **Security Audit**: Have contracts reviewed by professional auditors

### 🟠 High Priority

1. **Subresource Integrity**: Add SRI hashes for external scripts
2. **CSP Headers**: Deploy with restrictive Content-Security-Policy
3. **Dependency Scanning**: Regular updates and vulnerability checks

### 🟡 Medium Priority

1. **Rate Limiting**: Protect against DoS on contract calls
2. **Monitoring**: Log suspicious patterns and failed decryptions
3. **Key Rotation**: Document key server rotation procedures

### 🟢 Low Priority

1. **Code Minification**: Reduce attack surface with obfuscation
2. **Error Messages**: Sanitize error output in production
3. **Logging**: Remove debug logs from production build

## Additional Resources

- [AUDIT.md](AUDIT.md): Detailed cryptographic security analysis
- [CACHING_ARCHITECTURE.md](CACHING_ARCHITECTURE.md): Session key security model
- [Seal Documentation](https://seal-docs.wal.app/): Official Seal security model
- [Sui Security Best Practices](https://docs.sui.io/guides/developer/advanced/onchain-security): Move contract security

## Version History

- **v1.0.0** (2026-01): Initial release with 1-of-2 key server threshold (prioritizing availability)

---

**Remember**: This is educational software. Use appropriate caution and additional security measures for production deployments involving financial transactions or sensitive data.
