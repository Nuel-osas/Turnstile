# Seal Pay-to-Read Demo

A single-page web application demonstrating pay-to-read access control using Seal SDK. Content creators can monetize encrypted files by requiring payment to obtain decryption capabilities.

## Features

- **Content Creator**: Create pay stations, encrypt files, withdraw earnings
- **Buyer/Reader**: Pay for access, decrypt files with owned capabilities
- **Walrus Storage**: Upload encrypted files to decentralized Walrus storage
- **Shareable Links**: Generate `/?decrypt=0x...` URLs for easy file sharing
- **My Encrypted Files**: Browse and manage uploaded encrypted blobs
- **Hybrid Encryption**: AES-256-GCM for files, Seal for keys
- **Session Keys**: 10-minute wallet authorization for seamless decryption
- **Pay Station Tickets**: Easy discovery of owned pay stations

## Quick Start

### Prerequisites

- Sui CLI installed and configured
- Sui wallet extension (Sui Wallet, Suiet, or Ethos)
- SUI tokens for gas and payments (mainnet)
- Node.js 18+ and npm

### 1. Deploy Move Contracts

```bash
cd move
sui move build
sui client publish --gas-budget 100000000
```

Copy the Package ID from the transaction output.

### 2. Configure Frontend

Edit `src/config/constants.js`:

```javascript
export const CONFIG = {
    PACKAGE_ID: '0x...', // Your deployed package ID
    SEAL_KEY_SERVERS: [
        {
            objectId: '0x...', // Studio Mirai key server object ID
            weight: 1,
        }
    ],
    // ... other config
};
```

**Note**: The repository includes a pre-configured mainnet deployment with key servers already set up.

### 3. Install Dependencies

```bash
npm install
```

### 4. Run Development Server

```bash
npm run dev
```

Open http://localhost:5173 in your browser.

### 5. Build for Production

```bash
npm run build
```

The single-file output will be in `dist/index.html`. Deploy this to Walrus Sites or any web host.

## Usage

### As Content Creator

1. **Connect Wallet**: Click "Connect Wallet" and approve connection
2. **Create Pay Station**:
   - Enter price in SUI (e.g., 0.1)
   - Click "Create Station"
   - Note the station ID for sharing
3. **Encrypt File**:
   - Select your pay station from dropdown
   - Choose a file (max 10MB)
   - **Option A - Upload to Walrus**: Click "Encrypt & Upload to Walrus"
     - File is encrypted and uploaded to decentralized storage
     - Copy the shareable link (`/?decrypt=0x...`) to share with buyers
   - **Option B - Download Locally**: Click "Encrypt & Download"
     - Share the encrypted .json file and station ID with buyers
4. **Manage Encrypted Files**:
   - View "My Encrypted Files on Walrus" panel
   - Click the link icon to copy shareable URL for any blob
   - Files are stored for ~2 years (50 epochs on mainnet)
5. **Withdraw Earnings**:
   - View your stations in "My Pay Stations"
   - Click "Withdraw" to collect payments

### As Buyer/Reader

1. **Connect Wallet**: Click "Connect Wallet"
2. **Pay for Access**:
   - Enter pay station ID (received from creator)
   - Click "Lookup Station" to see price
   - Click "Pay to Access" and approve transaction
3. **Decrypt File**:
   - **From Shareable Link**: Open `/?decrypt=0x...` URL
     - Dedicated decrypt view loads automatically
     - Click "Decrypt & Download" or "Pay & Decrypt" if not yet paid
   - **From Walrus Object ID**: Enter blob object ID in "Decrypt from Walrus"
     - Click "Fetch & Check Access" to load blob info
     - Click "Decrypt & Download" or "Pay & Decrypt"
   - **From Local File**: Upload encrypted .json in "Decrypt Local File"
     - System checks if you own capability
     - Click "Decrypt & Download"
4. **View Capabilities**:
   - See all pay stations you have access to in "My Capabilities"

## Architecture

### Move Contracts

Located in `/move/sources/`:

- **seal_object_id_capability.move**: Core capability system
  - Creates capabilities tied to object IDs
  - `seal_approve` entry function for Seal verification
  
- **seal_pay_id_capability.move**: Payment-gated access
  - Pay stations with price and beneficiary
  - Payment returns ObjectIdDecryptionCapability
  - Beneficiary can withdraw accumulated funds
  - Tickets for easy station discovery

### Frontend Structure

