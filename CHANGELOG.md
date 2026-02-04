# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [2.0.0] - 2026-02-03

### Added
- **Walrus Storage Integration**: Upload encrypted files directly to decentralized Walrus storage
- **Shareable Decrypt Links**: Generate `/?decrypt=0x...` URLs for easy file sharing
- **Dedicated Decrypt View**: Clean, centered UI when accessing via decrypt URL parameter
- **My Encrypted Files Panel**: Browse and manage all seal-encrypted blobs owned by wallet
- **Decrypt from Walrus**: Enter blob object ID to fetch and decrypt files
- **Copy Link Button**: One-click copy shareable URLs for uploaded blobs
- New service: `walrus-upload.js` - handles Walrus blob uploads with seal metadata
- New service: `walrus-download.js` - downloads blobs, queries user's encrypted files
- Walrus configuration in constants.js (mainnet aggregator, 50 epoch storage)
- Vite plugins for WebAssembly support (`vite-plugin-wasm`, `vite-plugin-top-level-await`)
- URL parameter routing for view mode switching

### Changed
- Updated Move contract `pay_for_access` to use `&mut Coin<SUI>` for cleaner gas handling
- Frontend now passes `tx.gas` directly for payments instead of pre-splitting coins
- Main layout wrapped in `#fullAppView` to support view switching
- Enhanced UI with blob list styling, success buttons, and loading states

### Technical Details
- Walrus blobs include metadata attributes: `x-seal-encrypted`, `x-seal-pay-station`, `x-seal-version`
- Storage duration: 50 epochs (~2 years on Walrus mainnet)
- Blobs queryable by owner address with seal-encrypted attribute filtering

## [1.1.0] - 2026-01-28

### Changed
- Fixed deprecated `substr()` to `slice()` in file-crypto.js
- Updated README TODO section with accurate configuration note
- Updated threshold configuration to 1-of-2 for higher availability

### Added
- LICENSE file (MIT)
- SECURITY.md with threat model and production checklist
- CONTRIBUTING.md with development guidelines
- CHANGELOG.md (this file)
- CODE_OF_CONDUCT.md

## [1.0.0] - 2026-01-27

### Added
- Initial public release of Seal Pay-to-Read Demo
- Pay-to-read functionality using Seal SDK for encrypted file access control
- Two Move smart contracts:
  - `seal_object_id_capability`: Object-based decryption capabilities
  - `seal_pay_id_capability`: Payment-gated access control
- Frontend single-page application with:
  - Sui wallet integration (Wallet Standard)
  - Content creator workflow (create stations, encrypt files, withdraw earnings)
  - Buyer workflow (pay for access, decrypt files)
  - Session key management with 10-minute TTL
  - AES-256-GCM file encryption
  - Seal IBE key wrapping
- Comprehensive documentation:
  - README.md with quick start guide
  - AUDIT.md with detailed security analysis
  - CACHING_ARCHITECTURE.md explaining session key strategy
  - sui-seal-tutorial.md with comprehensive tutorial
- Move contract test suite (15 passing tests)
- Vite build configuration for single-file output
- Pre-configured for Sui mainnet deployment

### Security
- 1-of-2 key server threshold for high availability (Studio Mirai + Overclock)
- Key server verification enabled (`verifyKeyServers: true`)
- MITM attack protection
- In-memory session key storage (cleared on page reload)
- GCM authentication for tamper detection
- Type-safe Move contracts

### Known Limitations
- Metadata not encrypted (station ID, filename visible)
- No package integrity verification (HMAC)
- Educational/demo purposes only
- See SECURITY.md for full threat model

---

## Release Notes

### v2.0.0 - Walrus Storage Integration

This release adds full Walrus decentralized storage integration, enabling creators to upload encrypted files directly to Walrus and share simple decrypt links with buyers.

**Key Features:**
- **One-Click Upload**: Encrypt and upload files to Walrus in a single action
- **Shareable Links**: Copy `/?decrypt=0x...` URLs that open a dedicated decrypt view
- **My Encrypted Files**: Browse all your uploaded encrypted blobs with expiry info
- **Flexible Decryption**: Decrypt via shareable link, object ID input, or local file upload
- **Long-Term Storage**: Files stored for ~2 years (50 epochs on Walrus mainnet)

**New Services:**
- `walrus-upload.js`: Uploads encrypted JSON with seal metadata attributes
- `walrus-download.js`: Downloads blobs, queries user's encrypted files by owner

**Breaking Changes:**
- Move contract `pay_for_access` now uses `&mut Coin<SUI>` instead of consuming the coin
- Frontend payment flow updated to pass gas coin directly

**Dependencies Added:**
- `@mysten/walrus`: ^0.9.0
- `vite-plugin-wasm`: ^3.4.1
- `vite-plugin-top-level-await`: ^1.5.0

### v1.0.0 - Initial Release

This is the first public release of the Seal Pay-to-Read Demo, an educational example demonstrating how to use the Seal SDK with Sui blockchain for pay-per-access encrypted content.

**Key Features:**
- Complete pay-to-read implementation with blockchain-based access control
- Hybrid encryption: AES-256-GCM for files, Seal IBE for keys
- Two independent key servers with threshold encryption
- Session key caching for improved UX
- Transferable capability NFTs enabling secondary markets
- Fully decentralized (no admin control)

**Use Cases:**
- Learning Seal SDK integration
- Understanding identity-based encryption
- Prototyping blockchain-based access control
- Reference implementation for pay-per-access models
- Move contract development examples

**Deployment:**
- Move contracts deployed on Sui mainnet
- Package ID: `0x9a8fed88dd6ff322d4627e3ef8ac122c7cf32f8a7c9d9b632dbb6d13e3381d7e`
- Frontend can be deployed to Walrus Sites or any static host

**Documentation:**
- Comprehensive README with setup instructions
- Security audit with 8.5/10 rating
- Detailed caching architecture documentation
- 107KB tutorial document

**For Production Use:**
See SECURITY.md for additional requirements before deploying with financial transactions or sensitive data.

---

[Unreleased]: https://github.com/YOUR-USERNAME/seal-demo/compare/v2.0.0...HEAD
[2.0.0]: https://github.com/YOUR-USERNAME/seal-demo/compare/v1.1.0...v2.0.0
[1.1.0]: https://github.com/YOUR-USERNAME/seal-demo/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/YOUR-USERNAME/seal-demo/releases/tag/v1.0.0