```
src/
├── config/
│   └── constants.js          # Configuration and contract addresses
├── services/
│   ├── file-crypto.js        # AES-256-GCM encryption/decryption
│   ├── seal-encryption.js    # Seal SDK integration + session keys
│   ├── pay-station.js        # Pay station CRUD operations
│   ├── walrus-upload.js      # Upload encrypted files to Walrus
│   └── walrus-download.js    # Download blobs, query user's encrypted files
├── utils/
│   ├── wallet.js             # Wallet connection management
│   ├── notifications.js      # User notifications
│   └── file-utils.js         # File handling utilities
├── styles/
│   └── main.css              # Modern but simple styling
└── main.js                   # Application entry point + URL routing
```

### Encryption Flow

1. **Content Creator**:
   - Generate random AES-256 key
   - Encrypt file with AES-GCM
   - Encrypt AES key with Seal using pay station ID
   - Package: `{payStationId, encryptedFile, encryptedKey, iv}`
   - **Option A**: Upload package to Walrus with metadata attributes
   - **Option B**: Download package as local .json file

2. **Buyer**:
   - Pay station → receive ObjectIdDecryptionCapability
   - Fetch encrypted package (from Walrus by object ID or upload local file)
   - Decrypt AES key via Seal (requires capability)
   - Decrypt file with AES key

### Walrus Integration

Encrypted packages uploaded to Walrus include metadata attributes:
- `content-type`: `application/json`
- `x-seal-encrypted`: `true`
- `x-seal-pay-station`: Pay station object ID
- `x-seal-version`: `2.0`

This enables querying for seal-encrypted blobs by owner and filtering by pay station.

### Session Key Management

- **Storage**: localStorage
- **TTL**: 10 minutes
- **Reuse**: Automatically checks for valid session before creating new one
- **Security**: Signature proves user authorized package access
- **Error Handling**: Auto-prompts for new signature if session expires

## Security

- Symmetric keys never leave browser unencrypted
- Pay station ID = Seal ID (payment proves access)
- Capabilities are transferable (enables secondary market)
- No admin control (fully decentralized)
- Session keys are time-limited and package-specific

## Testing

### Move Contracts

```bash
cd move
sui move test
```

Should show: `Test result: OK. Total tests: 15; passed: 15; failed: 0`

### Frontend Testing Workflow

1. **Create Pay Station**: 0.1 SUI price
2. **Encrypt & Upload to Walrus**: Select station, upload test file, click "Encrypt & Upload to Walrus"
3. **Copy Shareable Link**: Click link icon in "My Encrypted Files" panel
4. **Test Shareable Link**: Open link in new browser/incognito, connect different wallet
5. **Pay & Decrypt**: Click "Pay & Decrypt" button, approve transaction, verify file downloads
6. **Alternative - Decrypt by Object ID**: Enter object ID manually in "Decrypt from Walrus"
7. **Alternative - Local File**: Download encrypted package, test "Decrypt Local File" flow
8. **Withdraw**: Switch to creator wallet, withdraw earnings
9. **Error Cases**:
   - Try decrypt without paying
   - Try withdraw from wrong wallet
   - Upload invalid package
   - Enter non-existent object ID
   - Enter non-encrypted blob ID

## Deployment

### Walrus Sites

Build single-file output:

```bash
npm run build
```

Upload `dist/index.html` to Walrus Sites (follow Walrus Sites documentation).

### Regular Web Host

Deploy `dist/index.html` to any static hosting service (Vercel, Netlify, GitHub Pages, etc.).

## Development

### Adding Features

- **Multi-coin support**: Update pay station generic types
- **Time-limited access**: Add expiry to capabilities
- **Bulk operations**: Process multiple files at once
- **Station marketplace**: Browse/search available stations

### Debugging

- Check browser console for detailed logs
- Enable `verifyKeyServers: true` in seal-encryption.js for debugging
- Use `sui client objects` to inspect on-chain objects
- Check `sui client gas` to verify wallet has sufficient balance

## Resources

- [Seal Documentation](https://seal-docs.wal.app/)
- [Seal GitHub](https://github.com/MystenLabs/seal)
- [Sui Documentation](https://docs.sui.io/)
- [Wallet Standard](https://github.com/wallet-standard/wallet-standard)

## License

MIT

## Support

For questions or issues:
- Open an issue on GitHub
- Join Sui Discord: [#seal channel](https://discord.com/channels/916379725201563759/1356767654265880586)
